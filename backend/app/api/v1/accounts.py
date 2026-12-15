import uuid
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Account
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import (
    AccountCreate,
    AccountOut,
    AccountReconcileResponse,
    AccountUpdate,
)
from app.services.ledger import reconcile_account

router = APIRouter(prefix="/accounts", tags=["accounts"])


@router.get("", response_model=list[AccountOut], operation_id="listAccounts")
async def list_accounts(
    include_archived: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[AccountOut]:
    stmt = select(Account).where(Account.user_id == current_user.id)
    if not include_archived:
        stmt = stmt.where(Account.is_archived.is_(False))
    stmt = stmt.order_by(Account.sort_order.asc(), Account.created_at.asc())
    rows = (await db.execute(stmt)).scalars().all()
    return [AccountOut.model_validate(r) for r in rows]


@router.post(
    "",
    response_model=AccountOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createAccount",
)
async def create_account(
    payload: AccountCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountOut:
    init_bal = payload.initial_balance.quantize(Decimal("0.01"))
    acc = Account(
        user_id=current_user.id,
        name=payload.name.strip(),
        account_type=payload.account_type,
        currency=payload.currency.upper(),
        initial_balance=init_bal,
        current_balance=init_bal,
        credit_limit=payload.credit_limit.quantize(Decimal("0.01"))
        if payload.credit_limit is not None
        else None,
        sort_order=payload.sort_order,
    )
    db.add(acc)
    await db.commit()
    await db.refresh(acc)
    return AccountOut.model_validate(acc)


@router.patch("/{account_id}", response_model=AccountOut, operation_id="updateAccount")
async def update_account(
    account_id: uuid.UUID,
    payload: AccountUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountOut:
    acc = await db.scalar(
        select(Account)
        .where(Account.id == account_id, Account.user_id == current_user.id)
        .with_for_update()
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    if payload.name is not None:
        acc.name = payload.name.strip()
    if payload.credit_limit is not None:
        acc.credit_limit = payload.credit_limit.quantize(Decimal("0.01"))
    if payload.is_archived is not None:
        acc.is_archived = payload.is_archived
    if payload.sort_order is not None:
        acc.sort_order = payload.sort_order
    if payload.calibrated_balance is not None:
        target = payload.calibrated_balance.quantize(Decimal("0.01"))
        delta = target - Decimal(acc.current_balance)
        acc.initial_balance = (Decimal(acc.initial_balance) + delta).quantize(Decimal("0.01"))
        acc.current_balance = target
    await db.commit()
    await db.refresh(acc)
    return AccountOut.model_validate(acc)


@router.delete(
    "/{account_id}", status_code=status.HTTP_204_NO_CONTENT, operation_id="archiveAccount"
)
async def archive_account(
    account_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    acc = await db.scalar(
        select(Account).where(Account.id == account_id, Account.user_id == current_user.id)
    )
    if not acc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
        )
    acc.is_archived = True
    await db.commit()


@router.post(
    "/{account_id}/reconcile",
    response_model=AccountReconcileResponse,
    operation_id="reconcileAccount",
)
async def reconcile_account_endpoint(
    account_id: uuid.UUID,
    auto_fix: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AccountReconcileResponse:
    recorded, computed, fixed = await reconcile_account(
        db, current_user.id, account_id, auto_fix=auto_fix
    )
    diff = (computed - recorded).quantize(Decimal("0.01"))
    return AccountReconcileResponse(
        account_id=account_id,
        recorded_balance=recorded,
        computed_balance=computed,
        diff=diff,
        is_balanced=diff == Decimal("0.00"),
        fixed=fixed,
    )
