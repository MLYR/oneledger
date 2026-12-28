"""看板聚合接口：提供今日总览、净值与收益走势、区间归因、收支分析及历史快照回补。"""

from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any, Literal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.api.v1.investments import list_positions
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Category, Transaction
from app.db.models.market import NetWorthSnapshot
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.dashboard import (
    AssetAllocationItem,
    DailyHoldingPnlItem,
    DashboardExpensesResponse,
    DashboardTodayResponse,
    DashboardTrendsResponse,
    HoldingCumulativeAttributionItem,
    InvestmentPeriodAnalytics,
    MiniTrendPoint,
    MonthlyCompareItem,
    PeriodSummaryItem,
    SnapshotBackfillRequest,
    SnapshotBackfillResponse,
    TodayExpenseItem,
    TopMoverItem,
    TrendPointOut,
    TrendRange,
)
from app.services.analytics import ONE_HUNDRED, PCT_QUANT, compute_period_analytics
from app.services.exchange.aggregation import get_user_futures_aggregate
from app.services.expense_analytics import build_dashboard_expenses_report
from app.services.market.history_backfill import backfill_all_active_asset_bars
from app.services.snapshot import (
    FX_ONE,
    MONEY_QUANT,
    ZERO,
    get_fx_rate_as_of,
    recalculate_daily_snapshot,
    split_cash_and_liability,
    user_day_bounds_utc,
)
from app.services.today_pulse import build_today_pulse_extras

router = APIRouter(tags=["dashboard"])

ALLOCATION_LABELS: dict[str, str] = {
    "cash": "现金与活期",
    "CN_STOCK": "A 股 / ETF",
    "HK_STOCK": "港股",
    "US_STOCK": "美股",
    "CN_FUND": "公募基金",
    "CN_QDII": "QDII 基金",
    "CRYPTO": "加密货币",
    "CRYPTO_FUTURES": "加密合约 / 统一账户",
}


def _user_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


