import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime
from decimal import Decimal

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Transaction
from app.schemas.investments import InvestmentTxCreate, InvestmentTxUpdate
from app.services.ledger import compute_balance_deltas

QTY_QUANT = Decimal("0.0000000001")
PRICE_QUANT = Decimal("0.0000000001")
FX_QUANT = Decimal("0.00000001")
MONEY_QUANT = Decimal("0.01")
PCT_QUANT = Decimal("0.01")
ZERO = Decimal("0")


@dataclass(slots=True)
class ReplayEvent:
    event_type: str
    quantity_delta: Decimal
    unit_price: Decimal
    fee: Decimal
    fx_rate_used: Decimal
    occurred_at: datetime


@dataclass(slots=True)
class ReplayedPositionState:
    quantity: Decimal
    avg_cost: Decimal
    avg_cost_fx: Decimal
    realized_pnl: Decimal
    dividend_total: Decimal


@dataclass(slots=True)
class PnlBreakdown:
    cost_basis_base: Decimal
    market_value_native: Decimal
    market_value_base: Decimal
    unrealized_pnl_base: Decimal
    unrealized_pnl_pct: Decimal | None
    asset_pnl_base: Decimal
    fx_pnl_base: Decimal
    today_pnl_base: Decimal
    realized_pnl_base: Decimal
    dividend_total_base: Decimal


def replay_position_events(events: Sequence[ReplayEvent]) -> ReplayedPositionState:
    """Replay investment events in chronological order to compute exact weighted-average state."""
    quantity = ZERO
    avg_cost = ZERO
    avg_cost_fx = Decimal("1")
    realized_pnl = ZERO
    dividend_total = ZERO

    for ev in events:
        etype = ev.event_type
        qty_delta = Decimal(ev.quantity_delta)
        unit_price = Decimal(ev.unit_price)
        fee = Decimal(ev.fee)
        fx_rate = Decimal(ev.fx_rate_used) if ev.fx_rate_used > ZERO else Decimal("1")

        if etype in ("INITIAL", "BUY"):
            qty_add = abs(qty_delta)
            if qty_add <= ZERO:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "INVALID_QUANTITY",
                        "message": f"{etype} 事件的数量必须大于 0",
                        "details": {},
                    },
                )
            old_cost_native = quantity * avg_cost
            add_cost_native = qty_add * unit_price + fee
            new_qty = quantity + qty_add
            new_cost_native = old_cost_native + add_cost_native

            new_avg_cost = (new_cost_native / new_qty) if new_qty > ZERO else ZERO
            if new_cost_native > ZERO:
                new_avg_fx = (
                    old_cost_native * avg_cost_fx + add_cost_native * fx_rate
                ) / new_cost_native
            else:
                new_avg_fx = fx_rate

            quantity = new_qty
            avg_cost = new_avg_cost
            avg_cost_fx = new_avg_fx

        elif etype == "SELL":
            qty_sell = abs(qty_delta)
            if qty_sell <= ZERO:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "INVALID_QUANTITY",
                        "message": "SELL 事件的卖出数量必须大于 0",
                        "details": {},
                    },
                )
            if qty_sell > quantity + Decimal("0.00000001"):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "INSUFFICIENT_POSITION_QUANTITY",
                        "message": f"卖出数量 ({qty_sell}) 超过当前持仓数量 ({quantity})",
                        "details": {},
                    },
                )
            realized_pnl += qty_sell * (unit_price - avg_cost) - fee
            quantity = max(ZERO, quantity - qty_sell)
            if quantity == ZERO:
                avg_cost = ZERO

        elif etype == "DIVIDEND_CASH":
            if qty_delta > ZERO and unit_price > ZERO:
                cash_div = qty_delta * unit_price - fee
            else:
                cash_div = unit_price - fee
            dividend_total += cash_div

        elif etype in ("DIVIDEND_REINVEST", "AIRDROP"):
            qty_add = abs(qty_delta)
            if qty_add <= ZERO:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "INVALID_QUANTITY",
                        "message": f"{etype} 事件的增加份额必须大于 0",
                        "details": {},
                    },
                )
            old_cost_native = quantity * avg_cost
            add_cost_native = qty_add * unit_price + fee
            new_qty = quantity + qty_add
            new_cost_native = old_cost_native + add_cost_native

            avg_cost = (new_cost_native / new_qty) if new_qty > ZERO else ZERO
            if new_cost_native > ZERO and add_cost_native > ZERO:
                avg_cost_fx = (
                    old_cost_native * avg_cost_fx + add_cost_native * fx_rate
                ) / new_cost_native
            elif quantity == ZERO:
                avg_cost_fx = fx_rate
            quantity = new_qty

        elif etype == "SPLIT":
            ratio = qty_delta
            if ratio <= ZERO:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "INVALID_SPLIT_RATIO",
                        "message": "SPLIT 拆合股比例必须大于 0（如 2 为 1 拆 2，0.5 为 2 合 1）",
                        "details": {},
                    },
                )
            if quantity > ZERO:
                quantity = quantity * ratio
                avg_cost = avg_cost / ratio

        elif etype == "ADJUST":
            new_qty = quantity + qty_delta
            if new_qty < ZERO:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail={
                        "code": "NEGATIVE_POSITION_QUANTITY",
                        "message": "ADJUST 调整后持仓数量不能为负数",
                        "details": {},
                    },
                )
            quantity = new_qty
            if unit_price > ZERO:
                avg_cost = unit_price
            if quantity == ZERO:
                avg_cost = ZERO
            if fx_rate > ZERO and ev.fx_rate_used > ZERO:
                avg_cost_fx = fx_rate

        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "UNSUPPORTED_EVENT_TYPE",
                    "message": f"不支持的投资事件类型: {etype}",
                    "details": {},
                },
            )

    return ReplayedPositionState(
        quantity=quantity.quantize(QTY_QUANT),
        avg_cost=avg_cost.quantize(PRICE_QUANT),
        avg_cost_fx=avg_cost_fx.quantize(FX_QUANT),
        realized_pnl=realized_pnl.quantize(MONEY_QUANT),
        dividend_total=dividend_total.quantize(MONEY_QUANT),
    )


