"""Shared read-only aggregation helpers for futures / Portfolio Margin equity & daily PnL."""

import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import (
    ExchangeConnection,
    ExchangeDailyPnl,
    ExchangeFuturesPosition,
)
from app.db.models.ledger import Account
from app.db.models.user import User
from app.schemas.exchange import (
    ExchangeFuturesConnectionSummary,
    ExchangeFuturesOverviewResponse,
    FuturesPositionOut,
    PmCollateralBalanceOut,
)

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")


@dataclass(slots=True)
class AccountFuturesBucket:
    equity_base: Decimal = ZERO
    unrealized_pnl_base: Decimal = ZERO
    today_pnl_base: Decimal = ZERO
    position_count: int = 0


@dataclass(slots=True)
class FuturesAggregate:
    total_equity_base: Decimal = ZERO
    total_unrealized_base: Decimal = ZERO
    today_pnl_base: Decimal = ZERO
    open_position_count: int = 0
    connections_count: int = 0
    by_account_id: dict[uuid.UUID, AccountFuturesBucket] = field(default_factory=dict)


async def get_user_futures_aggregate(
    db: AsyncSession,
    user_id: uuid.UUID,
    today_local: date,
    rate_fn: Callable[[str], Awaitable[Decimal]],
) -> FuturesAggregate:
    """Aggregate live cached PM/Classic futures equity, unrealized PnL, and today's PnL."""
    conns = (
        await db.execute(
            select(ExchangeConnection).where(ExchangeConnection.user_id == user_id)
        )
    ).scalars().all()
    if not conns:
        return FuturesAggregate()

    pos_rows = (
        await db.execute(
            select(ExchangeFuturesPosition.connection_id).where(
                ExchangeFuturesPosition.user_id == user_id
            )
        )
    ).all()
    pos_counts: dict[uuid.UUID, int] = {}
    for (cid,) in pos_rows:
        pos_counts[cid] = pos_counts.get(cid, 0) + 1

    today_pnl_rows = (
        await db.execute(
            select(ExchangeDailyPnl.connection_id, ExchangeDailyPnl.daily_pnl_usd).where(
                ExchangeDailyPnl.user_id == user_id,
                ExchangeDailyPnl.trade_date == today_local,
            )
        )
    ).all()
    today_pnl_usd_map = {cid: Decimal(val) for cid, val in today_pnl_rows}

    usd_fx = await rate_fn("USD")
    agg = FuturesAggregate(connections_count=len(conns))
    for conn in conns:
        eq_b = (Decimal(conn.actual_equity_usd) * usd_fx).quantize(MONEY_QUANT)
        unr_b = (Decimal(conn.futures_unrealized_usd) * usd_fx).quantize(MONEY_QUANT)
        td_b = (today_pnl_usd_map.get(conn.id, ZERO) * usd_fx).quantize(MONEY_QUANT)
        pcnt = pos_counts.get(conn.id, 0)

        agg.total_equity_base += eq_b
        agg.total_unrealized_base += unr_b
        agg.today_pnl_base += td_b
        agg.open_position_count += pcnt

        bucket = agg.by_account_id.setdefault(conn.spot_account_id, AccountFuturesBucket())
        bucket.equity_base += eq_b
        bucket.unrealized_pnl_base += unr_b
        bucket.today_pnl_base += td_b
        bucket.position_count += pcnt

    agg.total_equity_base = agg.total_equity_base.quantize(MONEY_QUANT)
    agg.total_unrealized_base = agg.total_unrealized_base.quantize(MONEY_QUANT)
    agg.today_pnl_base = agg.today_pnl_base.quantize(MONEY_QUANT)
    return agg


async def get_user_futures_daily_for_date(
    db: AsyncSession,
    user_id: uuid.UUID,
    target_date: date,
    rate_fn: Callable[[str], Awaitable[Decimal]],
) -> tuple[Decimal, Decimal, list[dict[str, Any]]]:
    """Return (equity_base, daily_pnl_base, attribution_items) for target_date."""
    conns = (
        await db.execute(
            select(ExchangeConnection).where(ExchangeConnection.user_id == user_id)
        )
    ).scalars().all()
    if not conns:
        return ZERO, ZERO, []

    pnl_rows = (
        await db.execute(
            select(ExchangeDailyPnl)
            .where(
                ExchangeDailyPnl.user_id == user_id,
                ExchangeDailyPnl.trade_date <= target_date,
            )
            .order_by(ExchangeDailyPnl.trade_date.desc())
        )
    ).scalars().all()

    latest_by_conn: dict[uuid.UUID, ExchangeDailyPnl] = {}
    for row in pnl_rows:
        if row.connection_id not in latest_by_conn:
            latest_by_conn[row.connection_id] = row

    usd_fx = await rate_fn("USD")
    total_eq = ZERO
    total_pnl = ZERO
    items: list[dict[str, Any]] = []
    for conn in conns:
        row = latest_by_conn.get(conn.id)
        if row is not None:
            eq_usd = Decimal(row.actual_equity_usd)
            pnl_usd = Decimal(row.daily_pnl_usd) if row.trade_date == target_date else ZERO
        elif target_date >= conn.created_at.date():
            eq_usd = Decimal(conn.actual_equity_usd)
            pnl_usd = ZERO
        else:
            continue

        eq_b = (eq_usd * usd_fx).quantize(MONEY_QUANT)
        pnl_b = (pnl_usd * usd_fx).quantize(MONEY_QUANT)
        total_eq += eq_b
        total_pnl += pnl_b
        if eq_b > ZERO or pnl_b != ZERO:
            items.append(
                {
                    "symbol": f"BINANCE_{conn.account_mode.upper()}",
                    "name": f"{conn.label}（统一账户/合约）"
                    if conn.account_mode == "portfolio_margin"
                    else f"{conn.label}（合约）",
                    "asset_class": "CRYPTO_FUTURES",
                    "category": "crypto",
                    "pnl_base": str(pnl_b),
                    "change_pct": None,
                    "market_value_base": str(eq_b),
                    "settled": True,
                }
            )

    return total_eq.quantize(MONEY_QUANT), total_pnl.quantize(MONEY_QUANT), items


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


