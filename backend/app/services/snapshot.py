import asyncio
import logging
import uuid
from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Transaction
from app.db.models.market import AssetPriceDaily, FxRateDaily, NetWorthSnapshot
from app.db.models.user import User
from app.services.analytics import (
    classify_holding_category,
    resolve_equity_live_state,
    resolve_settlement_bar_for_day,
)
from app.services.exchange.aggregation import get_user_futures_daily_for_date
from app.services.ledger import compute_balance_deltas
from app.services.market.base import QuoteData
from app.services.market.fx import FxService, normalize_fx_currency
from app.services.market.quote_cache import is_quote_from_current_day
from app.services.market.quote_scheduler import get_user_refresh_mode
from app.services.market.quote_sync import read_portfolio_quotes_swr
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)
from app.services.portfolio import ReplayEvent, replay_position_events

logger = logging.getLogger(__name__)

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")
PCT_QUANT = Decimal("0.01")
ONE_HUNDRED = Decimal("100")
FX_ONE = Decimal("1.00000000")


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


def user_day_bounds_utc(target_date: date, tz_name: str) -> tuple[datetime, datetime]:
    """Return [start_utc, end_utc) for a calendar date in the user's primary timezone."""
    tz = _safe_tz(tz_name)
    start_local = datetime.combine(target_date, time(0, 0, 0), tzinfo=tz)
    end_local = start_local + timedelta(days=1)
    return start_local.astimezone(UTC), end_local.astimezone(UTC)


def compute_daily_pnl_net_of_flows(
    *,
    invest_total_today: Decimal,
    invest_total_prev: Decimal | None,
    buy_inflow_base: Decimal,
    sell_outflow_base: Decimal,
    cash_dividend_base: Decimal,
) -> Decimal:
    """Legacy flow-adjusted net worth delta helper (retained for unit test compatibility)."""
    if invest_total_prev is None:
        return cash_dividend_base.quantize(MONEY_QUANT)
    net_inflow = buy_inflow_base - sell_outflow_base
    pnl = (invest_total_today - invest_total_prev) - net_inflow + cash_dividend_base
    return pnl.quantize(MONEY_QUANT)


def split_cash_and_liability(
    balances_in_base: list[tuple[str, Decimal]],
) -> tuple[Decimal, Decimal]:
    """Split account balances (account_type, base_amount) into (cash_total, liability_total)."""
    cash_total = ZERO
    liability_total = ZERO
    for _acc_type, amt_base in balances_in_base:
        if amt_base < ZERO:
            liability_total += abs(amt_base)
        else:
            cash_total += amt_base
    return cash_total.quantize(MONEY_QUANT), liability_total.quantize(MONEY_QUANT)


def _account_active_on_date(acc: Account, target_date: date, tz: ZoneInfo) -> bool:
    """Keep archived accounts in historical balance replays strictly before their archive date."""
    if not acc.is_archived:
        return True
    if acc.updated_at is None:
        return False
    return target_date < acc.updated_at.astimezone(tz).date()


def resolve_weekend_crypto_settlement_status(
    *,
    settlement_status: str,
    target_date: date,
    today_local: date,
    fut_eq: Decimal,
    fut_pnl: Decimal,
    crypto_pnl: Decimal,
) -> str:
    """Promote weekend non_trading to intraday/settled when 7x24 crypto is active."""
    if (
        settlement_status == "non_trading"
        and target_date.weekday() >= 5
        and (fut_eq > ZERO or fut_pnl != ZERO or crypto_pnl != ZERO)
    ):
        return "intraday" if target_date == today_local else "settled"
    return settlement_status


async def get_fx_rate_as_of(
    db: AsyncSession,
    base_currency: str,
    quote_currency: str,
    as_of_date: date,
    fx_service: FxService | None = None,
) -> Decimal:
    base = normalize_fx_currency(base_currency)
    quote = normalize_fx_currency(quote_currency)
    if base == quote:
        return FX_ONE

    stmt = (
        select(FxRateDaily.rate)
        .where(
            FxRateDaily.base_currency == base,
            FxRateDaily.quote_currency == quote,
            FxRateDaily.rate_date <= as_of_date,
        )
        .order_by(FxRateDaily.rate_date.desc())
        .limit(1)
    )
    rate = await db.scalar(stmt)
    if rate is not None and rate > ZERO:
        return Decimal(rate)

    svc = fx_service or get_fx_service()
    if hasattr(svc, "get_cached_rate"):
        cached_fx = svc.get_cached_rate(base, quote)
        if cached_fx is not None and cached_fx.rate > ZERO:
            return cached_fx.rate
    try:
        live = await asyncio.wait_for(svc.get_rate(base, quote), timeout=2.0)
        if live is not None and live.rate > ZERO:
            return live.rate
    except Exception:
        pass
    return FX_ONE