def compute_pnl_breakdown(
    *,
    quantity: Decimal,
    avg_cost: Decimal,
    avg_cost_fx: Decimal,
    latest_price: Decimal,
    current_fx: Decimal,
    prev_close: Decimal | None = None,
    realized_pnl_native: Decimal = ZERO,
    dividend_total_native: Decimal = ZERO,
) -> PnlBreakdown:
    """Decompose total unrealized PnL into asset price contribution + FX contribution."""
    cost_raw = quantity * avg_cost * avg_cost_fx
    mv_native_raw = quantity * latest_price
    mv_base_raw = mv_native_raw * current_fx

    asset_pnl_raw = quantity * (latest_price - avg_cost) * avg_cost_fx
    fx_pnl_raw = quantity * latest_price * (current_fx - avg_cost_fx)
    unrealized_raw = mv_base_raw - cost_raw

    unrealized_pct = (
        ((unrealized_raw / cost_raw) * Decimal("100")).quantize(PCT_QUANT)
        if cost_raw > ZERO
        else None
    )
    today_pnl_raw = (
        quantity * (latest_price - prev_close) * current_fx
        if (prev_close is not None and prev_close > ZERO)
        else ZERO
    )

    return PnlBreakdown(
        cost_basis_base=cost_raw.quantize(MONEY_QUANT),
        market_value_native=mv_native_raw.quantize(MONEY_QUANT),
        market_value_base=mv_base_raw.quantize(MONEY_QUANT),
        unrealized_pnl_base=unrealized_raw.quantize(MONEY_QUANT),
        unrealized_pnl_pct=unrealized_pct,
        asset_pnl_base=asset_pnl_raw.quantize(MONEY_QUANT),
        fx_pnl_base=fx_pnl_raw.quantize(MONEY_QUANT),
        today_pnl_base=today_pnl_raw.quantize(MONEY_QUANT),
        realized_pnl_base=(realized_pnl_native * current_fx).quantize(MONEY_QUANT),
        dividend_total_base=(dividend_total_native * current_fx).quantize(MONEY_QUANT),
    )


