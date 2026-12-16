import logging
import uuid
from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, InvestmentTransaction, Position, QdiiValuationConfig
from app.db.models.ledger import Account, Transaction
from app.db.models.market import AssetPriceDaily, FxRateDaily, NetWorthSnapshot
from app.db.models.user import User
from app.services.ledger import compute_balance_deltas
from app.services.market.base import QuoteData
from app.services.market.fx import FxService
from app.services.market.registry import (
    get_fx_service,
    get_qdii_valuation_service,
    get_quote_aggregator,
)
from app.services.portfolio import ReplayEvent, replay_position_events

logger = logging.getLogger(__name__)

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")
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
    """Compute daily investment PnL stripped of buy/sell capital flow distortion.

    daily_pnl = (V_today - V_prev) - (buy_inflow - sell_outflow) + cash_dividend
    """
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
    for acc_type, amt_base in balances_in_base:
        if acc_type == "credit_card":
            if amt_base < ZERO:
                liability_total += abs(amt_base)
            else:
                cash_total += amt_base
        else:
            if amt_base < ZERO:
                liability_total += abs(amt_base)
            else:
                cash_total += amt_base
    return cash_total.quantize(MONEY_QUANT), liability_total.quantize(MONEY_QUANT)


async def get_fx_rate_as_of(
    db: AsyncSession,
    base_currency: str,
    quote_currency: str,
    as_of_date: date,
    fx_service: FxService | None = None,
) -> Decimal:
    base = base_currency.strip().upper()
    quote = quote_currency.strip().upper()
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

    # Fallback: try live FX service
    svc = fx_service or get_fx_service()
    live = await svc.get_rate(base, quote)
    if live is not None and live.rate > ZERO:
        return live.rate
    return FX_ONE