async def _compute_day_flows_and_expense(
    db: AsyncSession,
    *,
    user: User,
    target_date: date,
    fx_cache: dict[str, Decimal],
) -> tuple[Decimal, Decimal, Decimal, Decimal]:
    """Return (buy_inflow_base, sell_outflow_base, cash_dividend_base, daily_expense_base).

    INITIAL events establish historical baseline and MUST NOT count as same-day buy inflow.
    """
    start_utc, end_utc = user_day_bounds_utc(target_date, user.timezone)
    base_ccy = user.base_currency.upper()

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, target_date)
        return fx_cache[c]

    inv_rows = (
        await db.execute(
            select(InvestmentTransaction).where(
                InvestmentTransaction.user_id == user.id,
                InvestmentTransaction.occurred_at >= start_utc,
                InvestmentTransaction.occurred_at < end_utc,
            )
        )
    ).scalars().all()

    buy_inflow = ZERO
    sell_outflow = ZERO
    cash_dividend = ZERO
    for row in inv_rows:
        fx = row.fx_rate_used if row.fx_rate_used > ZERO else await _rate(row.currency)
        if row.event_type == "BUY":
            buy_inflow += (abs(row.quantity_delta) * row.unit_price + row.fee) * fx
        elif row.event_type == "SELL":
            sell_outflow += max(ZERO, abs(row.quantity_delta) * row.unit_price - row.fee) * fx
        elif row.event_type == "DIVIDEND_CASH":
            raw_div = (
                row.quantity_delta * row.unit_price - row.fee
                if (row.quantity_delta > ZERO and row.unit_price > ZERO)
                else row.unit_price - row.fee
            )
            cash_dividend += raw_div * fx

    tx_rows = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user.id,
                Transaction.tx_type == "expense",
                Transaction.occurred_at >= start_utc,
                Transaction.occurred_at < end_utc,
            )
        )
    ).scalars().all()

    daily_expense = ZERO
    for tx in tx_rows:
        if tx.source == "investment_link":
            continue
        fx = await _rate(tx.currency)
        daily_expense += Decimal(tx.amount) * fx

    return (
        buy_inflow.quantize(MONEY_QUANT),
        sell_outflow.quantize(MONEY_QUANT),
        cash_dividend.quantize(MONEY_QUANT),
        daily_expense.quantize(MONEY_QUANT),
    )


async def _load_bars_by_asset(
    db: AsyncSession,
    asset_ids: list[uuid.UUID],
    max_date: date,
) -> dict[uuid.UUID, dict[date, tuple[Decimal, Decimal | None]]]:
    if not asset_ids:
        return {}
    rows = (
        await db.execute(
            select(AssetPriceDaily)
            .where(
                AssetPriceDaily.asset_id.in_(asset_ids),
                AssetPriceDaily.trade_date <= max_date,
                AssetPriceDaily.is_estimated.is_(False),
            )
            .order_by(AssetPriceDaily.asset_id.asc(), AssetPriceDaily.trade_date.asc())
        )
    ).scalars().all()
    out: dict[uuid.UUID, dict[date, tuple[Decimal, Decimal | None]]] = {}
    for row in rows:
        out.setdefault(row.asset_id, {})[row.trade_date] = (
            Decimal(row.close_price),
            Decimal(row.prev_close) if row.prev_close is not None else None,
        )
    return out