def compute_flow_adjusted_today_pnl(
    *,
    ending_qty: Decimal,
    latest_price: Decimal,
    prev_close: Decimal | None,
    current_fx: Decimal,
    today_events: Sequence[ReplayEvent],
) -> tuple[Decimal, Decimal | None]:
    """Compute same-day flow-adjusted P&L (and effective % return) for a position.

    - Opening shares held before today (including today's INITIAL) earn `(latest - prev_close)`.
    - Same-day BUY shares earn `(latest - unit_price) - fee`.
    - Same-day SELL shares earn `(unit_price - prev_close) - fee`, algebraically applied as
      `opening_qty * (latest - prev_close) + sell_qty * (unit_price - latest) - fee`.
    - Same-day DIVIDEND_CASH adds net dividend.
    """
    has_flow = any(
        ev.event_type in ("BUY", "SELL", "DIVIDEND_CASH", "DIVIDEND_REINVEST", "AIRDROP", "ADJUST")
        for ev in today_events
    )
    if not has_flow:
        if prev_close is not None and prev_close > ZERO:
            raw = ending_qty * (latest_price - prev_close) * current_fx
            return raw.quantize(MONEY_QUANT), None
        return ZERO.quantize(MONEY_QUANT), None

    # Reconstruct opening_qty (pre-day shares + today's INITIAL) from ending_qty in reverse order
    opening_qty = Decimal(ending_qty)
    for ev in reversed(today_events):
        etype = ev.event_type
        q_delta = Decimal(ev.quantity_delta)
        if etype in ("BUY", "DIVIDEND_REINVEST", "AIRDROP"):
            opening_qty -= abs(q_delta)
        elif etype == "SELL":
            opening_qty += abs(q_delta)
        elif etype == "ADJUST":
            opening_qty -= q_delta
        elif etype == "SPLIT" and q_delta > ZERO:
            opening_qty = opening_qty / q_delta
    if opening_qty < ZERO:
        opening_qty = ZERO

    pnl_native = ZERO
    denom_native = ZERO
    if opening_qty > ZERO and prev_close is not None and prev_close > ZERO:
        pnl_native += opening_qty * (latest_price - prev_close)
        denom_native += opening_qty * prev_close

    for ev in today_events:
        etype = ev.event_type
        qty_abs = abs(Decimal(ev.quantity_delta))
        unit_p = Decimal(ev.unit_price)
        fee = Decimal(ev.fee)
        if etype == "BUY":
            pnl_native += qty_abs * (latest_price - unit_p) - fee
            denom_native += qty_abs * unit_p + fee
        elif etype == "SELL":
            if prev_close is not None and prev_close > ZERO:
                pnl_native += qty_abs * (unit_p - latest_price) - fee
            else:
                pnl_native -= fee
        elif etype == "DIVIDEND_CASH":
            raw_div = (
                ev.quantity_delta * unit_p - fee
                if (ev.quantity_delta > ZERO and unit_p > ZERO)
                else unit_p - fee
            )
            pnl_native += raw_div

    pnl_base = (pnl_native * current_fx).quantize(MONEY_QUANT)
    eff_pct = (
        ((pnl_native / denom_native) * Decimal("100")).quantize(PCT_QUANT)
        if denom_native > ZERO
        else None
    )
    return pnl_base, eff_pct


def _default_currency_for_class(asset_class: str) -> str:
    return {
        "CN_STOCK": "CNY",
        "CN_FUND": "CNY",
        "CN_QDII": "CNY",
        "HK_STOCK": "HKD",
        "US_STOCK": "USD",
        "CRYPTO": "USD",
    }.get(asset_class, "CNY")


async def resolve_or_create_asset(db: AsyncSession, payload: InvestmentTxCreate) -> Asset:
    if payload.asset_id is not None:
        asset = await db.scalar(select(Asset).where(Asset.id == payload.asset_id))
        if asset is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail={"code": "ASSET_NOT_FOUND", "message": "指定投资标的不存在", "details": {}},
            )
        return asset

    if not payload.asset_class or not payload.symbol:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "ASSET_REQUIRED",
                "message": "必须提供 asset_id，或同时提供 asset_class 与 symbol",
                "details": {},
            },
        )

    norm_sym = payload.symbol.strip().upper()
    existing = await db.scalar(
        select(Asset).where(
            Asset.asset_class == payload.asset_class,
            Asset.symbol == norm_sym,
        )
    )
    if existing is not None:
        return existing

    asset = Asset(
        asset_class=payload.asset_class,
        symbol=norm_sym,
        name=(payload.asset_name or norm_sym).strip(),
        currency=(payload.currency or _default_currency_for_class(payload.asset_class)).upper(),
        exchange=payload.exchange,
    )
    db.add(asset)
    await db.flush()
    return asset


