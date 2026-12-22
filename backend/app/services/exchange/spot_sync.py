"""Spot, Funding, and Simple Earn wallet reconciliation helpers for Binance sync."""

import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import ExchangeConnection
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account
from app.db.models.user import User
from app.services.market.base import QuoteData
from app.services.market.fx import STABLECOIN_USD_ALIASES
from app.services.market.quote_cache import upsert_persisted_quotes
from app.services.portfolio import ReplayEvent, replay_position_events
from app.services.snapshot import (
    get_fx_rate_as_of,
    sync_daily_snapshots_cash_from_date,
)

ZERO = Decimal("0")
MONEY_QUANT = Decimal("0.01")
QTY_EPS = Decimal("0.00000001")


def merge_wallet_balances_dedup_ld(
    *,
    spot: dict[str, Decimal],
    funding: dict[str, Decimal],
    earn: dict[str, Decimal],
    usd_prices: dict[str, Decimal],
    dedup_ld_tokens: bool,
) -> tuple[dict[str, Decimal], Decimal, list[str]]:
    """Merge Spot + Funding + Earn while skipping Simple Earn LD* voucher tokens (e.g. LDUSDT)."""
    merged: dict[str, Decimal] = {}
    skipped_ld: list[str] = []

    for asset, qty in spot.items():
        if qty <= ZERO:
            continue
        if dedup_ld_tokens and asset.startswith("LD") and len(asset) > 2:
            underlying = asset[2:]
            if (
                underlying in earn
                or underlying in usd_prices
                or underlying in STABLECOIN_USD_ALIASES
            ):
                skipped_ld.append(asset)
                continue
        merged[asset] = merged.get(asset, ZERO) + qty

    for src in (funding, earn):
        for asset, qty in src.items():
            if qty > ZERO:
                merged[asset] = merged.get(asset, ZERO) + qty

    stable_usd = ZERO
    non_stable: dict[str, Decimal] = {}
    for asset, qty in merged.items():
        if asset in STABLECOIN_USD_ALIASES or asset == "USD":
            stable_usd += qty
        else:
            non_stable[asset] = qty
    return non_stable, stable_usd.quantize(MONEY_QUANT), skipped_ld


def build_sync_adjust_params(
    *,
    cur_quantity: Decimal,
    cur_avg_cost_fx: Decimal,
    target_qty: Decimal,
    market_price: Decimal,
    usd_to_base: Decimal,
) -> tuple[Decimal, Decimal, Decimal, str]:
    """Return (quantity_delta, unit_price, fx_rate_used, note) for a quantity sync ADJUST.

    - Re-entering after being zeroed (`cur_quantity == 0`): record current market price & FX so
      cost basis is re-established instead of staying at 0.
    - Adjusting an active holding (`cur_quantity > 0`): pass `unit_price=0` & existing FX so any
      user-edited `avg_cost` is preserved intact.
    """
    diff = target_qty - cur_quantity
    if cur_quantity <= ZERO:
        return diff, market_price, usd_to_base, "币安自动同步重新建仓"
    fx = cur_avg_cost_fx if cur_avg_cost_fx > ZERO else usd_to_base
    return diff, ZERO, fx, "币安自动同步数量校准"