async def _compute_day_attribution_from_events(
    *,
    target_date: date,
    today_local: date,
    start_utc: datetime,
    end_utc: datetime,
    inv_rows: list[InvestmentTransaction],
    assets_map: dict[uuid.UUID, Asset],
    bars_by_asset: dict[uuid.UUID, dict[date, tuple[Decimal, Decimal | None]]],
    live_quotes_by_asset: dict[uuid.UUID, QuoteData] | None,
    rate_fn: Any,
    user_tz: ZoneInfo = ZoneInfo("Asia/Shanghai"),
) -> tuple[
    Decimal,
    Decimal,
    Decimal,
    Decimal | None,
    str,
    bool,
    dict[str, Decimal],
    list[dict[str, Any]],
]:
    """Compute per-holding day P&L attribution using publication-date settlement rules."""
    events_by_key: dict[tuple[uuid.UUID, uuid.UUID], list[InvestmentTransaction]] = {}
    for row in inv_rows:
        if row.occurred_at < end_utc:
            events_by_key.setdefault((row.account_id, row.asset_id), []).append(row)

    invest_total = ZERO
    stock_pnl = ZERO
    fund_pnl = ZERO
    crypto_spot_pnl = ZERO
    has_estimated = False
    qdii_pending = False
    used_live = False
    any_settled_bar = False
    by_class: dict[str, Decimal] = {}
    item_agg: dict[str, dict[str, Any]] = {}

    for (_acc_id, aid), rows in events_by_key.items():
        rows_sorted = sorted(rows, key=lambda r: (r.occurred_at, r.created_at, r.id))
        prior_events = [
            ReplayEvent(
                event_type=r.event_type,
                quantity_delta=r.quantity_delta,
                unit_price=r.unit_price,
                fee=r.fee,
                fx_rate_used=r.fx_rate_used,
                occurred_at=r.occurred_at,
            )
            for r in rows_sorted
            if r.occurred_at < start_utc
        ]
        day_rows = [r for r in rows_sorted if start_utc <= r.occurred_at < end_utc]
        all_events = [
            ReplayEvent(
                event_type=r.event_type,
                quantity_delta=r.quantity_delta,
                unit_price=r.unit_price,
                fee=r.fee,
                fx_rate_used=r.fx_rate_used,
                occurred_at=r.occurred_at,
            )
            for r in rows_sorted
        ]

        prior_state = replay_position_events(prior_events)
        end_state = replay_position_events(all_events)

        # INITIAL rows on target_date represent carried-in opening positions, not today buys
        initial_today_qty = sum(
            (abs(r.quantity_delta) for r in day_rows if r.event_type == "INITIAL"),
            ZERO,
        )
        opening_qty = prior_state.quantity + initial_today_qty

        if opening_qty <= ZERO and end_state.quantity <= ZERO and not day_rows:
            continue

        asset = assets_map.get(aid)
        if asset is None:
            continue

        bars_map = bars_by_asset.get(aid, {})
        close_p, prev_p, _nav_d = resolve_settlement_bar_for_day(
            asset_class=asset.asset_class,
            bars_by_date=bars_map,
            target_date=target_date,
        )

        live_q = live_quotes_by_asset.get(aid) if live_quotes_by_asset else None
        mv_price: Decimal | None = close_p

        is_weekday = target_date.weekday() < 5
        if close_p is not None:
            any_settled_bar = True
        elif target_date == today_local and live_q is not None:
            same_day_quote = is_quote_from_current_day(live_q, today_local, user_tz)
            if asset.asset_class == "CN_QDII":
                if is_weekday:
                    if live_q.is_estimated and same_day_quote:
                        close_p = live_q.price
                        prev_p = live_q.prev_close
                        mv_price = live_q.price
                        used_live = True
                        has_estimated = True
                    else:
                        qdii_pending = True
            elif asset.asset_class == "CN_FUND":
                if is_weekday:
                    if live_q.nav_date == today_local or (live_q.is_estimated and same_day_quote):
                        close_p = live_q.price
                        prev_p = live_q.prev_close
                        mv_price = live_q.price
                        used_live = True
                        if live_q.is_estimated:
                            has_estimated = True
            else:
                now_utc = datetime.now(UTC)
                _st, _pd, has_today_pnl = resolve_equity_live_state(
                    asset_class=asset.asset_class,
                    quote=live_q,
                    latest_bar_date=max(bars_map.keys()) if bars_map else None,
                    now_utc=now_utc,
                    user_tz=user_tz,
                )
                mv_price = live_q.price
                if has_today_pnl:
                    close_p = live_q.price
                    prev_p = live_q.prev_close
                    used_live = True
        elif asset.asset_class == "CN_QDII" and is_weekday:
            if target_date >= today_local - timedelta(days=1):
                qdii_pending = True

        allow_live_mv_fallback = not (
            asset.asset_class in ("CN_QDII", "CN_FUND")
            and live_q is not None
            and live_q.is_estimated
        )
        if mv_price is None:
            if allow_live_mv_fallback and live_q is not None and live_q.price > ZERO:
                mv_price = live_q.price
            elif bars_map:
                latest_d = max(bars_map.keys())
                mv_price = bars_map[latest_d][0]
            else:
                mv_price = end_state.avg_cost

        fx = await rate_fn(asset.currency)
        mv_base = (end_state.quantity * mv_price * fx).quantize(MONEY_QUANT)
        invest_total += mv_base
        by_class[asset.asset_class] = by_class.get(asset.asset_class, ZERO) + mv_base

        # Calculate holding day P&L
        day_pnl_native = ZERO
        chg_pct: Decimal | None = None
        if close_p is not None and prev_p is not None and prev_p > ZERO:
            if opening_qty > ZERO:
                day_pnl_native += opening_qty * (close_p - prev_p)
            for dr in day_rows:
                if dr.event_type == "BUY":
                    day_pnl_native += abs(dr.quantity_delta) * (close_p - dr.unit_price) - dr.fee
                elif dr.event_type == "SELL":
                    day_pnl_native += abs(dr.quantity_delta) * (dr.unit_price - close_p) - dr.fee
            chg_pct = (((close_p - prev_p) / prev_p) * ONE_HUNDRED).quantize(PCT_QUANT)

        for dr in day_rows:
            if dr.event_type == "DIVIDEND_CASH":
                raw_div = (
                    dr.quantity_delta * dr.unit_price - dr.fee
                    if (dr.quantity_delta > ZERO and dr.unit_price > ZERO)
                    else dr.unit_price - dr.fee
                )
                day_pnl_native += raw_div

        day_pnl_base = (day_pnl_native * fx).quantize(MONEY_QUANT)
        cat = classify_holding_category(asset.asset_class)
        if cat == "stock":
            stock_pnl += day_pnl_base
        elif cat == "fund":
            fund_pnl += day_pnl_base
        else:
            crypto_spot_pnl += day_pnl_base

        if end_state.quantity > ZERO or day_pnl_base != ZERO:
            sym = asset.symbol.upper()
            existing_item = item_agg.get(sym)
            if existing_item is None:
                item_agg[sym] = {
                    "symbol": sym,
                    "name": asset.name,
                    "asset_class": asset.asset_class,
                    "category": cat,
                    "pnl_base": day_pnl_base,
                    "change_pct": chg_pct,
                    "market_value_base": mv_base,
                }
            else:
                existing_item["pnl_base"] = (existing_item["pnl_base"] + day_pnl_base).quantize(
                    MONEY_QUANT
                )
                existing_item["market_value_base"] = (
                    existing_item["market_value_base"] + mv_base
                ).quantize(MONEY_QUANT)

    invest_total = invest_total.quantize(MONEY_QUANT)
    stock_pnl = stock_pnl.quantize(MONEY_QUANT)
    fund_pnl = fund_pnl.quantize(MONEY_QUANT)
    crypto_spot_pnl = crypto_spot_pnl.quantize(MONEY_QUANT)
    total_pnl = (stock_pnl + fund_pnl + crypto_spot_pnl).quantize(MONEY_QUANT)

    prev_mv = invest_total - total_pnl
    daily_pnl_pct = (
        ((total_pnl / prev_mv) * ONE_HUNDRED).quantize(PCT_QUANT)
        if prev_mv > ZERO
        else None
    )

    if target_date.weekday() >= 5 and not any_settled_bar and total_pnl == ZERO:
        settlement_status = "non_trading"
    elif qdii_pending:
        settlement_status = "pending_qdii"
    elif used_live:
        settlement_status = "intraday"
    else:
        settlement_status = "settled"

    items_out = [
        {
            "symbol": it["symbol"],
            "name": it["name"],
            "asset_class": it["asset_class"],
            "category": it["category"],
            "pnl_base": str(it["pnl_base"]),
            "change_pct": str(it["change_pct"]) if it["change_pct"] is not None else None,
            "market_value_base": str(it["market_value_base"]),
        }
        for it in sorted(item_agg.values(), key=lambda x: abs(x["pnl_base"]), reverse=True)
    ]

    return (
        invest_total,
        stock_pnl,
        fund_pnl,
        daily_pnl_pct,
        settlement_status,
        has_estimated,
        by_class,
        items_out,
    )


