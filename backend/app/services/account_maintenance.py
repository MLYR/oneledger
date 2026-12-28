"""账户维护领域服务：余额校准审计留痕与已归档账户安全永久删除。"""

import uuid
from datetime import UTC, datetime
from decimal import Decimal

from fastapi import HTTPException, status
from sqlalchemy import delete, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.exchange import ExchangeConnection
from app.db.models.investment import InvestmentTransaction, Position
from app.db.models.ledger import Account, AccountCalibration, RecurringRule, Transaction
from app.services.snapshot import MONEY_QUANT, ZERO, sync_daily_snapshots_cash_from_date


def _normalize_note(note: str | None) -> str | None:
    """清理校准备注首尾空白，空字符串统一存为 NULL。"""
    if note is None:
        return None
    cleaned = note.strip()
    return cleaned if cleaned else None


async def apply_account_calibration(
    db: AsyncSession,
    *,
    acc: Account,
    target_balance: Decimal,
    source: str = "manual",
    note: str | None = None,
    require_change: bool = True,
) -> AccountCalibration | None:
    """在已加行锁的账户上执行余额校准，平移期初余额保持对账守恒并写入审计记录。"""
    previous_balance = Decimal(acc.current_balance).quantize(MONEY_QUANT)
    target = target_balance.quantize(MONEY_QUANT)
    delta = (target - previous_balance).quantize(MONEY_QUANT)
    if delta == ZERO:
        if require_change:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "CALIBRATION_NO_CHANGE",
                    "message": "目标余额与当前余额一致，无需校准",
                    "details": {},
                },
            )
        return None

    # 同步平移 initial_balance 保证 reconcile_account（期初 + 流水）与 current_balance 恒等。
    acc.initial_balance = (Decimal(acc.initial_balance) + delta).quantize(MONEY_QUANT)
    acc.current_balance = target
    record = AccountCalibration(
        user_id=acc.user_id,
        account_id=acc.id,
        previous_balance=previous_balance,
        new_balance=target,
        delta=delta,
        currency=acc.currency,
        source=source,
        note=_normalize_note(note),
    )
    db.add(record)
    await db.flush()
    await sync_daily_snapshots_cash_from_date(db, acc.user_id, datetime.now(UTC))
    return record


async def record_reconcile_calibration(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    account_id: uuid.UUID,
    recorded_balance: Decimal,
    computed_balance: Decimal,
    diff: Decimal,
) -> AccountCalibration | None:
    """为自动对账修正补写一条 `reconcile_fix` 审计记录，避免余额无声跳变。"""
    if diff == ZERO:
        return None
    acc = await db.scalar(
        select(Account).where(Account.id == account_id, Account.user_id == user_id)
    )
    if acc is None:
        return None
    record = AccountCalibration(
        user_id=user_id,
        account_id=account_id,
        previous_balance=recorded_balance.quantize(MONEY_QUANT),
        new_balance=computed_balance.quantize(MONEY_QUANT),
        delta=diff.quantize(MONEY_QUANT),
        currency=acc.currency,
        source="reconcile_fix",
        note="自动对账流水重算修正",
    )
    db.add(record)
    await db.flush()
    return record


async def permanently_delete_archived_account(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    account_id: uuid.UUID,
) -> None:
    """永久删除已归档账户，校验外部依赖并反向平移对端转账账户期初余额以保证账实守恒。"""
    acc = await db.scalar(
        select(Account)
        .where(Account.id == account_id, Account.user_id == user_id)
        .with_for_update()
    )
    if acc is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    if not acc.is_archived:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "ACCOUNT_NOT_ARCHIVED",
                "message": "仅已归档账户允许永久删除，请先归档该账户",
                "details": {},
            },
        )

    has_exchange = await db.scalar(
        select(ExchangeConnection.id)
        .where(
            ExchangeConnection.user_id == user_id,
            ExchangeConnection.spot_account_id == acc.id,
        )
        .limit(1)
    )
    if has_exchange is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "code": "ACCOUNT_HAS_EXCHANGE_CONNECTION",
                "message": "该账户仍绑定交易所连接，请先解绑后再删除",
                "details": {},
            },
        )

    has_active_pos = await db.scalar(
        select(Position.id)
        .where(
            Position.user_id == user_id,
            Position.account_id == acc.id,
            Position.quantity > ZERO,
        )
        .limit(1)
    )
    if has_active_pos is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "code": "ACCOUNT_HAS_ACTIVE_POSITIONS",
                "message": "该账户仍有未清仓持仓，请先清仓后再删除",
                "details": {},
            },
        )

    # 先清理引用本账户的周期规则。
    await db.execute(
        delete(RecurringRule).where(
            RecurringRule.user_id == user_id,
            or_(RecurringRule.account_id == acc.id, RecurringRule.to_account_id == acc.id),
        )
    )

    # 对跨账户转账的对端账户反向平移期初余额，避免删掉流水后对端对账失衡。
    related_txs = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user_id,
                or_(Transaction.account_id == acc.id, Transaction.to_account_id == acc.id),
            )
        )
    ).scalars().all()

    peer_deltas: dict[uuid.UUID, Decimal] = {}
    for tx in related_txs:
        if tx.tx_type != "transfer":
            continue
        if tx.account_id == acc.id and tx.to_account_id is not None and tx.to_account_id != acc.id:
            # 本账户转出 -> 对端曾入账 credited；删除本条流水后对端期初需补回 credited。
            credited = Decimal(tx.to_amount if tx.to_amount is not None else tx.amount)
            peer_deltas[tx.to_account_id] = peer_deltas.get(tx.to_account_id, ZERO) + credited
        elif tx.to_account_id == acc.id and tx.account_id != acc.id:
            # 对端转出 -> 对端曾扣减 amount；删除本条流水后对端期初需扣减 amount。
            debited = Decimal(tx.amount)
            peer_deltas[tx.account_id] = peer_deltas.get(tx.account_id, ZERO) - debited

    if peer_deltas:
        peer_rows = (
            await db.execute(
                select(Account)
                .where(
                    Account.user_id == user_id,
                    Account.id.in_(list(peer_deltas.keys())),
                )
                .with_for_update()
            )
        ).scalars().all()
        for peer in peer_rows:
            shift = peer_deltas[peer.id].quantize(MONEY_QUANT)
            peer.initial_balance = (Decimal(peer.initial_balance) + shift).quantize(MONEY_QUANT)

    if related_txs:
        await db.execute(
            delete(Transaction).where(Transaction.id.in_([tx.id for tx in related_txs]))
        )

    await db.execute(
        delete(InvestmentTransaction).where(
            InvestmentTransaction.user_id == user_id,
            InvestmentTransaction.account_id == acc.id,
        )
    )
    await db.execute(
        delete(Position).where(
            Position.user_id == user_id,
            Position.account_id == acc.id,
        )
    )
    await db.delete(acc)
    await db.commit()