async def _compute_day_flows_and_expense(
    db: AsyncSession,
    *,
    user: User,
    target_date: date,
    fx_cache: dict[str, Decimal],
) -> tuple[Decimal, Decimal, Decimal, Decimal]:
    """Return (buy_inflow_base, sell_outflow_base, cash_dividend_base, daily_expense_base)."""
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
        if row.event_type in ("INITIAL", "BUY"):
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
        # Exclude linked investment buy expense from daily consumption expense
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
    """Capture live hourly or daily net worth snapshot and freeze FX rates in breakdown."""
    now_utc = (snapshot_at or datetime.now(UTC)).astimezone(UTC)
    tz = _safe_tz(user.timezone)
    local_dt = now_utc.astimezone(tz)
    snap_date = local_dt.date()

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

    # 1. Accounts -> cash_total & liability_total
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

    # 2. Active positions -> live quotes / QDII valuation -> invest_total
    pos_rows = (
        await db.execute(
            select(Position, Asset)
            .join(Asset, Asset.id == Position.asset_id)
            .where(Position.user_id == user.id, Position.quantity > ZERO)
        )
    ).all()

    aggregator = get_quote_aggregator()
    qdii_service = get_qdii_valuation_service()
    grouped: dict[str, list[Asset]] = {}
    seen_assets: dict[uuid.UUID, Asset] = {}
    for _pos, asset in pos_rows:
        if asset.id not in seen_assets:
            seen_assets[asset.id] = asset
            grouped.setdefault(asset.asset_class, []).append(asset)

    quotes_by_asset: dict[uuid.UUID, QuoteData] = {}
    qdii_assets = grouped.pop("CN_QDII", [])
    if qdii_assets:
        cfg_rows = (
            await db.execute(
                select(QdiiValuationConfig).where(
                    QdiiValuationConfig.asset_id.in_([a.id for a in qdii_assets])
                )
            )
        ).scalars().all()
        cfg_map = {c.asset_id: c for c in cfg_rows}
        for asset in qdii_assets:
            q = await qdii_service.estimate_qdii_quote(
                symbol=asset.symbol,
                name=asset.name,
                asset_id=asset.id,
                config=cfg_map.get(asset.id),
                db=db,
            )
            if q is not None:
                quotes_by_asset[asset.id] = q

    for cls, assets in grouped.items():
        fetched = await aggregator.get_live_quotes(cls, [a.symbol for a in assets])
        for asset in assets:
            q = fetched.get(asset.symbol.upper())
            if q is not None:
                quotes_by_asset[asset.id] = q

    invest_total = ZERO
    has_estimated = False
    by_class: dict[str, Decimal] = {}
    for pos, asset in pos_rows:
        q = quotes_by_asset.get(asset.id)
        price = q.price if q is not None else pos.avg_cost
        fx = await _rate(asset.currency)
        mv_base = (pos.quantity * price * fx).quantize(MONEY_QUANT)
        invest_total += mv_base
        by_class[asset.asset_class] = by_class.get(asset.asset_class, ZERO) + mv_base
        if q is not None and q.is_estimated:
            has_estimated = True

    invest_total = invest_total.quantize(MONEY_QUANT)

    # 3. Previous daily snapshot & today's flows for daily_pnl
    prev_invest = await db.scalar(
        select(NetWorthSnapshot.invest_total)
        .where(
            NetWorthSnapshot.user_id == user.id,
            NetWorthSnapshot.granularity == "daily",
            NetWorthSnapshot.snapshot_date < snap_date,
        )
        .order_by(NetWorthSnapshot.snapshot_date.desc())
        .limit(1)
    )
    buy_in, sell_out, cash_div, daily_exp = await _compute_day_flows_and_expense(
        db, user=user, target_date=snap_date, fx_cache=fx_cache
    )
    daily_pnl = compute_daily_pnl_net_of_flows(
        invest_total_today=invest_total,
        invest_total_prev=Decimal(prev_invest) if prev_invest is not None else None,
        buy_inflow_base=buy_in,
        sell_outflow_base=sell_out,
        cash_dividend_base=cash_div,
    )

    breakdown: dict[str, Any] = {
        "cash": str(cash_total),
        "liability": str(liability_total),
        "by_asset_class": {k: str(v.quantize(MONEY_QUANT)) for k, v in by_class.items()},
        "fx_rates": {k: str(v) for k, v in fx_cache.items()},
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
    """Recompute historical daily snapshot by replaying transactions & using daily prices/FX."""
    user = await db.scalar(select(User).where(User.id == user_id))
    if user is None:
        return False

    tz = _safe_tz(user.timezone)
    snap_at = datetime.combine(target_date, time(0, 0, 0), tzinfo=tz).astimezone(UTC)
    _start_utc, end_utc = user_day_bounds_utc(target_date, user.timezone)
    base_ccy = user.base_currency.upper()
    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, target_date)
        return fx_cache[c]

    # 1. Reconstruct account balances at end_utc by rolling back transactions after end_utc
    accounts = (
        await db.execute(
            select(Account).where(Account.user_id == user.id, Account.is_archived.is_(False))
        )
    ).scalars().all()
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

    # 2. Replay investment_transactions <= end_utc to get exact historical positions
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

    events_by_key: dict[tuple[uuid.UUID, uuid.UUID], list[ReplayEvent]] = {}
    asset_ids: set[uuid.UUID] = set()
    for row in inv_rows:
        asset_ids.add(row.asset_id)
        events_by_key.setdefault((row.account_id, row.asset_id), []).append(
            ReplayEvent(
                event_type=row.event_type,
                quantity_delta=row.quantity_delta,
                unit_price=row.unit_price,
                fee=row.fee,
                fx_rate_used=row.fx_rate_used,
                occurred_at=row.occurred_at,
            )
        )

    assets_map: dict[uuid.UUID, Asset] = {}
    if asset_ids:
        assets = (
            await db.execute(select(Asset).where(Asset.id.in_(list(asset_ids))))
        ).scalars().all()
        assets_map = {a.id: a for a in assets}

    invest_total = ZERO
    has_estimated = False
    by_class: dict[str, Decimal] = {}
    for (_acc_id, aid), evs in events_by_key.items():
        state = replay_position_events(evs)
        if state.quantity <= ZERO:
            continue
        asset = assets_map.get(aid)
        if asset is None:
            continue

        price_row = (
            await db.execute(
                select(AssetPriceDaily)
                .where(
                    AssetPriceDaily.asset_id == aid,
                    AssetPriceDaily.trade_date <= target_date,
                )
                .order_by(AssetPriceDaily.trade_date.desc())
                .limit(1)
            )
        ).scalar_one_or_none()

        if price_row is not None and price_row.close_price > ZERO:
            price = Decimal(price_row.close_price)
            if price_row.trade_date == target_date and price_row.is_estimated:
                has_estimated = True
        else:
            price = state.avg_cost

        fx = await _rate(asset.currency)
        mv_base = (state.quantity * price * fx).quantize(MONEY_QUANT)
        invest_total += mv_base
        by_class[asset.asset_class] = by_class.get(asset.asset_class, ZERO) + mv_base

    invest_total = invest_total.quantize(MONEY_QUANT)

    prev_invest = await db.scalar(
        select(NetWorthSnapshot.invest_total)
        .where(
            NetWorthSnapshot.user_id == user.id,
            NetWorthSnapshot.granularity == "daily",
            NetWorthSnapshot.snapshot_date < target_date,
        )
        .order_by(NetWorthSnapshot.snapshot_date.desc())
        .limit(1)
    )
    buy_in, sell_out, cash_div, daily_exp = await _compute_day_flows_and_expense(
        db, user=user, target_date=target_date, fx_cache=fx_cache
    )
    daily_pnl = compute_daily_pnl_net_of_flows(
        invest_total_today=invest_total,
        invest_total_prev=Decimal(prev_invest) if prev_invest is not None else None,
        buy_inflow_base=buy_in,
        sell_outflow_base=sell_out,
        cash_dividend_base=cash_div,
    )

    breakdown: dict[str, Any] = {
        "cash": str(cash_total),
        "liability": str(liability_total),
        "by_asset_class": {k: str(v.quantize(MONEY_QUANT)) for k, v in by_class.items()},
        "fx_rates": {k: str(v) for k, v in fx_cache.items()},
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

    # Cascade next day's daily_pnl if a snapshot already exists for target_date + 1
    if cascade_next_day:
        next_date = target_date + timedelta(days=1)
        next_snap = (
            await db.execute(
                select(NetWorthSnapshot).where(
                    NetWorthSnapshot.user_id == user.id,
                    NetWorthSnapshot.granularity == "daily",
                    NetWorthSnapshot.snapshot_date == next_date,
                )
            )
        ).scalar_one_or_none()
        if next_snap is not None:
            next_buy, next_sell, next_div, _ = await _compute_day_flows_and_expense(
                db, user=user, target_date=next_date, fx_cache={}
            )
            next_snap.daily_pnl = compute_daily_pnl_net_of_flows(
                invest_total_today=Decimal(next_snap.invest_total),
                invest_total_prev=invest_total,
                buy_inflow_base=next_buy,
                sell_outflow_base=next_sell,
                cash_dividend_base=next_div,
            )

    await db.flush()
    return True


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
            await capture_net_worth_snapshot(db, user, granularity="daily", snapshot_at=now_utc)
            count += 1
        except Exception as exc:
            logger.warning("Daily snapshot failed for user %s: %s", user.id, exc)
    return count
