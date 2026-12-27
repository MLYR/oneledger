"""日常收支流水接口：多维筛选分页查询、本位币小计及带幂等控制的原子增删改。"""

import uuid
from datetime import UTC, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, Header, Query, status
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Category, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import (
    TransactionCreate,
    TransactionOut,
    TransactionPageOut,
    TransactionUpdate,
)
from app.services.ledger import (
    create_transaction_atomic,
    delete_transaction_atomic,
    update_transaction_atomic,
)
from app.services.snapshot import FX_ONE, MONEY_QUANT, ZERO, get_fx_rate_as_of

router = APIRouter(prefix="/transactions", tags=["transactions"])


# 支持按时间、账户（含转入账户）、一级分类（含子分类）、标签及备注关键词筛选；
# 返回当前筛选集在本位币下的收支合计（排除投资联动流水）。
@router.get("", response_model=TransactionPageOut, operation_id="listTransactions")
async def list_transactions(
    start: datetime | None = Query(default=None),
    end: datetime | None = Query(default=None),
    account_id: uuid.UUID | None = Query(default=None),
    category_id: uuid.UUID | None = Query(default=None),
    tx_type: str | None = Query(default=None),
    tag: str | None = Query(default=None),
    q: str | None = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=50, ge=1, le=200),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TransactionPageOut:
    filters = [Transaction.user_id == current_user.id]
    if start is not None:
        filters.append(Transaction.occurred_at >= start)
    if end is not None:
        filters.append(Transaction.occurred_at <= end)
    if account_id is not None:
        filters.append(
            or_(Transaction.account_id == account_id, Transaction.to_account_id == account_id)
        )
    if category_id is not None:
        child_ids = (
            await db.execute(
                select(Category.id).where(
                    Category.user_id == current_user.id,
                    Category.parent_id == category_id,
                )
            )
        ).scalars().all()
        filters.append(Transaction.category_id.in_([category_id, *child_ids]))
    if tx_type is not None:
        filters.append(Transaction.tx_type == tx_type)
    if tag is not None:
        filters.append(Transaction.tags.any(tag))
    if q is not None and q.strip():
        filters.append(Transaction.note.ilike(f"%{q.strip()}%"))

    total = int((await db.scalar(select(func.count(Transaction.id)).where(*filters))) or 0)
    stmt = (
        select(Transaction)
        .where(*filters)
        .order_by(Transaction.occurred_at.desc(), Transaction.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
    )
    rows = (await db.execute(stmt)).scalars().all()

    base_ccy = current_user.base_currency.upper()
    try:
        tz = ZoneInfo(current_user.timezone)
    except Exception:
        tz = ZoneInfo("Asia/Shanghai")
    today_local = datetime.now(UTC).astimezone(tz).date()
    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    sum_rows = (
        await db.execute(
            select(
                Transaction.tx_type,
                Transaction.currency,
                func.coalesce(func.sum(Transaction.amount), 0),
            )
            .where(
                *filters,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.source != "investment_link",
            )
            .group_by(Transaction.tx_type, Transaction.currency)
        )
    ).all()
    filtered_exp = ZERO
    filtered_inc = ZERO
    for row_tx_type, ccy, sum_amt in sum_rows:
        c = str(ccy).upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, today_local)
        amt_base = (Decimal(sum_amt) * fx_cache[c]).quantize(MONEY_QUANT)
        if row_tx_type == "expense":
            filtered_exp += amt_base
        elif row_tx_type == "income":
            filtered_inc += amt_base
    filtered_exp = filtered_exp.quantize(MONEY_QUANT)
    filtered_inc = filtered_inc.quantize(MONEY_QUANT)
    filtered_net = (filtered_inc - filtered_exp).quantize(MONEY_QUANT)

    raw_tags = (
        await db.execute(
            select(func.unnest(Transaction.tags))
            .where(Transaction.user_id == current_user.id)
            .distinct()
        )
    ).scalars().all()
    available_tags = sorted(
        {str(t).strip() for t in raw_tags if t and str(t).strip()}
    )[:50]

    return TransactionPageOut(
        items=[TransactionOut.model_validate(r) for r in rows],
        total=total,
        page=page,
        page_size=page_size,
        base_currency=base_ccy,
        filtered_expense_base=filtered_exp,
        filtered_income_base=filtered_inc,
        filtered_net_base=filtered_net,
        available_tags=available_tags,
    )


# 按 Idempotency-Key 幂等入账，同事务加锁更新账户余额并回溯同步受影响日快照。
@router.post(
    "",
    response_model=TransactionOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createTransaction",
)
async def create_transaction(
    payload: TransactionCreate,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TransactionOut:
    tx = await create_transaction_atomic(
        db, current_user.id, payload, idempotency_key=idempotency_key
    )
    return TransactionOut.model_validate(tx)


# 原子更新流水并回滚/重放新旧账户余额差异，同步重算相关日期的日快照现金口径。
@router.patch("/{tx_id}", response_model=TransactionOut, operation_id="updateTransaction")
async def update_transaction(
    tx_id: uuid.UUID,
    payload: TransactionUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TransactionOut:
    tx = await update_transaction_atomic(db, current_user.id, tx_id, payload)
    return TransactionOut.model_validate(tx)


@router.delete(
    "/{tx_id}", status_code=status.HTTP_204_NO_CONTENT, operation_id="deleteTransaction"
)
async def delete_transaction(
    tx_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    await delete_transaction_atomic(db, current_user.id, tx_id)
