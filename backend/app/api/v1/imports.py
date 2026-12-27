"""账单导入与快捷记账接口：Webhook 快捷入账及支付宝/微信 CSV 预览去重与批量入账。"""

import uuid
from datetime import UTC, datetime

from fastapi import APIRouter, Depends, File, Header, HTTPException, UploadFile, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, get_shortcut_user
from app.db.models.ledger import Account, Category, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ingestion import (
    CsvImportConfirmRequest,
    CsvImportConfirmResponse,
    CsvImportPreviewResponse,
    ShortcutTransactionRequest,
    ShortcutTransactionResponse,
)
from app.schemas.ledger import TransactionCreate, TransactionOut
from app.services.ai_parser import parse_text_with_ai
from app.services.csv_parser import parse_bill_csv
from app.services.ledger import bulk_import_transactions_atomic, create_transaction_atomic

router = APIRouter(prefix="/transactions", tags=["transactions"])

MAX_CSV_BYTES = 20 * 1024 * 1024  # 单文件上限 20 MiB


# 解析账户标识：优先用 account_id，其次按名称精确/模糊匹配，必要时回退至首个未归档账户。
async def _resolve_account_id(
    db: AsyncSession,
    user_id: uuid.UUID,
    account_id: uuid.UUID | None,
    account_name: str | None,
    *,
    fallback_first: bool = False,
) -> uuid.UUID | None:
    if account_id is not None:
        return account_id
    accounts = list(
        (
            await db.execute(
                select(Account)
                .where(Account.user_id == user_id, Account.is_archived.is_(False))
                .order_by(Account.sort_order.asc(), Account.created_at.asc())
            )
        )
        .scalars()
        .all()
    )
    if account_name and account_name.strip():
        target = account_name.strip().lower()
        for acc in accounts:
            if acc.name.strip().lower() == target:
                return acc.id
        for acc in accounts:
            if target in acc.name.strip().lower() or acc.name.strip().lower() in target:
                return acc.id
    if fallback_first and accounts:
        return accounts[0].id
    return None


async def _resolve_category_id(
    db: AsyncSession,
    user_id: uuid.UUID,
    category_id: uuid.UUID | None,
    category_name: str | None,
    tx_type: str,
) -> uuid.UUID | None:
    if tx_type == "transfer":
        return None
    if category_id is not None:
        return category_id
    if not category_name or not category_name.strip():
        return None
    categories = list(
        (
            await db.execute(
                select(Category).where(
                    Category.user_id == user_id, Category.flow_type == tx_type
                )
            )
        )
        .scalars()
        .all()
    )
    target = category_name.strip().lower()
    for cat in categories:
        if cat.name.strip().lower() == target:
            return cat.id
    for cat in categories:
        if target in cat.name.strip().lower() or cat.name.strip().lower() in target:
            return cat.id
    return None


# 快捷记账 Webhook（使用独立 SHA-256 Token 鉴权），支持结构化直传与 AI 文本解析双模式。
@router.post(
    "/shortcut",
    response_model=ShortcutTransactionResponse,
    status_code=status.HTTP_201_CREATED,
    operation_id="createShortcutTransaction",
)
async def create_shortcut_transaction(
    payload: ShortcutTransactionRequest,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    shortcut_user: User = Depends(get_shortcut_user),
    db: AsyncSession = Depends(get_db),
) -> ShortcutTransactionResponse:
    # 模式 2：传入 raw_text 且未指定金额时走 AI 解析；auto_commit=False 仅返回预览草稿。
    if payload.raw_text and payload.raw_text.strip() and payload.amount is None:
        ai_result = await parse_text_with_ai(
            db, shortcut_user, payload.raw_text.strip(), reference_time=payload.occurred_at
        )
        if not ai_result.drafts:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail={
                    "code": "SHORTCUT_PARSE_EMPTY",
                    "message": "AI 未能从文本中提取出有效交易，请补充金额与描述。",
                    "details": {},
                },
            )
        draft = ai_result.drafts[0]
        if not payload.auto_commit or draft.amount is None:
            return ShortcutTransactionResponse(
                mode="preview",
                transaction=None,
                draft=draft,
                message="已解析记账草稿，请确认后提交入账。",
            )
        resolved_account = await _resolve_account_id(
            db,
            shortcut_user.id,
            draft.account_id,
            draft.account_name,
            fallback_first=True,
        )
        if resolved_account is None:
            return ShortcutTransactionResponse(
                mode="preview",
                transaction=None,
                draft=draft,
                message="未找到可用账户，已返回预览草稿。",
            )
        tx_payload = TransactionCreate(
            tx_type=draft.tx_type,
            account_id=resolved_account,
            to_account_id=draft.to_account_id,
            category_id=draft.category_id,
            amount=draft.amount,
            currency=draft.currency,
            occurred_at=draft.occurred_at,
            note=draft.note or payload.raw_text.strip(),
            tags=list({*draft.tags, *payload.tags, "shortcut"}),
            source="shortcut",
        )
        tx = await create_transaction_atomic(
            db, shortcut_user.id, tx_payload, idempotency_key=idempotency_key
        )
        return ShortcutTransactionResponse(
            mode="committed",
            transaction=TransactionOut.model_validate(tx),
            draft=draft,
            message="快捷记账已自动解析并入账。",
        )

    # 模式 1：结构化字段直传，支持 Idempotency-Key 防重并直接原子入账。
    if payload.amount is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "SHORTCUT_PAYLOAD_INVALID",
                "message": "请提供正数金额 amount，或提供 raw_text 进行 AI 解析。",
                "details": {},
            },
        )
    tx_type = payload.tx_type or "expense"
    resolved_account = await _resolve_account_id(
        db,
        shortcut_user.id,
        payload.account_id,
        payload.account_name,
        fallback_first=True,
    )
    if resolved_account is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "NO_ACTIVE_ACCOUNT",
                "message": "当前账号下没有可用账户，请先在 Web 端创建账户。",
                "details": {},
            },
        )
    resolved_to_account = (
        await _resolve_account_id(
            db,
            shortcut_user.id,
            payload.to_account_id,
            payload.to_account_name,
            fallback_first=False,
        )
        if tx_type == "transfer"
        else None
    )
    resolved_category = await _resolve_category_id(
        db, shortcut_user.id, payload.category_id, payload.category_name, tx_type
    )
    tx_payload = TransactionCreate(
        tx_type=tx_type,
        account_id=resolved_account,
        to_account_id=resolved_to_account,
        category_id=resolved_category,
        amount=payload.amount,
        currency=payload.currency or shortcut_user.base_currency,
        occurred_at=(payload.occurred_at or datetime.now(UTC)),
        note=payload.note,
        tags=list({*payload.tags, "shortcut"}),
        source="shortcut",
    )
    tx = await create_transaction_atomic(
        db, shortcut_user.id, tx_payload, idempotency_key=idempotency_key
    )
    return ShortcutTransactionResponse(
        mode="committed",
        transaction=TransactionOut.model_validate(tx),
        draft=None,
        message="快捷记账已成功入账。",
    )