async def recompute_position_from_db(
    db: AsyncSession,
    user_id: uuid.UUID,
    account_id: uuid.UUID,
    asset_id: uuid.UUID,
) -> Position:
    """Replay all DB investment_transactions for (user, account, asset) and upsert Position."""
    tx_stmt = (
        select(InvestmentTransaction)
        .where(
            InvestmentTransaction.user_id == user_id,
            InvestmentTransaction.account_id == account_id,
            InvestmentTransaction.asset_id == asset_id,
        )
        .order_by(
            InvestmentTransaction.occurred_at.asc(),
            InvestmentTransaction.created_at.asc(),
            InvestmentTransaction.id.asc(),
        )
    )
    rows = (await db.execute(tx_stmt)).scalars().all()

    events = [
        ReplayEvent(
            event_type=row.event_type,
            quantity_delta=row.quantity_delta,
            unit_price=row.unit_price,
            fee=row.fee,
            fx_rate_used=row.fx_rate_used,
            occurred_at=row.occurred_at,
        )
        for row in rows
    ]
    state = replay_position_events(events)

    pos = await db.scalar(
        select(Position)
        .where(
            Position.user_id == user_id,
            Position.account_id == account_id,
            Position.asset_id == asset_id,
        )
        .with_for_update()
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


def compute_linked_cash_spec(
    *,
    event_type: str,
    quantity_delta: Decimal,
    unit_price: Decimal,
    fee: Decimal,
    tx_currency: str,
    cash_currency: str,
    fx_rate_to_base: Decimal,
    base_currency: str = "CNY",
    fx_tx_to_cash: Decimal | None = None,
) -> tuple[str, Decimal, Decimal] | None:
    """Compute (tx_type, cash_amount_in_cash_ccy, fx_used) for linked investment cash tx.

    Supports cross-currency conversion (e.g., USD stock bought with CNY account).
    """
    if event_type == "BUY":
        native_amount = abs(quantity_delta) * unit_price + fee
        tx_type = "expense"
    elif event_type == "SELL":
        native_amount = max(ZERO, abs(quantity_delta) * unit_price - fee)
        tx_type = "income"
    elif event_type == "DIVIDEND_CASH":
        native_amount = (
            quantity_delta * unit_price - fee
            if (quantity_delta > ZERO and unit_price > ZERO)
            else unit_price - fee
        )
        tx_type = "income"
    else:
        return None

    if native_amount <= ZERO:
        return None

    src_ccy = tx_currency.strip().upper()
    dst_ccy = cash_currency.strip().upper()
    base_ccy = base_currency.strip().upper()

    if src_ccy == dst_ccy:
        fx_used = Decimal("1.00000000")
    elif fx_tx_to_cash is not None and fx_tx_to_cash > ZERO:
        fx_used = fx_tx_to_cash.quantize(FX_QUANT)
    elif dst_ccy == base_ccy and fx_rate_to_base > ZERO:
        fx_used = fx_rate_to_base.quantize(FX_QUANT)
    else:
        fx_used = Decimal("1.00000000")

    cash_amount = (native_amount * fx_used).quantize(MONEY_QUANT)
    if cash_amount <= ZERO:
        return None
    return tx_type, cash_amount, fx_used


def _default_linked_note(asset: Asset, event_type: str) -> str:
    if event_type == "BUY":
        return f"买入 {asset.name} ({asset.symbol})"
    if event_type == "SELL":
        return f"卖出 {asset.name} ({asset.symbol})"
    return f"现金分红 {asset.name} ({asset.symbol})"


async def _apply_linked_cash_tx(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    cash_account_id: uuid.UUID,
    asset: Asset,
    event_type: str,
    quantity_delta: Decimal,
    unit_price: Decimal,
    fee: Decimal,
    tx_currency: str,
    fx_rate_to_base: Decimal,
    base_currency: str,
    fx_tx_to_cash: Decimal | None,
    occurred_at: datetime,
    note: str | None,
) -> Transaction | None:
    """Create linked ledger Transaction and atomically update locked cash account balance."""
    if event_type not in ("BUY", "SELL", "DIVIDEND_CASH"):
        return None

    cash_acc = await db.scalar(
        select(Account)
        .where(Account.id == cash_account_id, Account.user_id == user_id)
        .with_for_update()
    )
    if cash_acc is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "code": "CASH_ACCOUNT_NOT_FOUND",
                "message": "联动资金账户不存在",
                "details": {},
            },
        )

    spec = compute_linked_cash_spec(
        event_type=event_type,
        quantity_delta=quantity_delta,
        unit_price=unit_price,
        fee=fee,
        tx_currency=tx_currency,
        cash_currency=cash_acc.currency,
        fx_rate_to_base=fx_rate_to_base,
        base_currency=base_currency,
        fx_tx_to_cash=fx_tx_to_cash,
    )
    if spec is None:
        return None

    tx_type, cash_amount, fx_used = spec
    src_delta, _ = compute_balance_deltas(tx_type, cash_amount)
    # Allow negative balance for personal bookkeeping convenience (soft warning in UI)
    cash_acc.current_balance = (cash_acc.current_balance + src_delta).quantize(MONEY_QUANT)

    linked_tx = Transaction(
        user_id=user_id,
        account_id=cash_acc.id,
        tx_type=tx_type,
        amount=cash_amount,
        currency=cash_acc.currency,
        fx_rate_used=fx_used if tx_currency.upper() != cash_acc.currency.upper() else None,
        occurred_at=occurred_at,
        note=note or _default_linked_note(asset, event_type),
        tags=["investment", event_type.lower()],
        source="investment_link",
    )
    db.add(linked_tx)
    await db.flush()
    return linked_tx