async def _upsert_snapshot(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    granularity: str,
    snapshot_at: datetime,
    snapshot_date: date,
    base_currency: str,
    cash_total: Decimal,
    liability_total: Decimal,
    invest_total: Decimal,
    daily_pnl: Decimal,
    daily_expense: Decimal,
    has_estimated: bool,
    breakdown: dict[str, Any],
) -> NetWorthSnapshot:
    net_worth = (cash_total + invest_total - liability_total).quantize(MONEY_QUANT)
    now_dt = datetime.now(UTC)

    stmt = (
        pg_insert(NetWorthSnapshot)
        .values(
            user_id=user_id,
            granularity=granularity,
            snapshot_at=snapshot_at,
            snapshot_date=snapshot_date,
            base_currency=base_currency,
            cash_total=cash_total,
            liability_total=liability_total,
            invest_total=invest_total,
            net_worth=net_worth,
            daily_pnl=daily_pnl,
            daily_expense=daily_expense,
            has_estimated=has_estimated,
            breakdown=breakdown,
            updated_at=now_dt,
        )
        .on_conflict_do_update(
            constraint="uq_nw_user_gran_at",
            set_={
                "snapshot_date": snapshot_date,
                "base_currency": base_currency,
                "cash_total": cash_total,
                "liability_total": liability_total,
                "invest_total": invest_total,
                "net_worth": net_worth,
                "daily_pnl": daily_pnl,
                "daily_expense": daily_expense,
                "has_estimated": has_estimated,
                "breakdown": breakdown,
                "updated_at": now_dt,
            },
        )
        .returning(NetWorthSnapshot)
    )
    row = (await db.execute(stmt)).scalar_one()
    return row