# 解析支付宝/微信账单 CSV 并执行双重去重检测（数据库历史 hash + 同文件内重复 hash）。
@router.post(
    "/import/preview",
    response_model=CsvImportPreviewResponse,
    operation_id="previewCsvImport",
)
async def preview_csv_import(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CsvImportPreviewResponse:
    raw_bytes = await file.read()
    if not raw_bytes or len(raw_bytes) > MAX_CSV_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "INVALID_CSV_SIZE",
                "message": "CSV 文件为空或超过 20MB 限制。",
                "details": {},
            },
        )

    accounts = list(
        (
            await db.execute(
                select(Account)
                .where(Account.user_id == current_user.id, Account.is_archived.is_(False))
                .order_by(Account.sort_order.asc())
            )
        )
        .scalars()
        .all()
    )
    categories = list(
        (await db.execute(select(Category).where(Category.user_id == current_user.id)))
        .scalars()
        .all()
    )

    parsed = parse_bill_csv(
        raw_bytes,
        tz_name=current_user.timezone,
        accounts=accounts,
        categories=categories,
    )

    hashes = [item.dedup_hash for item in parsed.items]
    existing_hashes: set[str] = set()
    if hashes:
        existing_hashes = set(
            (
                await db.execute(
                    select(Transaction.dedup_hash).where(
                        Transaction.user_id == current_user.id,
                        Transaction.dedup_hash.in_(hashes),
                    )
                )
            )
            .scalars()
            .all()
        )

    seen_in_file: set[str] = set()
    duplicate_count = 0
    for item in parsed.items:
        if item.dedup_hash in existing_hashes or item.dedup_hash in seen_in_file:
            item.is_duplicate = True
            duplicate_count += 1
        seen_in_file.add(item.dedup_hash)

    return CsvImportPreviewResponse(
        provider=parsed.provider,
        encoding=parsed.encoding,
        total_rows=parsed.total_rows,
        parsed_count=len(parsed.items),
        skipped_count=parsed.skipped_count,
        duplicate_count=duplicate_count,
        skipped_reasons=parsed.skipped_reasons,
        items=parsed.items,
    )


# 按用户确认结果批量原子入账，跳过已存在 dedup_hash 的重复流水。
@router.post(
    "/import/confirm",
    response_model=CsvImportConfirmResponse,
    status_code=status.HTTP_201_CREATED,
    operation_id="confirmCsvImport",
)
async def confirm_csv_import(
    payload: CsvImportConfirmRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CsvImportConfirmResponse:
    batch = [
        (
            TransactionCreate(
                tx_type=item.tx_type,
                account_id=item.account_id,
                to_account_id=item.to_account_id,
                category_id=item.category_id,
                amount=item.amount,
                currency=item.currency,
                occurred_at=item.occurred_at,
                note=item.note,
                tags=item.tags,
                source=item.source,
            ),
            item.dedup_hash,
        )
        for item in payload.items
    ]
    tx_ids, skipped_dups = await bulk_import_transactions_atomic(db, current_user.id, batch)
    return CsvImportConfirmResponse(
        imported_count=len(tx_ids),
        skipped_duplicate_count=skipped_dups,
        transaction_ids=tx_ids,
    )