async def _sync_linked_cash_tx_on_update(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    inv_tx: InvestmentTransaction,
    asset: Asset,
    old_account_id: uuid.UUID,
    new_account_id: uuid.UUID,
    sync_linked_cash_account: bool = True,
    base_currency: str = "CNY",
    fx_tx_to_cash: Decimal | None = None,
) -> None:
    """Keep linked cash Transaction & locked Account balance in sync on PATCH."""
    if inv_tx.linked_tx_id is None:
        return
    tx = await db.scalar(
        select(Transaction).where(
            Transaction.id == inv_tx.linked_tx_id,
            Transaction.user_id == user_id,
        )
    )
    if tx is None:
        inv_tx.linked_tx_id = None
        return

    old_cash_acc = await db.scalar(
        select(Account)
        .where(Account.id == tx.account_id, Account.user_id == user_id)
        .with_for_update()
    )
    if old_cash_acc is None:
        return

    # 1. Revert previous balance impact on original cash account
    old_delta, _ = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
    old_cash_acc.current_balance = (old_cash_acc.current_balance - old_delta).quantize(MONEY_QUANT)

    # 2. If position account changed and linked cash tx belonged to the old position account,
    #    migrate the linked cash tx to the new position account when requested.
    target_cash_acc = old_cash_acc
    if (
        sync_linked_cash_account
        and new_account_id != old_account_id
        and tx.account_id == old_account_id
    ):
        moved_acc = await db.scalar(
            select(Account)
            .where(Account.id == new_account_id, Account.user_id == user_id)
            .with_for_update()
        )
        if moved_acc is not None:
            target_cash_acc = moved_acc

    # 3. Compute new linked cash amount in target_cash_acc currency
    new_spec = compute_linked_cash_spec(
        event_type=inv_tx.event_type,
        quantity_delta=inv_tx.quantity_delta,
        unit_price=inv_tx.unit_price,
        fee=inv_tx.fee,
        tx_currency=inv_tx.currency,
        cash_currency=target_cash_acc.currency,
        fx_rate_to_base=inv_tx.fx_rate_used,
        base_currency=base_currency,
        fx_tx_to_cash=fx_tx_to_cash,
    )
    if new_spec is None:
        inv_tx.linked_tx_id = None
        await db.delete(tx)
        await db.flush()
        return

    new_tx_type, new_amount, new_fx = new_spec
    new_delta, _ = compute_balance_deltas(new_tx_type, new_amount)
    target_cash_acc.current_balance = (
        target_cash_acc.current_balance + new_delta
    ).quantize(MONEY_QUANT)

    tx.account_id = target_cash_acc.id
    tx.currency = target_cash_acc.currency
    tx.tx_type = new_tx_type
    tx.amount = new_amount
    tx.fx_rate_used = (
        new_fx if inv_tx.currency.upper() != target_cash_acc.currency.upper() else None
    )
    tx.occurred_at = inv_tx.occurred_at
    tx.note = inv_tx.note or _default_linked_note(asset, inv_tx.event_type)
    tx.tags = ["investment", inv_tx.event_type.lower()]
    await db.flush()


