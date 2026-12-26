import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account
from app.db.models.market import AssetPriceDaily, NetWorthSnapshot
from app.db.models.user import User
from app.schemas.investments import (
    InvestmentTxOut,
    PositionDailyPnlPoint,
    PositionDetailMetrics,
    PositionDetailResponse,
    PositionItemOut,
    PositionPricePoint,
)
from app.services.analytics import (
    MONEY_QUANT,
    ONE_HUNDRED,
    PCT_QUANT,
    ZERO,
    compute_breakeven_metrics,
    next_cn_weekday,
    prev_cn_weekday,
)


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


async def build_position_detail(
    db: AsyncSession,
    *,
    current_user: User,
    position_id: uuid.UUID,
    live_position_item: PositionItemOut,
    total_portfolio_mv: Decimal,
) -> PositionDetailResponse:
    pos = await db.scalar(
        select(Position).where(Position.id == position_id, Position.user_id == current_user.id)
    )
    if pos is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "POSITION_NOT_FOUND", "message": "未找到对应持仓", "details": {}},
        )
    asset = await db.scalar(select(Asset).where(Asset.id == pos.asset_id))
    account = await db.scalar(select(Account).where(Account.id == pos.account_id))
    if asset is None or account is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "POSITION_NOT_FOUND", "message": "持仓标的或账户不存在", "details": {}},
        )

    tz = _safe_tz(current_user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()

    # 1. Total active cash across user accounts for total-asset weight
    accounts = (
        await db.execute(
            select(Account).where(
                Account.user_id == current_user.id, Account.is_archived.is_(False)
            )
        )
    ).scalars().all()
    cash_approx = sum(
        (Decimal(a.current_balance) for a in accounts if Decimal(a.current_balance) > ZERO),
        ZERO,
    )
    total_assets_approx = total_portfolio_mv + cash_approx
    mv_base = Decimal(live_position_item.market_value_base)
    portfolio_weight_pct = (
        ((mv_base / total_portfolio_mv) * ONE_HUNDRED).quantize(PCT_QUANT)
        if total_portfolio_mv > ZERO
        else Decimal("0.00")
    )
    total_asset_weight_pct = (
        ((mv_base / total_assets_approx) * ONE_HUNDRED).quantize(PCT_QUANT)
        if total_assets_approx > ZERO
        else Decimal("0.00")
    )

    # 2. Transactions for this position
    tx_rows = (
        await db.execute(
            select(InvestmentTransaction)
            .where(
                InvestmentTransaction.user_id == current_user.id,
                InvestmentTransaction.account_id == pos.account_id,
                InvestmentTransaction.asset_id == pos.asset_id,
            )
            .order_by(
                InvestmentTransaction.occurred_at.desc(),
                InvestmentTransaction.created_at.desc(),
            )
        )
    ).scalars().all()

    transactions = [
        InvestmentTxOut(
            id=tx.id,
            account_id=tx.account_id,
            account_name=account.name,
            asset_id=tx.asset_id,
            asset_class=asset.asset_class,  # type: ignore[arg-type]
            symbol=asset.symbol,
            asset_name=asset.name,
            event_type=tx.event_type,  # type: ignore[arg-type]
            quantity_delta=tx.quantity_delta,
            unit_price=tx.unit_price,
            fee=tx.fee,
            currency=tx.currency,
            fx_rate_used=tx.fx_rate_used,
            linked_tx_id=tx.linked_tx_id,
            occurred_at=tx.occurred_at,
            note=tx.note,
            created_at=tx.created_at,
        )
        for tx in tx_rows
    ]
    first_tx_date: date | None = (
        tx_rows[-1].occurred_at.astimezone(tz).date() if tx_rows else None
    )
    holding_days = (today_local - first_tx_date).days + 1 if first_tx_date else 0

    # 3. Price series (last 90 bars from asset_prices_daily)
    price_rows = (
        await db.execute(
            select(AssetPriceDaily)
            .where(
                AssetPriceDaily.asset_id == asset.id,
                AssetPriceDaily.is_estimated.is_(False),
            )
            .order_by(AssetPriceDaily.trade_date.asc())
        )
    ).scalars().all()
    price_series = [
        PositionPricePoint(
            trade_date=r.trade_date,
            close_price=Decimal(r.close_price),
            is_estimated=r.is_estimated,
        )
        for r in price_rows[-90:]
    ]
    # Append today's live price if newer than latest stored bar
    live_price = Decimal(live_position_item.latest_price)
    if (
        live_price > ZERO
        and live_position_item.live_pnl_base is not None
        and (not price_series or price_series[-1].trade_date < today_local)
    ):
        price_series.append(
            PositionPricePoint(
                trade_date=today_local,
                close_price=live_price,
                is_estimated=live_position_item.is_estimated,
            )
        )

    period_high = max((p.close_price for p in price_series), default=None)
    period_low = min((p.close_price for p in price_series), default=None)

    # 4. Daily P&L series: merge daily snapshot items for this symbol + fallback from bars
    today_local = datetime.now(UTC).astimezone(_safe_tz(current_user.timezone)).date()
    snap_rows = (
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

    bar_dates_set = {r.trade_date for r in price_rows}
    sym_upper = asset.symbol.upper()
    pnl_by_date: dict[date, tuple[Decimal, Decimal | None, str]] = {}
    for snap in snap_rows:
        bd = snap.breakdown if isinstance(snap.breakdown, dict) else {}
        raw_status = str(bd.get("settlement_status") or "settled")
        if raw_status == "non_trading":
            asset_status = "non_trading"
        elif asset.asset_class != "CRYPTO" and snap.snapshot_date.weekday() >= 5:
            asset_status = "settled" if snap.snapshot_date in bar_dates_set else "non_trading"
        elif asset.asset_class == "CN_QDII":
            asset_status = (
                "settled"
                if prev_cn_weekday(snap.snapshot_date) in bar_dates_set
                else raw_status
            )
        elif snap.snapshot_date in bar_dates_set:
            asset_status = "settled"
        elif raw_status == "pending_qdii":
            asset_status = "settled" if snap.snapshot_date < today_local else "intraday"
        else:
            asset_status = raw_status
        for item in bd.get("items") or []:
            item_sym = str(item.get("symbol") or item.get("code") or "").strip().upper()
            if item_sym == sym_upper:
                pnl_val = Decimal(str(item.get("pnl_base", item.get("profit", "0")))).quantize(
                    MONEY_QUANT
                )
                raw_pct = item.get("change_pct")
                if raw_pct is not None:
                    pct_val: Decimal | None = Decimal(str(raw_pct)).quantize(PCT_QUANT)
                elif item.get("rate") is not None:
                    pct_val = (Decimal(str(item["rate"])) * ONE_HUNDRED).quantize(PCT_QUANT)
                else:
                    pct_val = None
                pnl_by_date[snap.snapshot_date] = (pnl_val, pct_val, asset_status)
                break

    # Supplement missing bar dates (if user initialized recently and wants bar-derived attribution)
    if not pnl_by_date and price_rows:
        fx = Decimal(live_position_item.current_fx_rate)
        prev_p: Decimal | None = None
        for r in price_rows[-30:]:
            close_p = Decimal(r.close_price)
            p_base = Decimal(r.prev_close) if r.prev_close is not None else prev_p
            prev_p = close_p
            if p_base is not None and p_base > ZERO:
                d_attr = (
                    next_cn_weekday(r.trade_date)
                    if asset.asset_class == "CN_QDII"
                    else r.trade_date
                )
                if d_attr <= today_local:
                    d_pnl = (pos.quantity * (close_p - p_base) * fx).quantize(MONEY_QUANT)
                    d_pct = (((close_p - p_base) / p_base) * ONE_HUNDRED).quantize(PCT_QUANT)
                    pnl_by_date[d_attr] = (d_pnl, d_pct, "settled")

    # Overlay today's authoritative per-asset state so stale portfolio snapshots never mask it
    if pos.quantity > ZERO:
        has_today_settled_bar = (
            (today_local.weekday() < 5 and prev_cn_weekday(today_local) in bar_dates_set)
            if asset.asset_class == "CN_QDII"
            else (today_local in bar_dates_set)
        )
        live_pnl_val = (
            Decimal(live_position_item.live_pnl_base).quantize(MONEY_QUANT)
            if live_position_item.live_pnl_base is not None
            else None
        )
        live_pct_val = (
            Decimal(live_position_item.live_change_pct).quantize(PCT_QUANT)
            if live_position_item.live_change_pct is not None
            else None
        )
        if has_today_settled_bar:
            if today_local not in pnl_by_date or pnl_by_date[today_local][2] != "settled":
                if live_pnl_val is not None:
                    pnl_by_date[today_local] = (live_pnl_val, live_pct_val, "settled")
                elif today_local in pnl_by_date:
                    prev_d_pnl, prev_d_pct, _ = pnl_by_date[today_local]
                    pnl_by_date[today_local] = (prev_d_pnl, prev_d_pct, "settled")
        elif live_pnl_val is not None:
            today_status = (
                "settled"
                if (
                    asset.asset_class not in ("CN_QDII", "CN_FUND")
                    and live_position_item.live_status == "closed"
                )
                else "intraday"
            )
            pnl_by_date[today_local] = (live_pnl_val, live_pct_val, today_status)
        elif live_position_item.live_status == "pending_nav" and today_local.weekday() < 5:
            pnl_by_date[today_local] = (ZERO, None, "pending_qdii")
        elif live_position_item.live_status == "closed" and today_local.weekday() < 5:
            pnl_by_date.pop(today_local, None)

    daily_pnl_series: list[PositionDailyPnlPoint] = []
    running_cum = ZERO
    win_days = 0
    loss_days = 0
    flat_days = 0
    best_day: tuple[date, Decimal] | None = None
    worst_day: tuple[date, Decimal] | None = None

    for d in sorted(pnl_by_date.keys()):
        d_pnl, d_pct, d_status = pnl_by_date[d]
        running_cum = (running_cum + d_pnl).quantize(MONEY_QUANT)
        if d_status not in ("non_trading", "pending_qdii"):
            if d_pnl > ZERO:
                win_days += 1
            elif d_pnl < ZERO:
                loss_days += 1
            else:
                flat_days += 1
            if best_day is None or d_pnl > best_day[1]:
                best_day = (d, d_pnl)
            if worst_day is None or d_pnl < worst_day[1]:
                worst_day = (d, d_pnl)
        daily_pnl_series.append(
            PositionDailyPnlPoint(
                date=d,
                daily_pnl=d_pnl,
                change_pct=d_pct,
                cumulative_pnl=running_cum,
                settlement_status=d_status,
            )
        )

    total_active_days = win_days + loss_days + flat_days
    win_rate_pct = (
        ((Decimal(win_days) / Decimal(total_active_days)) * ONE_HUNDRED).quantize(PCT_QUANT)
        if total_active_days > 0
        else None
    )

    breakeven_gain_pct, profit_cushion_pct = compute_breakeven_metrics(
        avg_cost=pos.avg_cost, latest_price=live_price
    )
    cost_base = Decimal(live_position_item.cost_basis_base)
    total_return_base = (
        Decimal(live_position_item.unrealized_pnl_base)
        + Decimal(live_position_item.realized_pnl_base)
        + Decimal(live_position_item.dividend_total_base)
    ).quantize(MONEY_QUANT)
    total_return_pct = (
        ((total_return_base / cost_base) * ONE_HUNDRED).quantize(PCT_QUANT)
        if cost_base > ZERO
        else None
    )

    metrics = PositionDetailMetrics(
        portfolio_weight_pct=portfolio_weight_pct,
        total_asset_weight_pct=total_asset_weight_pct,
        breakeven_gain_pct=breakeven_gain_pct,
        profit_cushion_pct=profit_cushion_pct,
        total_return_base=total_return_base,
        total_return_pct=total_return_pct,
        holding_days=holding_days,
        first_tx_date=first_tx_date,
        period_high_price=period_high,
        period_low_price=period_low,
        win_days=win_days,
        loss_days=loss_days,
        flat_days=flat_days,
        win_rate_pct=win_rate_pct,
        best_day_date=best_day[0] if best_day else None,
        best_day_pnl=best_day[1] if best_day else None,
        worst_day_date=worst_day[0] if worst_day else None,
        worst_day_pnl=worst_day[1] if worst_day else None,
        cumulative_daily_pnl=running_cum,
    )

    return PositionDetailResponse(
        position=live_position_item,
        metrics=metrics,
        price_series=price_series,
        daily_pnl_series=daily_pnl_series,
        transactions=transactions,
    )