# 今日总览：并行整合账户现金/负债、已结算与盘中估值双口径持仓市值、近期走势及月度脉搏。
@router.get(
    "/dashboard/today",
    response_model=DashboardTodayResponse,
    operation_id="getDashboardToday",
)
async def get_dashboard_today(
    force_refresh: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardTodayResponse:
    now_utc = datetime.now(UTC)
    tz = _user_tz(current_user.timezone)
    today_local = now_utc.astimezone(tz).date()
    start_utc, end_utc = user_day_bounds_utc(today_local, current_user.timezone)
    base_ccy = current_user.base_currency.upper()

    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, today_local)
        return fx_cache[c]

    accounts = (
        await db.execute(
            select(Account).where(
                Account.user_id == current_user.id, Account.is_archived.is_(False)
            )
        )
    ).scalars().all()
    acc_map = {a.id: a for a in accounts}
    acc_balances: list[tuple[str, Decimal]] = []
    for acc in accounts:
        fx = await _rate(acc.currency)
        acc_balances.append((acc.account_type, Decimal(acc.current_balance) * fx))
    cash_total, liability_total = split_cash_and_liability(acc_balances)

    pos_res = await list_positions(
        include_closed=False,
        force_refresh=force_refresh,
        current_user=current_user,
        db=db,
    )
    estimated_invest_total = Decimal(pos_res.summary.total_market_value).quantize(MONEY_QUANT)
    invest_total = Decimal(
        pos_res.summary.settled_market_value
        if pos_res.summary.settled_market_value is not None
        else pos_res.summary.total_market_value
    ).quantize(MONEY_QUANT)
    estimated_fund_delta = (estimated_invest_total - invest_total).quantize(MONEY_QUANT)
    today_pnl = Decimal(pos_res.summary.total_today_pnl).quantize(MONEY_QUANT)
    total_assets = (cash_total + invest_total).quantize(MONEY_QUANT)
    net_worth = (total_assets - liability_total).quantize(MONEY_QUANT)
    estimated_total_assets = (cash_total + estimated_invest_total).quantize(MONEY_QUANT)
    estimated_net_worth = (estimated_total_assets - liability_total).quantize(MONEY_QUANT)

    live_mv = sum(
        (
            Decimal(it.market_value_base)
            for it in pos_res.items
            if it.live_pnl_base is not None
        ),
        ZERO,
    )
    fut_eq_for_live = Decimal(pos_res.summary.futures_equity_base)
    fut_today_pnl = Decimal(pos_res.summary.futures_today_pnl_base)
    if (
        fut_eq_for_live > ZERO
        or pos_res.summary.futures_position_count > 0
        or fut_today_pnl != ZERO
    ):
        live_mv += fut_eq_for_live
    live_pnl_val = (
        Decimal(pos_res.summary.today_live_pnl)
        if pos_res.summary.today_live_pnl is not None
        else today_pnl
    )
    prev_live_base = live_mv - live_pnl_val
    today_pnl_pct = (
        ((live_pnl_val / prev_live_base) * ONE_HUNDRED).quantize(PCT_QUANT)
        if prev_live_base > ZERO and pos_res.summary.today_live_count > 0
        else None
    )

    bucket_amounts: dict[str, Decimal] = {}
    if cash_total > ZERO:
        bucket_amounts["cash"] = cash_total
    for item in pos_res.items:
        mv = Decimal(
            item.settled_market_value_base
            if item.settled_market_value_base is not None
            else item.market_value_base
        )
        if mv > ZERO:
            bucket_amounts[item.asset_class] = bucket_amounts.get(item.asset_class, ZERO) + mv
    fut_eq = Decimal(pos_res.summary.futures_equity_base)
    if fut_eq > ZERO:
        bucket_amounts["CRYPTO_FUTURES"] = bucket_amounts.get("CRYPTO_FUTURES", ZERO) + fut_eq

    allocation: list[AssetAllocationItem] = []
    for cat_key, amt in sorted(bucket_amounts.items(), key=lambda kv: kv[1], reverse=True):
        ratio = (amt / total_assets).quantize(Decimal("0.0001")) if total_assets > ZERO else ZERO
        allocation.append(
            AssetAllocationItem(
                category=cat_key,
                label=ALLOCATION_LABELS.get(cat_key, cat_key),
                amount=amt.quantize(MONEY_QUANT),
                ratio=ratio,
            )
        )

    # 波动榜排序优先采用盘中实时盈亏绝对值，休市无盘中数据时回落昨日已结算盈亏。
    def _mover_key(x: Any) -> Decimal:
        if x.live_pnl_base is not None:
            return abs(Decimal(x.live_pnl_base or "0"))
        return abs(Decimal(x.yesterday_pnl_base or "0"))

    sorted_movers = sorted(pos_res.items, key=_mover_key, reverse=True)[:5]
    top_movers = [
        TopMoverItem(
            asset_id=item.asset_id,
            position_id=item.position_id,
            symbol=item.symbol,
            name=item.name,
            asset_class=item.asset_class,
            latest_price=item.latest_price,
            change_pct=(
                item.live_change_pct
                if item.live_change_pct is not None
                else item.yesterday_change_pct
            ),
            today_pnl_base=item.today_pnl_base,
            live_pnl_base=item.live_pnl_base,
            yesterday_pnl_base=item.yesterday_pnl_base,
            yesterday_change_pct=item.yesterday_change_pct,
            live_status=item.live_status,
            price_date=item.price_date,
            is_estimated=item.is_estimated,
            valuation_detail=item.valuation_detail,
        )
        for item in sorted_movers
    ]

    # 截取近 30 个日快照点，供总览页迷你趋势折线图与累计收益展示。
    recent_snaps = (
        await db.execute(
            select(NetWorthSnapshot)
            .where(
                NetWorthSnapshot.user_id == current_user.id,
                NetWorthSnapshot.granularity == "daily",
                NetWorthSnapshot.snapshot_date <= today_local,
            )
            .order_by(NetWorthSnapshot.snapshot_date.asc())
        )
    ).scalars().all()
    recent_points: list[MiniTrendPoint] = []
    running_cum = ZERO
    for s in recent_snaps[-30:]:
        bd = s.breakdown if isinstance(s.breakdown, dict) else {}
        d_pnl = Decimal(s.daily_pnl).quantize(MONEY_QUANT)
        running_cum = (running_cum + d_pnl).quantize(MONEY_QUANT)
        recent_points.append(
            MiniTrendPoint(
                date=s.snapshot_date,
                net_worth=Decimal(s.net_worth).quantize(MONEY_QUANT),
                cumulative_pnl=running_cum,
                daily_pnl=d_pnl,
                has_full_net_worth=bool(bd.get("has_full_net_worth", True)),
            )
        )

    # 统计用户本地今日的日常收支（剔除 investment_link 投资联动转账）。
    tx_rows = (
        await db.execute(
            select(Transaction)
            .where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.occurred_at >= start_utc,
                Transaction.occurred_at < end_utc,
            )
            .order_by(Transaction.occurred_at.desc())
        )
    ).scalars().all()

    cat_rows = (
        await db.execute(select(Category).where(Category.user_id == current_user.id))
    ).scalars().all()
    cat_map = {c.id: c.name for c in cat_rows}

    today_expense = ZERO
    today_income = ZERO
    today_expenses_out: list[TodayExpenseItem] = []
    for tx in tx_rows:
        if tx.source == "investment_link":
            continue
        fx = await _rate(tx.currency)
        amt_base = Decimal(tx.amount) * fx
        if tx.tx_type == "expense":
            today_expense += amt_base
            acc_name = acc_map[tx.account_id].name if tx.account_id in acc_map else "账户"
            today_expenses_out.append(
                TodayExpenseItem(
                    id=tx.id,
                    account_name=acc_name,
                    category_name=cat_map.get(tx.category_id) if tx.category_id else None,
                    amount=Decimal(tx.amount).quantize(MONEY_QUANT),
                    currency=tx.currency,
                    occurred_at=tx.occurred_at,
                    note=tx.note,
                )
            )
        elif tx.tx_type == "income":
            today_income += amt_base

    futures_agg = await get_user_futures_aggregate(db, current_user.id, today_local, _rate)
    futures_equity_by_acc = {
        aid: bucket.equity_base for aid, bucket in futures_agg.by_account_id.items()
    }
    (
        month_pulse,
        account_snapshots,
        recent_transactions,
        upcoming_recurring,
        over_budget_count,
    ) = await build_today_pulse_extras(
        db,
        current_user=current_user,
        today_local=today_local,
        now_utc=now_utc,
        accounts=list(accounts),
        pos_items=pos_res.items,
        recent_snaps=list(recent_snaps),
        today_live_pnl=(
            Decimal(pos_res.summary.today_live_pnl)
            if pos_res.summary.today_live_pnl is not None
            else None
        ),
        cat_rows=list(cat_rows),
        rate_fn=_rate,
        futures_equity_by_acc=futures_equity_by_acc,
    )

    return DashboardTodayResponse(
        base_currency=base_ccy,
        as_of=now_utc,
        net_worth=net_worth,
        total_assets=total_assets,
        cash_total=cash_total,
        invest_total=invest_total,
        liability_total=liability_total,
        estimated_net_worth=estimated_net_worth,
        estimated_total_assets=estimated_total_assets,
        estimated_invest_total=estimated_invest_total,
        estimated_fund_delta=estimated_fund_delta,
        today_pnl=today_pnl,
        today_pnl_pct=today_pnl_pct,
        today_expense=today_expense.quantize(MONEY_QUANT),
        today_income=today_income.quantize(MONEY_QUANT),
        has_estimated=pos_res.summary.has_estimated,
        latest_settled_date=pos_res.summary.latest_settled_date,
        yesterday_settled_pnl=pos_res.summary.yesterday_settled_pnl,
        yesterday_settled_pct=pos_res.summary.yesterday_settled_pct,
        yesterday_stock_pnl=pos_res.summary.yesterday_stock_pnl,
        yesterday_fund_pnl=pos_res.summary.yesterday_fund_pnl,
        today_live_pnl=pos_res.summary.today_live_pnl,
        pending_nav_count=pos_res.summary.pending_nav_count,
        recent_points=recent_points[-30:],
        allocation=allocation,
        top_movers=top_movers,
        today_expenses=today_expenses_out[:20],
        month_pulse=month_pulse,
        account_snapshots=account_snapshots,
        recent_transactions=recent_transactions,
        upcoming_recurring=upcoming_recurring,
        over_budget_count=over_budget_count,
        quote_cache_status=pos_res.quote_cache_status,
        stale_quote_count=pos_res.stale_quote_count,
        quotes_updated_at=pos_res.quotes_updated_at,
        market_refresh_mode=pos_res.market_refresh_mode,
        refresh_timed_out=pos_res.refresh_timed_out,
    )


