import uuid
from calendar import monthrange
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.api.v1.budgets import _month_bounds
from app.api.v1.investments import list_positions
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Budget, Category, Transaction
from app.db.models.market import NetWorthSnapshot
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.dashboard import (
    AssetAllocationItem,
    CategoryExpenseItem,
    DailyExpensePoint,
    DailyHoldingPnlItem,
    DashboardExpensesResponse,
    DashboardTodayResponse,
    DashboardTrendsResponse,
    HoldingCumulativeAttributionItem,
    InvestmentPeriodAnalytics,
    MiniTrendPoint,
    MonthlyCompareItem,
    MonthlyExpenseSummaryItem,
    PeriodSummaryItem,
    SnapshotBackfillRequest,
    SnapshotBackfillResponse,
    TodayExpenseItem,
    TopMoverItem,
    TrendPointOut,
    TrendRange,
)
from app.schemas.ledger import BudgetOut
from app.services.analytics import ONE_HUNDRED, PCT_QUANT, compute_period_analytics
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

router = APIRouter(tags=["dashboard"])

ALLOCATION_LABELS: dict[str, str] = {
    "cash": "现金与活期",
    "CN_STOCK": "A 股 / ETF",
    "HK_STOCK": "港股",
    "US_STOCK": "美股",
    "CN_FUND": "公募基金",
    "CN_QDII": "QDII 基金",
    "CRYPTO": "加密货币",
}