async def _replay_and_upsert_position(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    account_id: uuid.UUID,
    asset_id: uuid.UUID,
    rows: list[InvestmentTransaction],
) -> Position:
    rows_sorted = sorted(rows, key=lambda r: (r.occurred_at, r.created_at, r.id))
    state = replay_position_events(
        [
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
    )
    pos = await db.scalar(
        select(Position).where(
            Position.user_id == user_id,
            Position.account_id == account_id,
            Position.asset_id == asset_id,
        )
    )
    if pos is None:
        pos = Position(
            user_id=user_id,
            account_id=account_id,
            asset_id=asset_id,
            quantity=state.quantity,
            avg_cost=state.avg_cost,
            avg_cost_fx=state.avg_cost_fx,
            realized_pnl=state.realized_pnl,
            dividend_total=state.dividend_total,
        )
        db.add(pos)
    else:
        pos.quantity = state.quantity
        pos.avg_cost = state.avg_cost
        pos.avg_cost_fx = state.avg_cost_fx
        pos.realized_pnl = state.realized_pnl
        pos.dividend_total = state.dividend_total
    await db.flush()
    return pos


async def sync_spot_and_cash(
    db: AsyncSession,
    *,
    conn: ExchangeConnection,
    user: User,
    non_stable: dict[str, Decimal],
    stable_usd: Decimal,
    usd_prices: dict[str, Decimal],
    now_utc: datetime,
    today_local: Any,
) -> tuple[int, int]:
    acc = await db.scalar(
        select(Account)
        .where(Account.id == conn.spot_account_id, Account.user_id == user.id)
        .with_for_update()
    )
    if acc is not None:
        acc_ccy = acc.currency.upper()
        if acc_ccy in STABLECOIN_USD_ALIASES or acc_ccy == "USD":
            target_bal = stable_usd.quantize(MONEY_QUANT)
        else:
            fx_to_acc = await get_fx_rate_as_of(db, "USD", acc_ccy, today_local)
            target_bal = (stable_usd * fx_to_acc).quantize(MONEY_QUANT)
        delta = target_bal - Decimal(acc.current_balance)
        if delta != ZERO:
            acc.initial_balance = (Decimal(acc.initial_balance) + delta).quantize(MONEY_QUANT)
            acc.current_balance = target_bal
            await db.flush()
            await sync_daily_snapshots_cash_from_date(db, user.id, now_utc)

    usd_to_base = await get_fx_rate_as_of(db, "USD", user.base_currency.upper(), today_local)
    dust = Decimal(conn.dust_threshold_usd)
    active_targets: dict[str, tuple[Decimal, Decimal]] = {}
    quote_rows: list[QuoteData] = []
    for sym, qty in non_stable.items():
        price = usd_prices.get(sym, ZERO)
        if price <= ZERO or qty * price < dust:
            continue
        active_targets[sym] = (qty.quantize(Decimal("0.0000000001")), price)
        quote_rows.append(
            QuoteData(
                asset_class="CRYPTO",
                symbol=sym,
                name=sym,
                currency="USD",
                price=price,
                source="binance_sync",
                market_status="24x7",
                as_of=now_utc,
            )
        )
    if quote_rows:
        await upsert_persisted_quotes(db, quote_rows, commit=False)

    synced = 0
    for sym, (target_qty, price) in active_targets.items():
        asset = await db.scalar(
            select(Asset).where(Asset.asset_class == "CRYPTO", Asset.symbol == sym)
        )
        if asset is None:
            asset = Asset(
                asset_class="CRYPTO", symbol=sym, name=sym, currency="USD", exchange="BINANCE"
            )
            db.add(asset)
            await db.flush()

        tx_rows = list(
            (
                await db.execute(
                    select(InvestmentTransaction).where(
                        InvestmentTransaction.user_id == user.id,
                        InvestmentTransaction.account_id == conn.spot_account_id,
                        InvestmentTransaction.asset_id == asset.id,
                    )
                )
            )
            .scalars()
            .all()
        )
        if not tx_rows:
            tx = InvestmentTransaction(
                user_id=user.id,
                account_id=conn.spot_account_id,
                asset_id=asset.id,
                event_type="INITIAL",
                quantity_delta=target_qty,
                unit_price=price,
                fee=ZERO,
                currency="USD",
                fx_rate_used=usd_to_base,
                occurred_at=now_utc,
                note="币安自动同步建档",
            )
            db.add(tx)
            await db.flush()
            tx_rows.append(tx)
            await _replay_and_upsert_position(
                db,
                user_id=user.id,
                account_id=conn.spot_account_id,
                asset_id=asset.id,
                rows=tx_rows,
            )
            synced += 1
            continue

        cur_pos = await _replay_and_upsert_position(
            db, user_id=user.id, account_id=conn.spot_account_id, asset_id=asset.id, rows=tx_rows
        )
        diff, adj_price, adj_fx, adj_note = build_sync_adjust_params(
            cur_quantity=Decimal(cur_pos.quantity),
            cur_avg_cost_fx=Decimal(cur_pos.avg_cost_fx),
            target_qty=target_qty,
            market_price=price,
            usd_to_base=usd_to_base,
        )
        if abs(diff) > QTY_EPS:
            tx = InvestmentTransaction(
                user_id=user.id,
                account_id=conn.spot_account_id,
                asset_id=asset.id,
                event_type="ADJUST",
                quantity_delta=diff,
                unit_price=adj_price,
                fee=ZERO,
                currency="USD",
                fx_rate_used=adj_fx,
                occurred_at=now_utc,
                note=adj_note,
            )
            db.add(tx)
            await db.flush()
            tx_rows.append(tx)
            await _replay_and_upsert_position(
                db,
                user_id=user.id,
                account_id=conn.spot_account_id,
                asset_id=asset.id,
                rows=tx_rows,
            )
            synced += 1

    # Zero out CRYPTO positions in THIS bound account only when sold or below dust threshold
    zeroed = 0
    existing_pos_rows = (
        await db.execute(
            select(Position, Asset)
            .join(Asset, Asset.id == Position.asset_id)
            .where(
                Position.user_id == user.id,
                Position.account_id == conn.spot_account_id,
                Position.quantity > ZERO,
                Asset.asset_class == "CRYPTO",
            )
        )
    ).all()
    for pos, asset in existing_pos_rows:
        if asset.symbol.upper() in active_targets:
            continue
        tx_rows = list(
            (
                await db.execute(
                    select(InvestmentTransaction).where(
                        InvestmentTransaction.user_id == user.id,
                        InvestmentTransaction.account_id == conn.spot_account_id,
                        InvestmentTransaction.asset_id == asset.id,
                    )
                )
            )
            .scalars()
            .all()
        )
        tx = InvestmentTransaction(
            user_id=user.id,
            account_id=conn.spot_account_id,
            asset_id=asset.id,
            event_type="ADJUST",
            quantity_delta=-Decimal(pos.quantity),
            unit_price=ZERO,
            fee=ZERO,
            currency="USD",
            fx_rate_used=(
                Decimal(pos.avg_cost_fx) if Decimal(pos.avg_cost_fx) > ZERO else usd_to_base
            ),
            occurred_at=now_utc,
            note="币安自动同步清仓归零",
        )
        db.add(tx)
        await db.flush()
        tx_rows.append(tx)
        await _replay_and_upsert_position(
            db, user_id=user.id, account_id=conn.spot_account_id, asset_id=asset.id, rows=tx_rows
        )
        zeroed += 1
    return synced, zeroed