# 构建投资走势与绩效归因（供 /dashboard/trends 与 /dashboard/investment-stats 复用）。
async def _build_investment_trends(
    db: AsyncSession,
    *,
    current_user: User,
    range_key: TrendRange,
    start_date: date | None = None,
    end_date: date | None = None,
) -> DashboardTrendsResponse:
    tz = _user_tz(current_user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()

    win_start: date | None = None
    win_end: date = today_local
    if start_date is not None or end_date is not None:
        raw_start = start_date or end_date or today_local
        raw_end = end_date or start_date or today_local
        if raw_end < raw_start:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "INVALID_DATE_RANGE",
                    "message": "end_date 不能早于 start_date",
                    "details": {},
                },
            )
        win_start = raw_start
        win_end = min(raw_end, today_local)
    elif range_key == "7d":
        win_start = today_local - timedelta(days=6)
    elif range_key == "30d":
        win_start = today_local - timedelta(days=29)
    elif range_key == "90d":
        win_start = today_local - timedelta(days=89)
    elif range_key == "ytd":
        win_start = date(today_local.year, 1, 1)

    stmt = (
        select(NetWorthSnapshot)
        .where(
            NetWorthSnapshot.user_id == current_user.id,
            NetWorthSnapshot.granularity == "daily",
            NetWorthSnapshot.snapshot_date <= win_end,
        )
        .order_by(NetWorthSnapshot.snapshot_date.asc())
    )
    if win_start is not None:
        stmt = stmt.where(NetWorthSnapshot.snapshot_date >= win_start)

    snapshots = (await db.execute(stmt)).scalars().all()

    # 建立 symbol -> 持仓 ID 映射，便于走势页明细行点击下钻到持仓详情抽屉。
    pos_rows = (
        await db.execute(
            select(Position.id, Asset.symbol)
            .join(Asset, Asset.id == Position.asset_id)
            .where(Position.user_id == current_user.id, Position.quantity > ZERO)
        )
    ).all()
    pos_id_by_sym = {sym.upper(): pid for pid, sym in pos_rows}

    raw_points: list[dict[str, Any]] = []
    total_pnl = ZERO
    total_exp = ZERO
    monthly_pnl: dict[str, Decimal] = {}
    monthly_exp: dict[str, Decimal] = {}
    latest_settled_date: date | None = None

    for snap in snapshots:
        bd = snap.breakdown if isinstance(snap.breakdown, dict) else {}
        ym = snap.snapshot_date.strftime("%Y-%m")
        d_pnl = Decimal(snap.daily_pnl).quantize(MONEY_QUANT)
        d_exp = Decimal(snap.daily_expense).quantize(MONEY_QUANT)
        total_pnl += d_pnl
        total_exp += d_exp
        monthly_pnl[ym] = monthly_pnl.get(ym, ZERO) + d_pnl
        monthly_exp[ym] = monthly_exp.get(ym, ZERO) + d_exp

        settlement_status = str(bd.get("settlement_status") or "settled")
        if settlement_status not in ("settled", "pending_qdii", "intraday", "non_trading"):
            settlement_status = "settled"
        if settlement_status == "settled" and (
            latest_settled_date is None or snap.snapshot_date > latest_settled_date
        ):
            latest_settled_date = snap.snapshot_date

        stock_pnl = Decimal(str(bd.get("stock_pnl", "0"))).quantize(MONEY_QUANT)
        fund_pnl = Decimal(str(bd.get("fund_pnl", "0"))).quantize(MONEY_QUANT)
        raw_crypto_pnl = (
            bd["crypto_pnl"] if bd.get("crypto_pnl") is not None else bd.get("futures_pnl", "0")
        )
        crypto_pnl = Decimal(str(raw_crypto_pnl)).quantize(MONEY_QUANT)
        raw_pct = bd.get("daily_pnl_pct")
        d_pct = Decimal(str(raw_pct)).quantize(PCT_QUANT) if raw_pct is not None else None
        raw_nvi = bd.get("net_value_index")
        has_full_nw = bool(bd.get("has_full_net_worth", True))
        note = str(bd["note"]) if bd.get("note") else None

        parsed_items: list[DailyHoldingPnlItem] = []
        for raw_it in bd.get("items") or []:
            sym = str(raw_it.get("symbol") or raw_it.get("code") or "").strip().upper()
            if not sym:
                continue
            item_pnl = Decimal(str(raw_it.get("pnl_base", raw_it.get("profit", "0")))).quantize(
                MONEY_QUANT
            )
            if raw_it.get("change_pct") is not None:
                c_pct: Decimal | None = Decimal(str(raw_it["change_pct"])).quantize(PCT_QUANT)
            elif raw_it.get("rate") is not None:
                c_pct = (Decimal(str(raw_it["rate"])) * ONE_HUNDRED).quantize(PCT_QUANT)
            else:
                c_pct = None
            raw_cat = str(raw_it.get("category") or raw_it.get("type") or "stock")
            raw_cls = str(
                raw_it.get("asset_class") or ("CN_QDII" if raw_cat == "fund" else "CN_STOCK")
            )
            if (
                raw_cls.upper() in ("CRYPTO", "CRYPTO_FUTURES")
                or raw_cat in ("crypto", "futures")
            ):
                cat_norm = "crypto"
            elif raw_cat == "fund":
                cat_norm = "fund"
            else:
                cat_norm = "stock"
            mv_val = (
                Decimal(str(raw_it["market_value_base"])).quantize(MONEY_QUANT)
                if raw_it.get("market_value_base") is not None
                else None
            )
            parsed_items.append(
                DailyHoldingPnlItem(
                    symbol=sym,
                    name=str(raw_it.get("name") or sym),
                    asset_class=raw_cls,
                    category=cat_norm,
                    pnl_base=item_pnl,
                    change_pct=c_pct,
                    market_value_base=mv_val,
                )
            )

        raw_points.append(
            {
                "date": snap.snapshot_date,
                "net_worth": Decimal(snap.net_worth).quantize(MONEY_QUANT),
                "cash_total": Decimal(snap.cash_total).quantize(MONEY_QUANT),
                "invest_total": Decimal(snap.invest_total).quantize(MONEY_QUANT),
                "liability_total": Decimal(snap.liability_total).quantize(MONEY_QUANT),
                "daily_pnl": d_pnl,
                "daily_expense": d_exp,
                "has_estimated": snap.has_estimated,
                "daily_pnl_pct": d_pct,
                "stock_pnl": stock_pnl,
                "fund_pnl": fund_pnl,
                "crypto_pnl": crypto_pnl,
                "net_value_index": raw_nvi,
                "settlement_status": settlement_status,
                "has_full_net_worth": has_full_nw,
                "note": note,
                "items": bd.get("items") or [],
                "parsed_items": parsed_items,
            }
        )

    # 按用户本地自然日与月份聚合非投资联动收入，补齐日快照中的收支对比口径。
    daily_inc: dict[date, Decimal] = {}
    monthly_inc: dict[str, Decimal] = {}
    _, inc_end_utc = user_day_bounds_utc(win_end, current_user.timezone)
    inc_filters = [
        Transaction.user_id == current_user.id,
        Transaction.tx_type == "income",
        Transaction.occurred_at < inc_end_utc,
    ]
    if win_start is not None:
        inc_start_utc, _ = user_day_bounds_utc(win_start, current_user.timezone)
        inc_filters.append(Transaction.occurred_at >= inc_start_utc)
    inc_stmt = select(Transaction).where(*inc_filters)
    inc_rows = (await db.execute(inc_stmt)).scalars().all()
    for tx in inc_rows:
        if tx.source == "investment_link":
            continue
        tx_local_d = tx.occurred_at.astimezone(tz).date()
        amt = Decimal(tx.amount)
        daily_inc[tx_local_d] = daily_inc.get(tx_local_d, ZERO) + amt
        ym = tx_local_d.strftime("%Y-%m")
        monthly_inc[ym] = monthly_inc.get(ym, ZERO) + amt

    analytics_bundle = compute_period_analytics(raw_points)
    points_out: list[TrendPointOut] = []
    prev_full_nw: Decimal | None = None
    for p in analytics_bundle["points"]:
        nw_val: Decimal = p["net_worth"]
        has_full = bool(p["has_full_net_worth"])
        nw_delta: Decimal | None = None
        if has_full:
            if prev_full_nw is not None:
                nw_delta = (nw_val - prev_full_nw).quantize(MONEY_QUANT)
            prev_full_nw = nw_val
        points_out.append(
            TrendPointOut(
                date=p["date"],
                net_worth=nw_val,
                cash_total=p["cash_total"],
                invest_total=p["invest_total"],
                liability_total=p["liability_total"],
                daily_pnl=p["daily_pnl"],
                daily_expense=p["daily_expense"],
                daily_income=daily_inc.get(p["date"], ZERO).quantize(MONEY_QUANT),
                net_worth_delta=nw_delta,
                has_estimated=p["has_estimated"],
                daily_pnl_pct=p["daily_pnl_pct"],
                stock_pnl=p["stock_pnl"],
                fund_pnl=p["fund_pnl"],
                crypto_pnl=p["crypto_pnl"],
                cumulative_pnl=p["cumulative_pnl"],
                net_value_index=p["net_value_index"],
                settlement_status=p["settlement_status"],
                has_full_net_worth=has_full,
                note=p["note"],
                items=p["parsed_items"],
            )
        )

    all_months = sorted(set(monthly_pnl.keys()) | set(monthly_exp.keys()) | set(monthly_inc.keys()))
    monthly_compare = [
        MonthlyCompareItem(
            year_month=ym,
            invest_pnl=monthly_pnl.get(ym, ZERO).quantize(MONEY_QUANT),
            expense_total=monthly_exp.get(ym, ZERO).quantize(MONEY_QUANT),
            income_total=monthly_inc.get(ym, ZERO).quantize(MONEY_QUANT),
        )
        for ym in all_months
    ]

    a_dict = analytics_bundle["analytics"]
    analytics_out = InvestmentPeriodAnalytics(**a_dict)
    weekly_out = [PeriodSummaryItem(**x) for x in analytics_bundle["weekly_summaries"]]
    monthly_out = [PeriodSummaryItem(**x) for x in analytics_bundle["monthly_summaries"]]
    yearly_out = [PeriodSummaryItem(**x) for x in analytics_bundle["yearly_summaries"]]
    holding_attr_out = [
        HoldingCumulativeAttributionItem(
            symbol=h["symbol"],
            name=h["name"],
            asset_class=h["asset_class"],
            position_id=pos_id_by_sym.get(h["symbol"]),
            cumulative_pnl=h["cumulative_pnl"],
            win_days=h["win_days"],
            loss_days=h["loss_days"],
            latest_pnl=h["latest_pnl"],
        )
        for h in analytics_bundle["holding_attribution"]
    ]

    return DashboardTrendsResponse(
        base_currency=current_user.base_currency.upper(),
        range=range_key,
        latest_settled_date=latest_settled_date,
        points=points_out,
        monthly_compare=monthly_compare,
        total_pnl_in_range=total_pnl.quantize(MONEY_QUANT),
        total_expense_in_range=total_exp.quantize(MONEY_QUANT),
        analytics=analytics_out,
        weekly_summaries=weekly_out,
        monthly_summaries=monthly_out,
        yearly_summaries=yearly_out,
        holding_attribution=holding_attr_out,
    )