async def build_futures_overview(
    db: AsyncSession, current_user: User, usd_fx: Decimal
) -> ExchangeFuturesOverviewResponse:
    """Build complete Portfolio Margin / Classic futures overview for the API endpoint."""
    base_ccy = current_user.base_currency.upper()
    today_local = datetime.now(UTC).astimezone(_safe_tz(current_user.timezone)).date()

    conn_rows = (
        await db.execute(
            select(ExchangeConnection, Account.name)
            .join(Account, Account.id == ExchangeConnection.spot_account_id)
            .where(ExchangeConnection.user_id == current_user.id)
            .order_by(ExchangeConnection.created_at.asc())
        )
    ).all()
    conn_label_map = {c.id: c.label for c, _ in conn_rows}

    pos_rows = (
        await db.execute(
            select(ExchangeFuturesPosition)
            .where(ExchangeFuturesPosition.user_id == current_user.id)
            .order_by(ExchangeFuturesPosition.notional_usd.desc())
        )
    ).scalars().all()
    pos_counts: dict[uuid.UUID, int] = {}
    positions_out: list[FuturesPositionOut] = []
    for p in pos_rows:
        pos_counts[p.connection_id] = pos_counts.get(p.connection_id, 0) + 1
        unr_usd = Decimal(p.unrealized_pnl_usd).quantize(MONEY_QUANT)
        init_m = Decimal(p.initial_margin_usd).quantize(MONEY_QUANT)
        maint_m = Decimal(p.maint_margin_usd).quantize(MONEY_QUANT)
        roe_pct = (
            ((unr_usd / init_m) * Decimal("100")).quantize(Decimal("0.01"))
            if init_m > ZERO
            else None
        )
        positions_out.append(
            FuturesPositionOut(
                id=p.id,
                connection_id=p.connection_id,
                connection_label=conn_label_map.get(p.connection_id, "币安"),
                market_type=p.market_type,  # type: ignore[arg-type]
                symbol=p.symbol,
                position_side=p.position_side,  # type: ignore[arg-type]
                position_amt=Decimal(p.position_amt),
                entry_price=Decimal(p.entry_price),
                mark_price=Decimal(p.mark_price),
                liquidation_price=(
                    Decimal(p.liquidation_price) if p.liquidation_price is not None else None
                ),
                leverage=p.leverage,
                margin_type=p.margin_type,
                notional_usd=Decimal(p.notional_usd).quantize(MONEY_QUANT),
                unrealized_pnl_usd=unr_usd,
                unrealized_pnl_base=(unr_usd * usd_fx).quantize(MONEY_QUANT),
                initial_margin_usd=init_m,
                maint_margin_usd=maint_m,
                roe_pct=roe_pct,
                break_even_price=(
                    Decimal(p.break_even_price) if p.break_even_price is not None else None
                ),
                open_order_initial_margin_usd=Decimal(p.open_order_initial_margin_usd).quantize(
                    MONEY_QUANT
                ),
                bid_notional_usd=Decimal(p.bid_notional_usd).quantize(MONEY_QUANT),
                ask_notional_usd=Decimal(p.ask_notional_usd).quantize(MONEY_QUANT),
                position_updated_at=p.position_updated_at,
                margin_asset=p.margin_asset,
                updated_at=p.updated_at,
            )
        )

    today_rows = (
        await db.execute(
            select(ExchangeDailyPnl.connection_id, ExchangeDailyPnl.daily_pnl_usd).where(
                ExchangeDailyPnl.user_id == current_user.id,
                ExchangeDailyPnl.trade_date == today_local,
            )
        )
    ).all()
    today_map = {cid: Decimal(val) for cid, val in today_rows}

    total_eq_usd = ZERO
    total_unr_usd = ZERO
    total_td_usd = ZERO
    total_real_24h = ZERO
    total_fund_24h = ZERO
    total_comm_24h = ZERO
    conns_out: list[ExchangeFuturesConnectionSummary] = []
    collaterals_out: list[PmCollateralBalanceOut] = []

    for c, acc_name in conn_rows:
        eq_usd = Decimal(c.actual_equity_usd).quantize(MONEY_QUANT)
        unr_usd = Decimal(c.futures_unrealized_usd).quantize(MONEY_QUANT)
        td_usd = today_map.get(c.id, ZERO).quantize(MONEY_QUANT)
        r24 = Decimal(c.futures_realized_24h_usd).quantize(MONEY_QUANT)
        f24 = Decimal(c.futures_funding_24h_usd).quantize(MONEY_QUANT)
        c24 = Decimal(c.futures_commission_24h_usd).quantize(MONEY_QUANT)
        total_eq_usd += eq_usd
        total_unr_usd += unr_usd
        total_td_usd += td_usd
        total_real_24h += r24
        total_fund_24h += f24
        total_comm_24h += c24
        conns_out.append(
            ExchangeFuturesConnectionSummary(
                id=c.id,
                label=c.label,
                account_mode=c.account_mode,  # type: ignore[arg-type]
                spot_account_id=c.spot_account_id,
                spot_account_name=acc_name,
                actual_equity_usd=eq_usd,
                actual_equity_base=(eq_usd * usd_fx).quantize(MONEY_QUANT),
                account_equity_usd=Decimal(c.account_equity_usd).quantize(MONEY_QUANT),
                uni_mmr=Decimal(c.uni_mmr) if c.uni_mmr is not None else None,
                account_status=c.account_status,
                account_initial_margin_usd=Decimal(c.account_initial_margin_usd).quantize(
                    MONEY_QUANT
                ),
                account_maint_margin_usd=Decimal(c.account_maint_margin_usd).quantize(MONEY_QUANT),
                futures_unrealized_usd=unr_usd,
                futures_unrealized_base=(unr_usd * usd_fx).quantize(MONEY_QUANT),
                futures_realized_24h_usd=r24,
                futures_funding_24h_usd=f24,
                futures_commission_24h_usd=c24,
                today_pnl_usd=td_usd,
                today_pnl_base=(td_usd * usd_fx).quantize(MONEY_QUANT),
                open_position_count=pos_counts.get(c.id, 0),
                last_synced_at=c.last_synced_at,
                last_sync_status=c.last_sync_status,  # type: ignore[arg-type]
                last_sync_error=c.last_sync_error,
            )
        )
        for col in c.collateral_balances if isinstance(c.collateral_balances, list) else []:
            if not isinstance(col, dict):
                continue
            collaterals_out.append(
                PmCollateralBalanceOut(
                    connection_id=c.id,
                    connection_label=c.label,
                    asset=str(col.get("asset") or ""),
                    total_wallet_balance=Decimal(str(col.get("total_wallet_balance") or "0")),
                    cross_margin_asset=Decimal(str(col.get("cross_margin_asset") or "0")),
                    cross_margin_borrowed=Decimal(str(col.get("cross_margin_borrowed") or "0")),
                    cross_margin_interest=Decimal(str(col.get("cross_margin_interest") or "0")),
                    um_wallet_balance=Decimal(str(col.get("um_wallet_balance") or "0")),
                    um_unrealized_pnl=Decimal(str(col.get("um_unrealized_pnl") or "0")),
                    cm_wallet_balance=Decimal(str(col.get("cm_wallet_balance") or "0")),
                    cm_unrealized_pnl=Decimal(str(col.get("cm_unrealized_pnl") or "0")),
                    negative_balance=Decimal(str(col.get("negative_balance") or "0")),
                )
            )

    return ExchangeFuturesOverviewResponse(
        base_currency=base_ccy,
        usd_to_base_fx=usd_fx,
        connections_count=len(conns_out),
        total_actual_equity_usd=total_eq_usd.quantize(MONEY_QUANT),
        total_actual_equity_base=(total_eq_usd * usd_fx).quantize(MONEY_QUANT),
        total_unrealized_usd=total_unr_usd.quantize(MONEY_QUANT),
        total_unrealized_base=(total_unr_usd * usd_fx).quantize(MONEY_QUANT),
        total_today_pnl_usd=total_td_usd.quantize(MONEY_QUANT),
        total_today_pnl_base=(total_td_usd * usd_fx).quantize(MONEY_QUANT),
        total_realized_24h_usd=total_real_24h.quantize(MONEY_QUANT),
        total_funding_24h_usd=total_fund_24h.quantize(MONEY_QUANT),
        total_commission_24h_usd=total_comm_24h.quantize(MONEY_QUANT),
        total_open_positions=len(positions_out),
        connections=conns_out,
        positions=positions_out,
        collateral_balances=collaterals_out,
    )