async def _revert_linked_cash_tx(
    db: AsyncSession, user_id: uuid.UUID, linked_tx_id: uuid.UUID | None
) -> None:
    if linked_tx_id is None:
        return
    tx = await db.scalar(
        select(Transaction).where(Transaction.id == linked_tx_id, Transaction.user_id == user_id)
    )
    if tx is None:
        return
    acc = await db.scalar(
        select(Account)
        .where(Account.id == tx.account_id, Account.user_id == user_id)
        .with_for_update()
    )
    if acc is not None:
        src_delta, _ = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
        acc.current_balance = (acc.current_balance - src_delta).quantize(MONEY_QUANT)
    await db.delete(tx)
    await db.flush()


async def create_investment_tx_atomic(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    payload: InvestmentTxCreate,
    fx_rate_resolved: Decimal,
    base_currency: str = "CNY",
    fx_tx_to_cash: Decimal | None = None,
    idempotency_key: str | None = None,
) -> tuple[InvestmentTransaction, Asset, Account]:
    if idempotency_key:
        existing = await db.scalar(
            select(InvestmentTransaction).where(
                InvestmentTransaction.user_id == user_id,
                InvestmentTransaction.idempotency_key == idempotency_key,
            )
        )
        if existing is not None:
            asset = await db.scalar(select(Asset).where(Asset.id == existing.asset_id))
            account = await db.scalar(select(Account).where(Account.id == existing.account_id))
            assert asset is not None and account is not None
            return existing, asset, account

    account = await db.scalar(
        select(Account).where(Account.id == payload.account_id, Account.user_id == user_id)
    )
    if account is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "关联持仓账户不存在", "details": {}},
        )

    asset = await resolve_or_create_asset(db, payload)
    tx_currency = (payload.currency or asset.currency).upper()

    linked_tx: Transaction | None = None
    if payload.link_cash_account:
        target_cash_acc_id = payload.cash_account_id or account.id
        linked_tx = await _apply_linked_cash_tx(
            db,
            user_id=user_id,
            cash_account_id=target_cash_acc_id,
            asset=asset,
            event_type=payload.event_type,
            quantity_delta=payload.quantity_delta,
            unit_price=payload.unit_price,
            fee=payload.fee,
            tx_currency=tx_currency,
            fx_rate_to_base=fx_rate_resolved,
            base_currency=base_currency,
            fx_tx_to_cash=fx_tx_to_cash,
            occurred_at=payload.occurred_at,
            note=payload.note,
        )

    inv_tx = InvestmentTransaction(
        user_id=user_id,
        account_id=account.id,
        asset_id=asset.id,
        event_type=payload.event_type,
        quantity_delta=payload.quantity_delta.quantize(QTY_QUANT),
        unit_price=payload.unit_price.quantize(PRICE_QUANT),
        fee=payload.fee.quantize(Decimal("0.0001")),
        currency=tx_currency,
        fx_rate_used=fx_rate_resolved.quantize(FX_QUANT),
        linked_tx_id=linked_tx.id if linked_tx else None,
        occurred_at=payload.occurred_at,
        note=payload.note,
        idempotency_key=idempotency_key,
    )
    db.add(inv_tx)
    await db.flush()

    await recompute_position_from_db(db, user_id, account.id, asset.id)
    await db.commit()
    await db.refresh(inv_tx)
    return inv_tx, asset, account