async def capture_net_worth_snapshot(
    db: AsyncSession,
    user: User,
    *,
    granularity: str = "hourly",
    snapshot_at: datetime | None = None,
) -> NetWorthSnapshot:
    """Capture live hourly or daily net worth snapshot using per-holding attribution."""
    now_utc = (snapshot_at or datetime.now(UTC)).astimezone(UTC)
    tz = _safe_tz(user.timezone)
    local_dt = now_utc.astimezone(tz)
    snap_date = local_dt.date()
    today_local = datetime.now(UTC).astimezone(tz).date()

    if granularity == "daily":
        snap_at = datetime.combine(snap_date, time(0, 0, 0), tzinfo=tz).astimezone(UTC)
    else:
        snap_at = now_utc.replace(minute=0, second=0, microsecond=0)

    base_ccy = user.base_currency.upper()
    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, snap_date)
        return fx_cache[c]

    accounts = (
        await db.execute(
            select(Account).where(Account.user_id == user.id, Account.is_archived.is_(False))
        )
    ).scalars().all()
    acc_balances_base: list[tuple[str, Decimal]] = []
    for acc in accounts:
        fx = await _rate(acc.currency)
        acc_balances_base.append((acc.account_type, Decimal(acc.current_balance) * fx))
    cash_total, liability_total = split_cash_and_liability(acc_balances_base)

    pos_rows = (
        await db.execute(
            select(Position, Asset)
            .join(Asset, Asset.id == Position.asset_id)
            .where(Position.user_id == user.id, Position.quantity > ZERO)
        )
    ).all()

    seen_assets: dict[uuid.UUID, Asset] = {}
    for _pos, asset in pos_rows:
        if asset.id not in seen_assets:
            seen_assets[asset.id] = asset

    quote_bundle = await read_portfolio_quotes_swr(
        db,
        assets=list(seen_assets.values()),
        base_ccy=base_ccy,
        user_refresh_mode=get_user_refresh_mode(user),
        now_utc=now_utc,
        trigger_background=False,
        aggregator=get_quote_aggregator(),
        fx_service=get_fx_service(),
        qdii_service=get_qdii_valuation_service(),
    )
    quotes_by_asset = quote_bundle.quotes_by_asset_id

    start_utc, end_utc = user_day_bounds_utc(snap_date, user.timezone)
    inv_rows = (
        await db.execute(
            select(InvestmentTransaction)
            .where(
                InvestmentTransaction.user_id == user.id,
                InvestmentTransaction.occurred_at < end_utc,
            )
            .order_by(
                InvestmentTransaction.occurred_at.asc(),
                InvestmentTransaction.created_at.asc(),
                InvestmentTransaction.id.asc(),
            )
        )
    ).scalars().all()
    asset_ids = list({r.asset_id for r in inv_rows} | set(seen_assets.keys()))
    if asset_ids:
        all_assets = (
            await db.execute(select(Asset).where(Asset.id.in_(asset_ids)))
        ).scalars().all()
        assets_map = {a.id: a for a in all_assets}
    else:
        assets_map = {}

    bars_by_asset = await _load_bars_by_asset(db, asset_ids, snap_date)
    (
        invest_total,
        stock_pnl,
        fund_pnl,
        daily_pnl_pct,
        settlement_status,
        has_estimated,
        by_class,
        items_out,
    ) = await _compute_day_attribution_from_events(
        target_date=snap_date,
        today_local=today_local,
        start_utc=start_utc,
        end_utc=end_utc,
        inv_rows=list(inv_rows),
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset=quotes_by_asset,
        rate_fn=_rate,
        user_tz=tz,
    )
    fut_eq, fut_pnl, fut_items = await get_user_futures_daily_for_date(
        db, user.id, snap_date, _rate
    )
    if fut_eq > ZERO:
        invest_total = (invest_total + fut_eq).quantize(MONEY_QUANT)
        by_class["CRYPTO_FUTURES"] = by_class.get("CRYPTO_FUTURES", ZERO) + fut_eq
    if fut_items:
        items_out.extend(fut_items)
    crypto_spot_pnl = sum(
        (
            Decimal(str(it["pnl_base"]))
            for it in items_out
            if it.get("category") == "crypto" and it.get("asset_class") != "CRYPTO_FUTURES"
        ),
        ZERO,
    ).quantize(MONEY_QUANT)
    crypto_pnl = (crypto_spot_pnl + fut_pnl).quantize(MONEY_QUANT)
    daily_pnl = (stock_pnl + fund_pnl + crypto_pnl).quantize(MONEY_QUANT)
    settlement_status = resolve_weekend_crypto_settlement_status(
        settlement_status=settlement_status,
        target_date=snap_date,
        today_local=today_local,
        fut_eq=fut_eq,
        fut_pnl=fut_pnl,
        crypto_pnl=crypto_pnl,
    )
    if fut_eq > ZERO or fut_pnl != ZERO:
        prev_mv_total = invest_total - daily_pnl
        daily_pnl_pct = (
            ((daily_pnl / prev_mv_total) * ONE_HUNDRED).quantize(PCT_QUANT)
            if prev_mv_total > ZERO
            else None
        )

    _, _, _, daily_exp = await _compute_day_flows_and_expense(
        db, user=user, target_date=snap_date, fx_cache=fx_cache
    )

    breakdown: dict[str, Any] = {
        "source": "oneledger",
        "settlement_status": settlement_status,
        "stock_pnl": str(stock_pnl),
        "fund_pnl": str(fund_pnl),
        "crypto_pnl": str(crypto_pnl),
        "futures_pnl": str(fut_pnl),
        "daily_pnl_pct": str(daily_pnl_pct) if daily_pnl_pct is not None else None,
        "has_full_net_worth": True,
        "cash": str(cash_total),
        "liability": str(liability_total),
        "by_asset_class": {k: str(v.quantize(MONEY_QUANT)) for k, v in by_class.items()},
        "fx_rates": {k: str(v) for k, v in fx_cache.items()},
        "items": items_out,
    }
    snap = await _upsert_snapshot(
        db,
        user_id=user.id,
        granularity=granularity,
        snapshot_at=snap_at,
        snapshot_date=snap_date,
        base_currency=base_ccy,
        cash_total=cash_total,
        liability_total=liability_total,
        invest_total=invest_total,
        daily_pnl=daily_pnl,
        daily_expense=daily_exp,
        has_estimated=has_estimated,
        breakdown=breakdown,
    )
    await db.commit()
    return snap