@router.get(
    "/dashboard/trends",
    response_model=DashboardTrendsResponse,
    operation_id="getDashboardTrends",
)
async def get_dashboard_trends(
    range_key: TrendRange = Query(default="30d", alias="range"),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardTrendsResponse:
    return await _build_investment_trends(
        db,
        current_user=current_user,
        range_key=range_key,
        start_date=start_date,
        end_date=end_date,
    )


@router.get(
    "/dashboard/investment-stats",
    response_model=DashboardTrendsResponse,
    operation_id="getInvestmentStats",
)
async def get_investment_stats(
    range_key: TrendRange = Query(default="all", alias="range"),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardTrendsResponse:
    return await _build_investment_trends(
        db,
        current_user=current_user,
        range_key=range_key,
        start_date=start_date,
        end_date=end_date,
    )


@router.get(
    "/dashboard/expenses",
    response_model=DashboardExpensesResponse,
    operation_id="getDashboardExpenses",
)
async def get_dashboard_expenses(
    month: str | None = Query(default=None, pattern=r"^\d{4}-\d{2}$"),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    range_key: Literal["all"] | None = Query(default=None, alias="range"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardExpensesResponse:
    return await build_dashboard_expenses_report(
        db,
        current_user=current_user,
        month=month,
        start_date=start_date,
        end_date=end_date,
        range_key=range_key,
    )


# 手动回补历史快照：单次上限 366 天，自动裁剪早于首笔投资交易及晚于今日的无效区间。
@router.post(
    "/admin/snapshots/backfill",
    response_model=SnapshotBackfillResponse,
    operation_id="backfillSnapshots",
)
async def backfill_snapshots(
    body: SnapshotBackfillRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SnapshotBackfillResponse:
    if body.end_date < body.start_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "INVALID_DATE_RANGE",
                "message": "end_date 不能早于 start_date",
                "details": {},
            },
        )
    span_days = (body.end_date - body.start_date).days + 1
    if span_days > 366:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "DATE_RANGE_TOO_LARGE",
                "message": "单次回补日期范围不能超过 366 天",
                "details": {"span_days": span_days},
            },
        )

    nav_bars_upserted = 0
    if body.fetch_official_nav:
        bar_summary = await backfill_all_active_asset_bars(db, days=min(span_days + 15, 120))
        nav_bars_upserted = bar_summary.bars_upserted

    tz = _user_tz(current_user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()
    earliest_inv_dt = await db.scalar(
        select(InvestmentTransaction.occurred_at)
        .where(InvestmentTransaction.user_id == current_user.id)
        .order_by(InvestmentTransaction.occurred_at.asc())
        .limit(1)
    )
    effective_start = body.start_date
    if earliest_inv_dt is not None:
        earliest_inv_date = earliest_inv_dt.astimezone(tz).date()
        if effective_start < earliest_inv_date:
            effective_start = earliest_inv_date
    effective_end = min(body.end_date, today_local)

    recalculated = 0
    cur = effective_start
    while cur <= effective_end:
        ok = await recalculate_daily_snapshot(
            db, current_user.id, cur, cascade_next_day=(cur == effective_end)
        )
        if ok:
            recalculated += 1
        cur += timedelta(days=1)

    await db.commit()
    return SnapshotBackfillResponse(
        start_date=body.start_date,
        end_date=body.end_date,
        dates_processed=span_days,
        nav_bars_upserted=nav_bars_upserted,
        snapshots_recalculated=recalculated,
    )