async def update_investment_tx_atomic(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    tx_id: uuid.UUID,
    payload: InvestmentTxUpdate,
    base_currency: str = "CNY",
    fx_tx_to_cash: Decimal | None = None,
) -> tuple[InvestmentTransaction, Asset, Account]:
    inv_tx = await db.scalar(
        select(InvestmentTransaction).where(
            InvestmentTransaction.id == tx_id,
            InvestmentTransaction.user_id == user_id,
        )
    )
    if inv_tx is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "INV_TX_NOT_FOUND", "message": "未找到对应投资流水", "details": {}},
        )

    old_account_id = inv_tx.account_id
    if payload.account_id is not None and payload.account_id != old_account_id:
        target_acc = await db.scalar(
            select(Account).where(Account.id == payload.account_id, Account.user_id == user_id)
        )
        if target_acc is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail={
                    "code": "ACCOUNT_NOT_FOUND",
                    "message": "目标持仓账户不存在",
                    "details": {},
                },
            )
        inv_tx.account_id = payload.account_id

    if payload.event_type is not None:
        inv_tx.event_type = payload.event_type
    if payload.quantity_delta is not None:
        inv_tx.quantity_delta = payload.quantity_delta.quantize(QTY_QUANT)
    if payload.unit_price is not None:
        inv_tx.unit_price = payload.unit_price.quantize(PRICE_QUANT)
    if payload.fee is not None:
        inv_tx.fee = payload.fee.quantize(Decimal("0.0001"))
    if payload.fx_rate_used is not None:
        inv_tx.fx_rate_used = payload.fx_rate_used.quantize(FX_QUANT)
    if payload.occurred_at is not None:
        inv_tx.occurred_at = payload.occurred_at
    if payload.note is not None:
        inv_tx.note = payload.note

    await db.flush()
    asset = await db.scalar(select(Asset).where(Asset.id == inv_tx.asset_id))
    assert asset is not None
    await _sync_linked_cash_tx_on_update(
        db,
        user_id=user_id,
        inv_tx=inv_tx,
        asset=asset,
        old_account_id=old_account_id,
        new_account_id=inv_tx.account_id,
        sync_linked_cash_account=payload.sync_linked_cash_account,
        base_currency=base_currency,
        fx_tx_to_cash=fx_tx_to_cash,
    )

    if inv_tx.account_id != old_account_id:
        remaining_old = await db.scalar(
            select(InvestmentTransaction.id)
            .where(
                InvestmentTransaction.user_id == user_id,
                InvestmentTransaction.account_id == old_account_id,
                InvestmentTransaction.asset_id == inv_tx.asset_id,
            )
            .limit(1)
        )
        if remaining_old is not None:
            await recompute_position_from_db(db, user_id, old_account_id, inv_tx.asset_id)
        else:
            old_pos = await db.scalar(
                select(Position).where(
                    Position.user_id == user_id,
                    Position.account_id == old_account_id,
                    Position.asset_id == inv_tx.asset_id,
                )
            )
            if old_pos is not None:
                await db.delete(old_pos)
                await db.flush()

    await recompute_position_from_db(db, user_id, inv_tx.account_id, inv_tx.asset_id)
    await db.commit()
    await db.refresh(inv_tx)

    account = await db.scalar(select(Account).where(Account.id == inv_tx.account_id))
    assert account is not None
    return inv_tx, asset, account


async def delete_investment_tx_atomic(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    tx_id: uuid.UUID,
) -> None:
    inv_tx = await db.scalar(
        select(InvestmentTransaction).where(
            InvestmentTransaction.id == tx_id,
            InvestmentTransaction.user_id == user_id,
        )
    )
    if inv_tx is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "INV_TX_NOT_FOUND", "message": "未找到对应投资流水", "details": {}},
        )

    account_id = inv_tx.account_id
    asset_id = inv_tx.asset_id
    linked_tx_id = inv_tx.linked_tx_id

    await db.delete(inv_tx)
    await db.flush()
    await _revert_linked_cash_tx(db, user_id, linked_tx_id)
    await recompute_position_from_db(db, user_id, account_id, asset_id)
    await db.commit()


