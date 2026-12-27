"""Read-only daily history builder for a single account (cash, liability, or investment)."""

import uuid
from collections import defaultdict
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import HTTPException, status
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import ExchangeConnection, ExchangeDailyPnl
from app.db.models.investment import Asset, InvestmentTransaction
from app.db.models.ledger import Account, Transaction
from app.db.models.market import AssetPriceDaily, FxRateDaily
from app.db.models.user import User
from app.schemas.ledger import (
    AccountDailyHistoryPoint,
    AccountDailyHistoryResponse,
    AccountGroup,
)
from app.services.ledger import compute_balance_deltas
from app.services.market.fx import normalize_fx_currency
from app.services.portfolio import ReplayEvent, replay_position_events
from app.services.snapshot import FX_ONE, MONEY_QUANT, ZERO, user_day_bounds_utc


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


def _classify_group(account_type: str) -> AccountGroup:
    if account_type == "credit_card":
        return "liability"
    if account_type in ("brokerage_cash", "exchange_cash"):
        return "investment"
    return "cash"


def _tx_delta_for_account(tx: Transaction, account_id: uuid.UUID) -> Decimal:
    src_delta, dst_delta = compute_balance_deltas(
        tx.tx_type,
        Decimal(tx.amount),
        Decimal(tx.to_amount) if tx.to_amount is not None else None,
    )
    delta = ZERO
    if tx.account_id == account_id:
        delta += src_delta
    if tx.tx_type == "transfer" and tx.to_account_id == account_id:
        delta += dst_delta
    return delta.quantize(MONEY_QUANT)


async def _load_fx_rates_offline(
    db: AsyncSession,
    currencies: set[str],
    base_currency: str,
    end_date: date,
) -> dict[str, list[tuple[date, Decimal]]]:
    """Load persisted FxRateDaily history offline (never blocks on external HTTP)."""
    base_norm = normalize_fx_currency(base_currency)
    needed = {
        normalize_fx_currency(c) for c in currencies if normalize_fx_currency(c) != base_norm
    }
    if not needed:
        return {}
    rows = (
        await db.execute(
            select(
                FxRateDaily.base_currency,
                FxRateDaily.rate_date,
                FxRateDaily.rate,
            )
            .where(
                FxRateDaily.base_currency.in_(needed),
                FxRateDaily.quote_currency == base_norm,
                FxRateDaily.rate_date <= end_date,
            )
            .order_by(FxRateDaily.rate_date.asc())
        )
    ).all()
    history: dict[str, list[tuple[date, Decimal]]] = defaultdict(list)
    for ccy, rate_date, rate in rows:
        if rate is not None and Decimal(rate) > ZERO:
            history[str(ccy).upper()].append((rate_date, Decimal(rate)))
    return history


def _pick_fx_rate(
    fx_history: dict[str, list[tuple[date, Decimal]]],
    currency: str,
    base_currency: str,
    target_date: date,
) -> Decimal:
    src = normalize_fx_currency(currency)
    base = normalize_fx_currency(base_currency)
    if src == base:
        return FX_ONE
    series = fx_history.get(src) or []
    chosen = FX_ONE
    for rate_date, rate in series:
        if rate_date <= target_date:
            chosen = rate
        else:
            break
    return chosen


def _pick_price(
    prices: list[tuple[date, Decimal]],
    target_date: date,
    fallback: Decimal,
) -> Decimal:
    chosen: Decimal | None = None
    for trade_date, close_price in prices:
        if trade_date <= target_date:
            chosen = close_price
        else:
            break
    return chosen if chosen is not None else fallback


