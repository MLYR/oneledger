import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Header, Query, status
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Transaction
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

router = APIRouter(prefix="/transactions", tags=["transactions"])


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
        filters.append(Transaction.category_id == category_id)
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
    return TransactionPageOut(
        items=[TransactionOut.model_validate(r) for r in rows],
        total=total,
        page=page,
        page_size=page_size,
    )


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