async def move_position_account_atomic(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    position_id: uuid.UUID,
    target_account_id: uuid.UUID,
    move_linked_cash_txs: bool = True,
    base_currency: str = "CNY",
) -> tuple[uuid.UUID, uuid.UUID, int, int]:
    """Migrate all investment transactions of a position to another account and replay."""
    pos = await db.scalar(
        select(Position).where(Position.id == position_id, Position.user_id == user_id)
    )
    if pos is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "POSITION_NOT_FOUND", "message": "未找到对应持仓记录", "details": {}},
        )

    if target_account_id == pos.account_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "SAME_ACCOUNT_MOVE",
                "message": "目标账户与当前持仓账户相同",
                "details": {},
            },
        )

    old_account_id = pos.account_id
    asset_id = pos.asset_id

    # Lock both accounts in deterministic ID order to avoid deadlocks
    lock_ids = sorted([old_account_id, target_account_id])
    locked_accs = {
        a.id: a
        for a in (
            await db.execute(
                select(Account)
                .where(Account.user_id == user_id, Account.id.in_(lock_ids))
                .order_by(Account.id)
                .with_for_update()
            )
        )
        .scalars()
        .all()
    }
    old_acc = locked_accs.get(old_account_id)
    target_acc = locked_accs.get(target_account_id)
    if target_acc is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "目标账户不存在", "details": {}},
        )

    tx_stmt = (
        select(InvestmentTransaction)
        .where(
            InvestmentTransaction.user_id == user_id,
            InvestmentTransaction.account_id == old_account_id,
            InvestmentTransaction.asset_id == asset_id,
        )
        .order_by(
            InvestmentTransaction.occurred_at.asc(),
            InvestmentTransaction.created_at.asc(),
            InvestmentTransaction.id.asc(),
        )
    )
    inv_txs = (await db.execute(tx_stmt)).scalars().all()

    moved_cash_count = 0
    for inv_tx in inv_txs:
        inv_tx.account_id = target_account_id
        if move_linked_cash_txs and inv_tx.linked_tx_id is not None and old_acc is not None:
            linked_tx = await db.scalar(
                select(Transaction).where(
                    Transaction.id == inv_tx.linked_tx_id,
                    Transaction.user_id == user_id,
                )
            )
            if linked_tx is not None and linked_tx.account_id == old_account_id:
                old_delta, _ = compute_balance_deltas(
                    linked_tx.tx_type, linked_tx.amount, linked_tx.to_amount
                )
                old_acc.current_balance = (old_acc.current_balance - old_delta).quantize(
                    MONEY_QUANT
                )

                new_spec = compute_linked_cash_spec(
                    event_type=inv_tx.event_type,
                    quantity_delta=inv_tx.quantity_delta,
                    unit_price=inv_tx.unit_price,
                    fee=inv_tx.fee,
                    tx_currency=inv_tx.currency,
                    cash_currency=target_acc.currency,
                    fx_rate_to_base=inv_tx.fx_rate_used,
                    base_currency=base_currency,
                )
                if new_spec is not None:
                    new_tx_type, new_amount, new_fx = new_spec
                    new_delta, _ = compute_balance_deltas(new_tx_type, new_amount)
                    target_acc.current_balance = (
                        target_acc.current_balance + new_delta
                    ).quantize(MONEY_QUANT)

                    linked_tx.account_id = target_acc.id
                    linked_tx.currency = target_acc.currency
                    linked_tx.tx_type = new_tx_type
                    linked_tx.amount = new_amount
                    linked_tx.fx_rate_used = (
                        new_fx
                        if inv_tx.currency.upper() != target_acc.currency.upper()
                        else None
                    )
                    moved_cash_count += 1

    await db.flush()
    await db.delete(pos)
    await db.flush()

    new_pos = await recompute_position_from_db(db, user_id, target_account_id, asset_id)
    await db.commit()
    return position_id, new_pos.id, len(inv_txs), moved_cash_count


async def delete_position_atomic(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    position_id: uuid.UUID,
) -> tuple[uuid.UUID, int, int]:
    """Undo a mistakenly entered position by deleting its transactions and reverting cash."""
    pos = await db.scalar(
        select(Position).where(Position.id == position_id, Position.user_id == user_id)
    )
    if pos is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "POSITION_NOT_FOUND", "message": "未找到对应持仓记录", "details": {}},
        )

    tx_stmt = select(InvestmentTransaction).where(
        InvestmentTransaction.user_id == user_id,
        InvestmentTransaction.account_id == pos.account_id,
        InvestmentTransaction.asset_id == pos.asset_id,
    )
    inv_txs = (await db.execute(tx_stmt)).scalars().all()

    deleted_tx_count = len(inv_txs)
    reverted_cash_count = 0
    for inv_tx in inv_txs:
        linked_tx_id = inv_tx.linked_tx_id
        await db.delete(inv_tx)
        await db.flush()
        if linked_tx_id is not None:
            existing_tx = await db.scalar(
                select(Transaction.id).where(
                    Transaction.id == linked_tx_id,
                    Transaction.user_id == user_id,
                )
            )
            if existing_tx is not None:
                await _revert_linked_cash_tx(db, user_id, linked_tx_id)
                reverted_cash_count += 1

    await db.delete(pos)
    await db.commit()
    return position_id, deleted_tx_count, reverted_cash_count