async def _compute_investment_mv_by_day(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    account_id: uuid.UUID,
    tz: ZoneInfo,
    days: list[date],
    base_currency: str,
    fx_history: dict[str, list[tuple[date, Decimal]]],
) -> tuple[dict[date, Decimal], set[str]]:
    """Replay holdings & persisted exchange futures equity offline for each requested date."""
    end_date = days[-1]
    _, end_utc = user_day_bounds_utc(end_date, str(tz))
    inv_rows = (
        await db.execute(
            select(InvestmentTransaction, Asset)
            .join(Asset, InvestmentTransaction.asset_id == Asset.id)
            .where(
                InvestmentTransaction.user_id == user_id,
                InvestmentTransaction.account_id == account_id,
                InvestmentTransaction.occurred_at < end_utc,
            )
            .order_by(
                InvestmentTransaction.occurred_at.asc(),
                InvestmentTransaction.created_at.asc(),
            )
        )
    ).all()

    events_by_asset: dict[uuid.UUID, list[tuple[date, ReplayEvent]]] = defaultdict(list)
    asset_map: dict[uuid.UUID, Asset] = {}
    currencies: set[str] = set()
    for tx, asset in inv_rows:
        asset_map[asset.id] = asset
        currencies.add(asset.currency.upper())
        local_day = tx.occurred_at.astimezone(tz).date()
        events_by_asset[asset.id].append(
            (
                local_day,
                ReplayEvent(
                    event_type=tx.event_type,
                    quantity_delta=Decimal(tx.quantity_delta),
                    unit_price=Decimal(tx.unit_price),
                    fee=Decimal(tx.fee),
                    fx_rate_used=Decimal(tx.fx_rate_used),
                    occurred_at=tx.occurred_at,
                ),
            )
        )

    prices_by_asset: dict[uuid.UUID, list[tuple[date, Decimal]]] = defaultdict(list)
    if asset_map:
        price_rows = (
            await db.execute(
                select(
                    AssetPriceDaily.asset_id,
                    AssetPriceDaily.trade_date,
                    AssetPriceDaily.close_price,
                )
                .where(
                    AssetPriceDaily.asset_id.in_(list(asset_map.keys())),
                    AssetPriceDaily.trade_date <= end_date,
                )
                .order_by(AssetPriceDaily.trade_date.asc())
            )
        ).all()
        for asset_id, trade_date, close_price in price_rows:
            prices_by_asset[asset_id].append((trade_date, Decimal(close_price)))

    conns = (
        await db.execute(
            select(ExchangeConnection).where(
                ExchangeConnection.user_id == user_id,
                ExchangeConnection.spot_account_id == account_id,
            )
        )
    ).scalars().all()
    pnl_by_conn: dict[uuid.UUID, list[tuple[date, Decimal]]] = defaultdict(list)
    if conns:
        currencies.add("USD")
        pnl_rows = (
            await db.execute(
                select(
                    ExchangeDailyPnl.connection_id,
                    ExchangeDailyPnl.trade_date,
                    ExchangeDailyPnl.actual_equity_usd,
                )
                .where(
                    ExchangeDailyPnl.user_id == user_id,
                    ExchangeDailyPnl.connection_id.in_([c.id for c in conns]),
                    ExchangeDailyPnl.trade_date <= end_date,
                )
                .order_by(ExchangeDailyPnl.trade_date.asc())
            )
        ).all()
        for conn_id, trade_date, equity_usd in pnl_rows:
            pnl_by_conn[conn_id].append((trade_date, Decimal(equity_usd)))

    # If extra currencies were discovered, reload FX once offline.
    missing_fx = {
        normalize_fx_currency(c)
        for c in currencies
        if normalize_fx_currency(c) != normalize_fx_currency(base_currency)
        and normalize_fx_currency(c) not in fx_history
    }
    if missing_fx:
        extra = await _load_fx_rates_offline(db, missing_fx, base_currency, end_date)
        fx_history.update(extra)

    # Incremental chronological replay across all dates up to end_date.
    mv_by_day: dict[date, Decimal] = {}
    cursor_idx: dict[uuid.UUID, int] = {aid: 0 for aid in asset_map}
    accum_events: dict[uuid.UUID, list[ReplayEvent]] = defaultdict(list)
    state_qty_cost: dict[uuid.UUID, tuple[Decimal, Decimal]] = {}

    for d in days:
        total_mv = ZERO
        for aid, asset in asset_map.items():
            ev_list = events_by_asset[aid]
            idx = cursor_idx[aid]
            changed = False
            while idx < len(ev_list) and ev_list[idx][0] <= d:
                accum_events[aid].append(ev_list[idx][1])
                idx += 1
                changed = True
            cursor_idx[aid] = idx
            if changed:
                try:
                    replayed = replay_position_events(accum_events[aid])
                    state_qty_cost[aid] = (replayed.quantity, replayed.avg_cost)
                except HTTPException:
                    state_qty_cost[aid] = (ZERO, ZERO)
            qty, avg_cost = state_qty_cost.get(aid, (ZERO, ZERO))
            if qty <= ZERO:
                continue
            px = _pick_price(prices_by_asset[aid], d, avg_cost)
            fx = _pick_fx_rate(fx_history, asset.currency, base_currency, d)
            total_mv += (qty * px * fx).quantize(MONEY_QUANT)

        if conns:
            usd_fx = _pick_fx_rate(fx_history, "USD", base_currency, d)
            for conn in conns:
                chosen_eq: Decimal | None = None
                for td, eq_usd in pnl_by_conn[conn.id]:
                    if td <= d:
                        chosen_eq = eq_usd
                    else:
                        break
                if chosen_eq is None and d >= conn.created_at.astimezone(tz).date():
                    chosen_eq = Decimal(conn.actual_equity_usd)
                if chosen_eq is not None and chosen_eq > ZERO:
                    total_mv += (chosen_eq * usd_fx).quantize(MONEY_QUANT)

        mv_by_day[d] = total_mv.quantize(MONEY_QUANT)

    return mv_by_day, currencies