async def recalculate_daily_snapshot(
    db: AsyncSession,
    user_id: uuid.UUID,
    target_date: date,
    *,
    cascade_next_day: bool = True,
) -> bool:
    """Recompute historical daily snapshot by replaying transactions & per-holding attribution."""
    user = await db.scalar(select(User).where(User.id == user_id))
    if user is None:
        return False

    tz = _safe_tz(user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()
    if target_date > today_local:
        return False
    snap_at = datetime.combine(target_date, time(0, 0, 0), tzinfo=tz).astimezone(UTC)

    # Preserve imported pre-onboarding history (e.g., tzzb_import 11-19 ~ 12-15)
    existing_snap = await db.scalar(
        select(NetWorthSnapshot).where(
            NetWorthSnapshot.user_id == user.id,
            NetWorthSnapshot.granularity == "daily",
            NetWorthSnapshot.snapshot_date == target_date,
        )
    )
    if (
        existing_snap is not None
        and isinstance(existing_snap.breakdown, dict)
        and existing_snap.breakdown.get("source") == "tzzb_import"
        and not existing_snap.breakdown.get("has_full_net_worth", False)
    ):
        return False

    start_utc, end_utc = user_day_bounds_utc(target_date, user.timezone)
    base_ccy = user.base_currency.upper()
    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, target_date)
        return fx_cache[c]

    # 1. Reconstruct account balances at end_utc by rolling back transactions after end_utc
    # Include archived accounts for dates strictly before their archive date to avoid cliffs.
    all_accounts = (
        await db.execute(select(Account).where(Account.user_id == user.id))
    ).scalars().all()
    accounts = [a for a in all_accounts if _account_active_on_date(a, target_date, tz)]
    bal_by_acc: dict[uuid.UUID, Decimal] = {a.id: Decimal(a.current_balance) for a in accounts}

    later_txs = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user.id,
                Transaction.occurred_at >= end_utc,
            )
        )
    ).scalars().all()
    for tx in later_txs:
        src_delta, dst_delta = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
        if tx.account_id in bal_by_acc:
            bal_by_acc[tx.account_id] -= src_delta
        if tx.to_account_id and tx.to_account_id in bal_by_acc:
            bal_by_acc[tx.to_account_id] -= dst_delta

    acc_balances_base: list[tuple[str, Decimal]] = []
    for acc in accounts:
        fx = await _rate(acc.currency)
        acc_balances_base.append((acc.account_type, bal_by_acc[acc.id] * fx))
    cash_total, liability_total = split_cash_and_liability(acc_balances_base)

    # 2. Replay investment_transactions <= end_utc and attribute P&L per holding
    inv_rows = (
        await db.execute(
            select(InvestmentTransaction)
            .where(
                InvestmentTransaction.user_id == user.id,
                InvestmentTransaction.occurred_at < end_utc,
            )
            .order_by(
                InvestmentTransaction.occurred_at.asc(),
                InvestmentTransaction.created_at.asc(),
                InvestmentTransaction.id.asc(),
            )
        )
    ).scalars().all()

    fut_eq, fut_pnl, fut_items = await get_user_futures_daily_for_date(
        db, user.id, target_date, _rate
    )
    asset_ids = list({r.asset_id for r in inv_rows})
    if not asset_ids and fut_eq <= ZERO and fut_pnl == ZERO:
        return False

    if asset_ids:
        assets = (await db.execute(select(Asset).where(Asset.id.in_(asset_ids)))).scalars().all()
        assets_map = {a.id: a for a in assets}
        bars_by_asset = await _load_bars_by_asset(db, asset_ids, target_date)
    else:
        assets_map = {}
        bars_by_asset = {}

    (
        invest_total,
        stock_pnl,
        fund_pnl,
        daily_pnl_pct,
        settlement_status,
        has_estimated,
        by_class,
        items_out,
    ) = await _compute_day_attribution_from_events(
        target_date=target_date,
        today_local=today_local,
        start_utc=start_utc,
        end_utc=end_utc,
        inv_rows=list(inv_rows),
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset=None,
        rate_fn=_rate,
        user_tz=tz,
    )
    if fut_eq > ZERO:
        invest_total = (invest_total + fut_eq).quantize(MONEY_QUANT)
        by_class["CRYPTO_FUTURES"] = by_class.get("CRYPTO_FUTURES", ZERO) + fut_eq
    if fut_items:
        items_out.extend(fut_items)
    crypto_spot_pnl = sum(
        (
            Decimal(str(it["pnl_base"]))
            for it in items_out
            if it.get("category") == "crypto" and it.get("asset_class") != "CRYPTO_FUTURES"
        ),
        ZERO,
    ).quantize(MONEY_QUANT)
    crypto_pnl = (crypto_spot_pnl + fut_pnl).quantize(MONEY_QUANT)
    daily_pnl = (stock_pnl + fund_pnl + crypto_pnl).quantize(MONEY_QUANT)
    settlement_status = resolve_weekend_crypto_settlement_status(
        settlement_status=settlement_status,
        target_date=target_date,
        today_local=today_local,
        fut_eq=fut_eq,
        fut_pnl=fut_pnl,
        crypto_pnl=crypto_pnl,
    )
    if fut_eq > ZERO or fut_pnl != ZERO:
        prev_mv_total = invest_total - daily_pnl
        daily_pnl_pct = (
            ((daily_pnl / prev_mv_total) * ONE_HUNDRED).quantize(PCT_QUANT)
            if prev_mv_total > ZERO
            else None
        )

    _, _, _, daily_exp = await _compute_day_flows_and_expense(
        db, user=user, target_date=target_date, fx_cache=fx_cache
    )

    breakdown: dict[str, Any] = {
        "source": "oneledger",
        "settlement_status": settlement_status,
        "stock_pnl": str(stock_pnl),
        "fund_pnl": str(fund_pnl),
        "crypto_pnl": str(crypto_pnl),
        "futures_pnl": str(fut_pnl),
        "daily_pnl_pct": str(daily_pnl_pct) if daily_pnl_pct is not None else None,
        "has_full_net_worth": True,
        "cash": str(cash_total),
        "liability": str(liability_total),
        "by_asset_class": {k: str(v.quantize(MONEY_QUANT)) for k, v in by_class.items()},
        "fx_rates": {k: str(v) for k, v in fx_cache.items()},
        "items": items_out,
    }
    await _upsert_snapshot(
        db,
        user_id=user.id,
        granularity="daily",
        snapshot_at=snap_at,
        snapshot_date=target_date,
        base_currency=base_ccy,
        cash_total=cash_total,
        liability_total=liability_total,
        invest_total=invest_total,
        daily_pnl=daily_pnl,
        daily_expense=daily_exp,
        has_estimated=has_estimated,
        breakdown=breakdown,
    )

    if cascade_next_day:
        next_date = target_date + timedelta(days=1)
        if next_date <= today_local:
            next_exists = await db.scalar(
                select(NetWorthSnapshot.id).where(
                    NetWorthSnapshot.user_id == user.id,
                    NetWorthSnapshot.granularity == "daily",
                    NetWorthSnapshot.snapshot_date == next_date,
                )
            )
            if next_exists is not None:
                await recalculate_daily_snapshot(
                    db, user.id, next_date, cascade_next_day=False
                )

    await db.flush()
    return True