def _user_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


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
    invest_total = Decimal(pos_res.summary.total_market_value).quantize(MONEY_QUANT)
    today_pnl = Decimal(pos_res.summary.total_today_pnl).quantize(MONEY_QUANT)
    total_assets = (cash_total + invest_total).quantize(MONEY_QUANT)
    net_worth = (total_assets - liability_total).quantize(MONEY_QUANT)

    live_mv = sum(
        (
            Decimal(it.market_value_base)
            for it in pos_res.items
            if it.live_status in ("live", "estimated")
        ),
        ZERO,
    )
    prev_live_base = live_mv - today_pnl
    today_pnl_pct = (
        ((today_pnl / prev_live_base) * ONE_HUNDRED).quantize(PCT_QUANT)
        if prev_live_base > ZERO and pos_res.summary.today_live_count > 0
        else None
    )

    bucket_amounts: dict[str, Decimal] = {}
    if cash_total > ZERO:
        bucket_amounts["cash"] = cash_total
    for item in pos_res.items:
        mv = Decimal(item.market_value_base)
        if mv > ZERO:
            bucket_amounts[item.asset_class] = bucket_amounts.get(item.asset_class, ZERO) + mv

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

    # Sort movers by live intraday magnitude if any active live market, else yesterday settled
    def _mover_key(x: Any) -> Decimal:
        if x.live_status in ("live", "estimated"):
            return abs(Decimal(x.live_pnl_base or "0"))
        return abs(Decimal(x.yesterday_pnl_base or "0"))

    sorted_movers = sorted(pos_res.items, key=_mover_key, reverse=True)[:5]
    top_movers = [
        TopMoverItem(
            asset_id=item.asset_id,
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
            yesterday_pnl_base=item.yesterday_pnl_base,
            yesterday_change_pct=item.yesterday_change_pct,
            live_status=item.live_status,
            price_date=item.price_date,
            is_estimated=item.is_estimated,
            valuation_detail=item.valuation_detail,
        )
        for item in sorted_movers
    ]

    # Recent snapshots for overview spark-trend
    recent_snaps = (
        await db.execute(
            select(NetWorthSnapshot)
            .where(
                NetWorthSnapshot.user_id == current_user.id,
                NetWorthSnapshot.granularity == "daily",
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

    # Today's expenses & income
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

    return DashboardTodayResponse(
        base_currency=base_ccy,
        as_of=now_utc,
        net_worth=net_worth,
        total_assets=total_assets,
        cash_total=cash_total,
        invest_total=invest_total,
        liability_total=liability_total,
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
        recent_points=recent_points[-14:],
        allocation=allocation,
        top_movers=top_movers,
        today_expenses=today_expenses_out[:20],
    )


async def _build_investment_trends(
    db: AsyncSession,
    *,
    current_user: User,
    range_key: TrendRange,
) -> DashboardTrendsResponse:
    tz = _user_tz(current_user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()

    start_date: date | None = None
    if range_key == "7d":
        start_date = today_local - timedelta(days=6)
    elif range_key == "30d":
        start_date = today_local - timedelta(days=29)
    elif range_key == "90d":
        start_date = today_local - timedelta(days=89)
    elif range_key == "ytd":
        start_date = date(today_local.year, 1, 1)

    stmt = (
        select(NetWorthSnapshot)
        .where(
            NetWorthSnapshot.user_id == current_user.id,
            NetWorthSnapshot.granularity == "daily",
        )
        .order_by(NetWorthSnapshot.snapshot_date.asc())
    )
    if start_date is not None:
        stmt = stmt.where(NetWorthSnapshot.snapshot_date >= start_date)

    snapshots = (await db.execute(stmt)).scalars().all()

    # Map symbol -> active position_id so rows in /trends can click through to PositionDetailDrawer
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
            cat_norm = "fund" if raw_cat == "fund" else "stock"
            raw_cls = str(
                raw_it.get("asset_class") or ("CN_QDII" if cat_norm == "fund" else "CN_STOCK")
            )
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
                "net_value_index": raw_nvi,
                "settlement_status": settlement_status,
                "has_full_net_worth": has_full_nw,
                "note": note,
                "items": bd.get("items") or [],
                "parsed_items": parsed_items,
            }
        )

    analytics_bundle = compute_period_analytics(raw_points)
    points_out = [
        TrendPointOut(
            date=p["date"],
            net_worth=p["net_worth"],
            cash_total=p["cash_total"],
            invest_total=p["invest_total"],
            liability_total=p["liability_total"],
            daily_pnl=p["daily_pnl"],
            daily_expense=p["daily_expense"],
            has_estimated=p["has_estimated"],
            daily_pnl_pct=p["daily_pnl_pct"],
            stock_pnl=p["stock_pnl"],
            fund_pnl=p["fund_pnl"],
            cumulative_pnl=p["cumulative_pnl"],
            net_value_index=p["net_value_index"],
            settlement_status=p["settlement_status"],
            has_full_net_worth=p["has_full_net_worth"],
            note=p["note"],
            items=p["parsed_items"],
        )
        for p in analytics_bundle["points"]
    ]

    # Monthly income for legacy compare field
    monthly_inc: dict[str, Decimal] = {}
    if start_date is not None:
        inc_start_utc, _ = user_day_bounds_utc(start_date, current_user.timezone)
        inc_stmt = select(Transaction).where(
            Transaction.user_id == current_user.id,
            Transaction.tx_type == "income",
            Transaction.occurred_at >= inc_start_utc,
        )
    else:
        inc_stmt = select(Transaction).where(
            Transaction.user_id == current_user.id,
            Transaction.tx_type == "income",
        )
    inc_rows = (await db.execute(inc_stmt)).scalars().all()
    for tx in inc_rows:
        if tx.source == "investment_link":
            continue
        ym = tx.occurred_at.astimezone(tz).strftime("%Y-%m")
        monthly_inc[ym] = monthly_inc.get(ym, ZERO) + Decimal(tx.amount)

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
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardTrendsResponse:
    return await _build_investment_trends(db, current_user=current_user, range_key=range_key)


@router.get(
    "/dashboard/investment-stats",
    response_model=DashboardTrendsResponse,
    operation_id="getInvestmentStats",
)
async def get_investment_stats(
    range_key: TrendRange = Query(default="all", alias="range"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardTrendsResponse:
    return await _build_investment_trends(db, current_user=current_user, range_key=range_key)


@router.get(
    "/dashboard/expenses",
    response_model=DashboardExpensesResponse,
    operation_id="getDashboardExpenses",
)
async def get_dashboard_expenses(
    month: str | None = Query(default=None, pattern=r"^\d{4}-\d{2}$"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DashboardExpensesResponse:
    tz = _user_tz(current_user.timezone)
    target_month = month or datetime.now(UTC).astimezone(tz).strftime("%Y-%m")
    start_utc, end_utc = _month_bounds(target_month, current_user.timezone)
    base_ccy = current_user.base_currency.upper()

    tx_rows = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.occurred_at >= start_utc,
                Transaction.occurred_at < end_utc,
            )
        )
    ).scalars().all()

    cat_rows = (
        await db.execute(select(Category).where(Category.user_id == current_user.id))
    ).scalars().all()
    cat_map = {c.id: c for c in cat_rows}
    children_by_parent: dict[uuid.UUID, list[uuid.UUID]] = {}
    for c in cat_rows:
        if c.parent_id:
            children_by_parent.setdefault(c.parent_id, []).append(c.id)

    total_expense = ZERO
    total_income = ZERO
    tx_count = 0
    spent_by_cat: dict[uuid.UUID | None, Decimal] = {}
    count_by_cat: dict[uuid.UUID | None, int] = {}
    daily_map: dict[date, Decimal] = {}

    for tx in tx_rows:
        if tx.source == "investment_link":
            continue
        amt = Decimal(tx.amount)
        if tx.tx_type == "income":
            total_income += amt
            continue
        tx_count += 1
        total_expense += amt
        spent_by_cat[tx.category_id] = spent_by_cat.get(tx.category_id, ZERO) + amt
        count_by_cat[tx.category_id] = count_by_cat.get(tx.category_id, 0) + 1
        d_local = tx.occurred_at.astimezone(tz).date()
        daily_map[d_local] = daily_map.get(d_local, ZERO) + amt

    top_cat_amount: dict[uuid.UUID | None, Decimal] = {}
    top_cat_count: dict[uuid.UUID | None, int] = {}
    for cat_id, amt in spent_by_cat.items():
        if cat_id is not None and cat_id in cat_map and cat_map[cat_id].parent_id is not None:
            top_id: uuid.UUID | None = cat_map[cat_id].parent_id
        else:
            top_id = cat_id
        top_cat_amount[top_id] = top_cat_amount.get(top_id, ZERO) + amt
        top_cat_count[top_id] = top_cat_count.get(top_id, 0) + count_by_cat.get(cat_id, 0)

    by_category: list[CategoryExpenseItem] = []
    for cat_id, amt in sorted(top_cat_amount.items(), key=lambda kv: kv[1], reverse=True):
        name = cat_map[cat_id].name if (cat_id is not None and cat_id in cat_map) else "未分类"
        ratio = (amt / total_expense).quantize(Decimal("0.0001")) if total_expense > ZERO else ZERO
        by_category.append(
            CategoryExpenseItem(
                category_id=cat_id,
                category_name=name,
                amount=amt.quantize(MONEY_QUANT),
                ratio=ratio,
                tx_count=top_cat_count.get(cat_id, 0),
            )
        )

    year, mon = map(int, target_month.split("-"))
    days_in_month = monthrange(year, mon)[1]
    cur_d = date(year, mon, 1)
    next_month_d = date(year + 1, 1, 1) if mon == 12 else date(year, mon + 1, 1)
    daily_series: list[DailyExpensePoint] = []
    while cur_d < next_month_d:
        daily_series.append(
            DailyExpensePoint(
                date=cur_d,
                amount=daily_map.get(cur_d, ZERO).quantize(MONEY_QUANT),
            )
        )
        cur_d += timedelta(days=1)

    max_expense_date: date | None = None
    max_expense_amount = ZERO
    for d_k, d_v in daily_map.items():
        if d_v > max_expense_amount:
            max_expense_amount = d_v.quantize(MONEY_QUANT)
            max_expense_date = d_k

    today_local = datetime.now(UTC).astimezone(tz).date()
    elapsed_days = (
        today_local.day
        if (today_local.year == year and today_local.month == mon)
        else days_in_month
    )
    avg_daily_expense = (
        (total_expense / Decimal(max(1, elapsed_days))).quantize(MONEY_QUANT)
        if total_expense > ZERO
        else ZERO
    )
    net_cashflow = (total_income - total_expense).quantize(MONEY_QUANT)
    saving_rate_pct = (
        ((net_cashflow / total_income) * ONE_HUNDRED).quantize(PCT_QUANT)
        if total_income > ZERO
        else None
    )

    # 6-month history for pure expense/income comparison
    hist_months: list[str] = []
    hy, hm = year, mon
    for _ in range(6):
        hist_months.append(f"{hy:04d}-{hm:02d}")
        hm -= 1
        if hm == 0:
            hm = 12
            hy -= 1
    hist_months.reverse()
    hist_start_utc, _ = _month_bounds(hist_months[0], current_user.timezone)
    hist_rows = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.occurred_at >= hist_start_utc,
                Transaction.occurred_at < end_utc,
            )
        )
    ).scalars().all()
    hist_exp: dict[str, Decimal] = {}
    hist_inc: dict[str, Decimal] = {}
    for tx in hist_rows:
        if tx.source == "investment_link":
            continue
        ym = tx.occurred_at.astimezone(tz).strftime("%Y-%m")
        amt = Decimal(tx.amount)
        if tx.tx_type == "expense":
            hist_exp[ym] = hist_exp.get(ym, ZERO) + amt
        else:
            hist_inc[ym] = hist_inc.get(ym, ZERO) + amt
    monthly_history = [
        MonthlyExpenseSummaryItem(
            year_month=ym,
            expense_total=hist_exp.get(ym, ZERO).quantize(MONEY_QUANT),
            income_total=hist_inc.get(ym, ZERO).quantize(MONEY_QUANT),
            net_cashflow=(hist_inc.get(ym, ZERO) - hist_exp.get(ym, ZERO)).quantize(MONEY_QUANT),
        )
        for ym in hist_months
    ]

    budgets_rows = (
        await db.execute(
            select(Budget).where(
                Budget.user_id == current_user.id, Budget.year_month == target_month
            )
        )
    ).scalars().all()
    budgets_out: list[BudgetOut] = []
    for b in budgets_rows:
        if b.category_id is None:
            spent = total_expense
            cat_name = None
        else:
            child_ids = children_by_parent.get(b.category_id, [])
            spent = spent_by_cat.get(b.category_id, ZERO) + sum(
                (spent_by_cat.get(cid, ZERO) for cid in child_ids), ZERO
            )
            cat_name = cat_map[b.category_id].name if b.category_id in cat_map else None

        limit_amt = Decimal(b.amount_limit).quantize(MONEY_QUANT)
        spent_amt = spent.quantize(MONEY_QUANT)
        remaining = (limit_amt - spent_amt).quantize(MONEY_QUANT)
        ratio = (spent_amt / limit_amt).quantize(Decimal("0.0001")) if limit_amt > ZERO else ZERO
        budgets_out.append(
            BudgetOut(
                id=b.id,
                category_id=b.category_id,
                category_name=cat_name,
                year_month=b.year_month,
                amount_limit=limit_amt,
                spent_amount=spent_amt,
                remaining_amount=remaining,
                usage_ratio=ratio,
                currency=b.currency,
            )
        )

    return DashboardExpensesResponse(
        month=target_month,
        base_currency=base_ccy,
        total_expense=total_expense.quantize(MONEY_QUANT),
        total_income=total_income.quantize(MONEY_QUANT),
        net_cashflow=net_cashflow,
        saving_rate_pct=saving_rate_pct,
        avg_daily_expense=avg_daily_expense,
        max_expense_date=max_expense_date,
        max_expense_amount=max_expense_amount,
        tx_count=tx_count,
        by_category=by_category,
        daily_series=daily_series,
        monthly_history=monthly_history,
        budgets=budgets_out,
    )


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

    recalculated = 0
    cur = effective_start
    while cur <= body.end_date:
        ok = await recalculate_daily_snapshot(
            db, current_user.id, cur, cascade_next_day=(cur == body.end_date)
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