async def build_account_daily_history(
    db: AsyncSession,
    *,
    current_user: User,
    account: Account,
    start_date: date | None = None,
    end_date: date | None = None,
) -> AccountDailyHistoryResponse:
    tz = _safe_tz(current_user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()
    base_ccy = current_user.base_currency.upper()
    acc_ccy = account.currency.upper()
    group = _classify_group(account.account_type)

    eff_start = start_date if start_date is not None else today_local.replace(day=1)
    raw_end = end_date if end_date is not None else today_local
    if raw_end < eff_start:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "INVALID_DATE_RANGE",
                "message": "end_date 不能早于 start_date",
                "details": {},
            },
        )
    span_days = (raw_end - eff_start).days + 1
    if span_days > 366:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "DATE_RANGE_TOO_LARGE",
                "message": "单次查询日期范围不能超过 366 天",
                "details": {"span_days": span_days},
            },
        )

    eff_end = min(raw_end, today_local)
    if eff_start > eff_end:
        return AccountDailyHistoryResponse(
            account_id=account.id,
            account_name=account.name,
            account_type=account.account_type,
            group=group,
            currency=acc_ccy,
            base_currency=base_ccy,
            start_date=eff_start,
            end_date=eff_end,
            current_balance=Decimal(account.current_balance).quantize(MONEY_QUANT),
            total_inflow=ZERO.quantize(MONEY_QUANT),
            total_outflow=ZERO.quantize(MONEY_QUANT),
            net_change=ZERO.quantize(MONEY_QUANT),
            points=[],
        )

    baseline_date = eff_start - timedelta(days=1)
    start_utc, _ = user_day_bounds_utc(eff_start, current_user.timezone)

    tx_rows = (
        await db.execute(
            select(Transaction)
            .where(
                Transaction.user_id == current_user.id,
                or_(
                    Transaction.account_id == account.id,
                    Transaction.to_account_id == account.id,
                ),
                Transaction.occurred_at >= start_utc,
            )
            .order_by(Transaction.occurred_at.asc())
        )
    ).scalars().all()

    inflow_by_day: dict[date, Decimal] = defaultdict(lambda: ZERO)
    outflow_by_day: dict[date, Decimal] = defaultdict(lambda: ZERO)
    net_by_day: dict[date, Decimal] = defaultdict(lambda: ZERO)
    cnt_by_day: dict[date, int] = defaultdict(int)
    delta_after_end = ZERO

    for tx in tx_rows:
        local_day = tx.occurred_at.astimezone(tz).date()
        delta = _tx_delta_for_account(tx, account.id)
        if local_day > eff_end:
            delta_after_end += delta
            continue
        if local_day < eff_start:
            continue
        net_by_day[local_day] += delta
        cnt_by_day[local_day] += 1
        if delta > ZERO:
            inflow_by_day[local_day] += delta
        elif delta < ZERO:
            outflow_by_day[local_day] += abs(delta)

    days: list[date] = []
    cur = eff_start
    while cur <= eff_end:
        days.append(cur)
        cur += timedelta(days=1)

    # Walk backwards from current_balance - delta_after_end to get closing balance per day.
    closing_by_day: dict[date, Decimal] = {}
    running = (Decimal(account.current_balance) - delta_after_end).quantize(MONEY_QUANT)
    for d in reversed(days):
        closing_by_day[d] = running
        running = (running - net_by_day[d]).quantize(MONEY_QUANT)
    baseline_cash = running

    fx_history = await _load_fx_rates_offline(db, {acc_ccy}, base_ccy, eff_end)
    mv_by_day: dict[date, Decimal] = {}
    if group == "investment":
        mv_by_day, _ = await _compute_investment_mv_by_day(
            db,
            user_id=current_user.id,
            account_id=account.id,
            tz=tz,
            days=[baseline_date, *days],
            base_currency=base_ccy,
            fx_history=fx_history,
        )

    prev_total_asset = (
        baseline_cash * _pick_fx_rate(fx_history, acc_ccy, base_ccy, baseline_date)
        + mv_by_day.get(baseline_date, ZERO)
    ).quantize(MONEY_QUANT)

    points: list[AccountDailyHistoryPoint] = []
    total_inflow = ZERO
    total_outflow = ZERO
    total_net = ZERO

    for d in days:
        inf = inflow_by_day[d].quantize(MONEY_QUANT)
        outf = outflow_by_day[d].quantize(MONEY_QUANT)
        net = net_by_day[d].quantize(MONEY_QUANT)
        closing = closing_by_day[d]
        fx = _pick_fx_rate(fx_history, acc_ccy, base_ccy, d)
        invest_mv = mv_by_day.get(d, ZERO).quantize(MONEY_QUANT)
        total_asset = (closing * fx + invest_mv).quantize(MONEY_QUANT)
        delta_asset = (total_asset - prev_total_asset).quantize(MONEY_QUANT)
        prev_total_asset = total_asset

        total_inflow += inf
        total_outflow += outf
        total_net += net
        points.append(
            AccountDailyHistoryPoint(
                date=d,
                inflow=inf,
                outflow=outf,
                net_change=net,
                closing_balance=closing,
                invest_market_value_base=invest_mv,
                total_asset_base=total_asset,
                total_asset_delta_base=delta_asset,
                tx_count=cnt_by_day[d],
            )
        )

    return AccountDailyHistoryResponse(
        account_id=account.id,
        account_name=account.name,
        account_type=account.account_type,
        group=group,
        currency=acc_ccy,
        base_currency=base_ccy,
        start_date=eff_start,
        end_date=eff_end,
        current_balance=Decimal(account.current_balance).quantize(MONEY_QUANT),
        total_inflow=total_inflow.quantize(MONEY_QUANT),
        total_outflow=total_outflow.quantize(MONEY_QUANT),
        net_change=total_net.quantize(MONEY_QUANT),
        points=points,
    )