async def sync_daily_snapshots_cash_from_date(
    db: AsyncSession,
    user_id: uuid.UUID,
    affected_start_at: datetime,
) -> int:
    """Recompute cash_total, liability_total, net_worth, and daily_expense on existing daily
    snapshots from affected_start_at through today without altering investment P&L or items.
    """
    user = await db.scalar(select(User).where(User.id == user_id))
    if user is None:
        return 0

    tz = _safe_tz(user.timezone)
    today_local = datetime.now(UTC).astimezone(tz).date()
    start_date = affected_start_at.astimezone(tz).date()
    if start_date > today_local:
        return 0

    snaps = (
        await db.execute(
            select(NetWorthSnapshot)
            .where(
                NetWorthSnapshot.user_id == user.id,
                NetWorthSnapshot.granularity == "daily",
                NetWorthSnapshot.snapshot_date >= start_date,
                NetWorthSnapshot.snapshot_date <= today_local,
            )
            .order_by(NetWorthSnapshot.snapshot_date.asc())
        )
    ).scalars().all()

    editable_snaps = [
        s
        for s in snaps
        if not (
            isinstance(s.breakdown, dict)
            and s.breakdown.get("source") == "tzzb_import"
            and not s.breakdown.get("has_full_net_worth", False)
        )
    ]
    if not editable_snaps:
        return 0

    all_accounts = (
        await db.execute(select(Account).where(Account.user_id == user.id))
    ).scalars().all()

    earliest_start_utc, _ = user_day_bounds_utc(editable_snaps[0].snapshot_date, user.timezone)
    txs_since_earliest = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user.id,
                Transaction.occurred_at >= earliest_start_utc,
            )
        )
    ).scalars().all()

    base_ccy = user.base_currency.upper()
    fx_by_ccy_date: dict[tuple[str, date], Decimal] = {}

    async def _rate(ccy: str, as_of: date) -> Decimal:
        c = ccy.upper()
        if c == base_ccy:
            return FX_ONE
        key = (c, as_of)
        if key not in fx_by_ccy_date:
            fx_by_ccy_date[key] = await get_fx_rate_as_of(db, c, base_ccy, as_of)
        return fx_by_ccy_date[key]

    now_dt = datetime.now(UTC)
    for snap in editable_snaps:
        d = snap.snapshot_date
        accounts = [a for a in all_accounts if _account_active_on_date(a, d, tz)]
        day_start_utc, day_end_utc = user_day_bounds_utc(d, user.timezone)

        bal_by_acc: dict[uuid.UUID, Decimal] = {a.id: Decimal(a.current_balance) for a in accounts}
        daily_expense = ZERO
        for tx in txs_since_earliest:
            if tx.occurred_at >= day_end_utc:
                src_delta, dst_delta = compute_balance_deltas(
                    tx.tx_type, tx.amount, tx.to_amount
                )
                if tx.account_id in bal_by_acc:
                    bal_by_acc[tx.account_id] -= src_delta
                if tx.to_account_id and tx.to_account_id in bal_by_acc:
                    bal_by_acc[tx.to_account_id] -= dst_delta
            elif tx.occurred_at >= day_start_utc:
                if tx.tx_type == "expense" and tx.source != "investment_link":
                    fx = await _rate(tx.currency, d)
                    daily_expense += Decimal(tx.amount) * fx

        acc_balances_base: list[tuple[str, Decimal]] = []
        for acc in accounts:
            fx = await _rate(acc.currency, d)
            acc_balances_base.append((acc.account_type, bal_by_acc[acc.id] * fx))
        cash_total, liability_total = split_cash_and_liability(acc_balances_base)
        daily_expense_q = daily_expense.quantize(MONEY_QUANT)

        snap.cash_total = cash_total
        snap.liability_total = liability_total
        snap.daily_expense = daily_expense_q
        snap.net_worth = (cash_total + Decimal(snap.invest_total) - liability_total).quantize(
            MONEY_QUANT
        )
        snap.updated_at = now_dt

        bd = dict(snap.breakdown) if isinstance(snap.breakdown, dict) else {}
        bd["cash"] = str(cash_total)
        bd["liability"] = str(liability_total)
        snap.breakdown = bd

    await db.flush()
    return len(editable_snaps)


async def run_hourly_snapshots_for_all_users(db: AsyncSession) -> int:
    users = (await db.execute(select(User))).scalars().all()
    count = 0
    for user in users:
        try:
            await capture_net_worth_snapshot(db, user, granularity="hourly")
            count += 1
        except Exception as exc:
            logger.warning("Hourly snapshot failed for user %s: %s", user.id, exc)
    return count


async def run_daily_snapshots_for_due_users(
    db: AsyncSession, *, force_all: bool = False
) -> int:
    """Run daily 00:00 (user primary timezone) snapshot for users whose local hour is 0."""
    now_utc = datetime.now(UTC)
    users = (await db.execute(select(User))).scalars().all()
    count = 0
    for user in users:
        local_now = now_utc.astimezone(_safe_tz(user.timezone))
        if not force_all and local_now.hour != 0:
            continue
        try:
            yesterday = local_now.date() - timedelta(days=1)
            await recalculate_daily_snapshot(db, user.id, yesterday, cascade_next_day=False)
            await capture_net_worth_snapshot(db, user, granularity="daily", snapshot_at=now_utc)
            count += 1
        except Exception as exc:
            logger.warning("Daily snapshot failed for user %s: %s", user.id, exc)
    return count
