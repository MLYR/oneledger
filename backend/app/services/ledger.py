"""日常收支与转账核心账本服务：分类初始化、行锁原子记账、跨币种转账、幂等写入与对账。"""

import uuid
from decimal import Decimal

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.models.ledger import Account, Category, Transaction
from app.schemas.ledger import TransactionCreate, TransactionUpdate

DEFAULT_CATEGORIES: list[tuple[str, str, str, list[str]]] = [
    ("expense", "餐饮美食", "fork-spoon", ["早餐", "正餐", "咖啡饮品", "买菜生鲜"]),
    ("expense", "交通出行", "subway", ["公交地铁", "打车", "加油停车", "机票火车"]),
    ("expense", "购物消费", "shopping", ["日用百货", "服饰鞋包", "数码家电"]),
    ("expense", "居住物业", "home", ["房租房贷", "水电燃气", "宽带话费"]),
    ("expense", "休闲娱乐", "game-ps", ["影音会员", "旅游度假", "聚会运动"]),
    ("expense", "医疗健康", "hospital", ["门诊药品", "体检保险"]),
    ("expense", "学习办公", "book-open", ["书籍课程", "软件订阅"]),
    ("expense", "人情往来", "gift", ["红包礼金", "请客送礼"]),
    ("income", "工资薪金", "wallet", ["基本工资", "绩效奖金"]),
    ("income", "副业收入", "briefcase", ["外包咨询", "内容创作"]),
    ("income", "投资收益", "chart-line", ["股票分红", "基金派息", "利息收入"]),
    ("income", "其他收入", "coins", ["报销退款", "礼金红包"]),
]

# 二级分类专属方向 C 图标映射（覆盖全部默认二级与实库常见自定义细分项）。
DEFAULT_CHILD_CATEGORY_ICONS: dict[str, str] = {
    "早餐": "breakfast",
    "正餐": "dining",
    "吃饭": "dining",
    "咖啡饮品": "coffee",
    "饮品": "coffee",
    "买菜生鲜": "groceries",
    "水果": "fruit",
    "聚餐": "feast",
    "公交地铁": "bus",
    "打车": "car",
    "加油停车": "fuel",
    "机票火车": "plane",
    "日用百货": "daily",
    "服饰鞋包": "shirt",
    "数码家电": "smartphone",
    "烟": "smoke",
    "零食": "snack",
    "房租房贷": "rent",
    "水电燃气": "utilities",
    "宽带话费": "telecom",
    "理发": "haircut",
    "影音会员": "media",
    "旅游度假": "travel",
    "聚会运动": "sport",
    "游戏": "esports",
    "门诊药品": "medicine",
    "体检保险": "insurance",
    "书籍课程": "course",
    "软件订阅": "software",
    "红包礼金": "red-packet",
    "请客送礼": "treat",
    "基本工资": "salary",
    "绩效奖金": "bonus",
    "外包咨询": "freelance",
    "内容创作": "creator",
    "股票分红": "dividend",
    "基金派息": "fund-yield",
    "利息收入": "interest",
    "报销退款": "refund",
    "礼金红包": "red-packet",
}


def compute_balance_deltas(
    tx_type: str,
    amount: Decimal,
    to_amount: Decimal | None = None,
) -> tuple[Decimal, Decimal]:
    """按精确 Decimal 口径计算 (转出账户变动额, 转入账户变动额)。"""
    amt = Decimal(amount).quantize(Decimal("0.01"))
    if tx_type == "expense":
        return -amt, Decimal("0.00")
    if tx_type == "income":
        return amt, Decimal("0.00")
    if tx_type == "transfer":
        target_amt = Decimal(to_amount if to_amount is not None else amt).quantize(Decimal("0.01"))
        return -amt, target_amt
    raise ValueError(f"Unsupported tx_type: {tx_type}")


async def seed_default_categories(db: AsyncSession, user_id: uuid.UUID) -> None:
    """首次初始化用户默认两级收支分类；若已存在任意分类则跳过。"""
    existing = await db.scalar(select(Category.id).where(Category.user_id == user_id).limit(1))
    if existing is not None:
        return
    for idx, (flow_type, name, icon, children) in enumerate(DEFAULT_CATEGORIES):
        parent = Category(
            user_id=user_id,
            name=name,
            flow_type=flow_type,
            icon=icon,
            sort_order=idx * 10,
        )
        db.add(parent)
        await db.flush()
        for child_idx, child_name in enumerate(children):
            db.add(
                Category(
                    user_id=user_id,
                    parent_id=parent.id,
                    name=child_name,
                    flow_type=flow_type,
                    icon=DEFAULT_CHILD_CATEGORY_ICONS.get(child_name, icon),
                    sort_order=child_idx,
                )
            )


async def seed_missing_default_categories(db: AsyncSession, user_id: uuid.UUID) -> int:
    """幂等补齐缺失的内置两级分类，不删除或覆盖用户自定义分类。"""
    rows = (
        await db.execute(select(Category).where(Category.user_id == user_id))
    ).scalars().all()
    root_map: dict[tuple[str, str], Category] = {}
    existing_children: set[tuple[uuid.UUID, str]] = set()
    for row in rows:
        if row.parent_id is None:
            root_map[(row.flow_type, row.name)] = row
        else:
            existing_children.add((row.parent_id, row.name))

    inserted = 0
    for idx, (flow_type, name, icon, children) in enumerate(DEFAULT_CATEGORIES):
        parent = root_map.get((flow_type, name))
        if parent is None:
            parent = Category(
                user_id=user_id,
                name=name,
                flow_type=flow_type,
                icon=icon,
                sort_order=idx * 10,
            )
            db.add(parent)
            await db.flush()
            root_map[(flow_type, name)] = parent
            inserted += 1
        for child_idx, child_name in enumerate(children):
            if (parent.id, child_name) in existing_children:
                continue
            db.add(
                Category(
                    user_id=user_id,
                    parent_id=parent.id,
                    name=child_name,
                    flow_type=flow_type,
                    icon=DEFAULT_CHILD_CATEGORY_ICONS.get(child_name, icon),
                    sort_order=child_idx,
                )
            )
            existing_children.add((parent.id, child_name))
            inserted += 1

    if inserted > 0:
        await db.flush()
    return inserted


async def _lock_accounts(
    db: AsyncSession, user_id: uuid.UUID, account_ids: list[uuid.UUID]
) -> dict[uuid.UUID, Account]:
    # 去重后按 ID 升序执行 SELECT ... FOR UPDATE，避免跨账户并发转账/改删产生死锁。
    unique_ids = sorted(set(account_ids))
    result = await db.execute(
        select(Account)
        .where(Account.user_id == user_id, Account.id.in_(unique_ids))
        .order_by(Account.id)
        .with_for_update()
    )
    accounts = {acc.id: acc for acc in result.scalars().all()}
    if len(accounts) != len(unique_ids):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "ACCOUNT_NOT_FOUND", "message": "关联账户不存在", "details": {}},
        )
    return accounts


def _validate_transfer_fields(
    tx_type: str, account_id: uuid.UUID, to_account_id: uuid.UUID | None
) -> None:
    if tx_type == "transfer":
        if not to_account_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "MISSING_TO_ACCOUNT",
                    "message": "转账必须指定转入账户",
                    "details": {},
                },
            )
        if to_account_id == account_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "SAME_ACCOUNT_TRANSFER",
                    "message": "转出与转入账户不能相同",
                    "details": {},
                },
            )


async def create_transaction_atomic(
    db: AsyncSession,
    user_id: uuid.UUID,
    payload: TransactionCreate,
    idempotency_key: str | None = None,
    dedup_hash: str | None = None,
) -> Transaction:
    # 幂等控制：同一用户携带相同 Idempotency-Key 重试时直接返回既有流水，防移动端离线重发重复入账。
    if idempotency_key:
        existing = await db.scalar(
            select(Transaction).where(
                Transaction.user_id == user_id,
                Transaction.idempotency_key == idempotency_key,
            )
        )
        if existing is not None:
            return existing

    _validate_transfer_fields(payload.tx_type, payload.account_id, payload.to_account_id)
    ids = [payload.account_id] + ([payload.to_account_id] if payload.to_account_id else [])
    accounts = await _lock_accounts(db, user_id, ids)
    src_acc = accounts[payload.account_id]
    dst_acc = accounts[payload.to_account_id] if payload.to_account_id else None

    to_amount = payload.to_amount
    fx_rate = payload.fx_rate_used
    # 跨币种转账：同币种强制 1:1；异币种按给定汇率或转入金额互推，均缺失则拒绝入账。
    if payload.tx_type == "transfer" and dst_acc is not None:
        if dst_acc.currency == src_acc.currency:
            to_amount = payload.amount
            fx_rate = Decimal("1")
        elif to_amount is None and fx_rate is not None:
            to_amount = (payload.amount * fx_rate).quantize(Decimal("0.01"))
        elif to_amount is not None and fx_rate is None:
            fx_rate = (to_amount / payload.amount).quantize(Decimal("0.00000001"))
        elif to_amount is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "CROSS_CURRENCY_AMOUNT_REQUIRED",
                    "message": "跨币种转账必须提供转入金额或汇率",
                    "details": {},
                },
            )

    src_delta, dst_delta = compute_balance_deltas(payload.tx_type, payload.amount, to_amount)
    src_acc.current_balance = (src_acc.current_balance + src_delta).quantize(Decimal("0.01"))
    if dst_acc is not None:
        dst_acc.current_balance = (dst_acc.current_balance + dst_delta).quantize(Decimal("0.01"))

    tx = Transaction(
        user_id=user_id,
        tx_type=payload.tx_type,
        account_id=payload.account_id,
        to_account_id=payload.to_account_id if payload.tx_type == "transfer" else None,
        category_id=payload.category_id if payload.tx_type != "transfer" else None,
        amount=payload.amount.quantize(Decimal("0.01")),
        currency=(payload.currency or src_acc.currency).upper(),
        to_amount=to_amount.quantize(Decimal("0.01")) if to_amount is not None else None,
        fx_rate_used=fx_rate,
        occurred_at=payload.occurred_at,
        note=payload.note,
        tags=payload.tags,
        source=payload.source,
        dedup_hash=dedup_hash,
        idempotency_key=idempotency_key,
    )
    # 同一事务内先落流水再回溯同步 [occurred_at .. today_local] 日快照现金/负债/净资产/日支出，
    # 不改动投资盈亏与历史 tzzb_import 快照。
    db.add(tx)
    await db.flush()
    from app.services.snapshot import sync_daily_snapshots_cash_from_date

    await sync_daily_snapshots_cash_from_date(db, user_id, tx.occurred_at)
    await db.commit()
    await db.refresh(tx)
    return tx


async def update_transaction_atomic(
    db: AsyncSession,
    user_id: uuid.UUID,
    tx_id: uuid.UUID,
    payload: TransactionUpdate,
) -> Transaction:
    tx = await db.scalar(
        select(Transaction).where(Transaction.id == tx_id, Transaction.user_id == user_id)
    )
    if not tx:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "TRANSACTION_NOT_FOUND", "message": "流水记录不存在", "details": {}},
        )

    old_occurred_at = tx.occurred_at
    new_type = payload.tx_type or tx.tx_type
    new_acc_id = payload.account_id or tx.account_id
    new_to_id = payload.to_account_id if payload.to_account_id is not None else tx.to_account_id
    if new_type != "transfer":
        new_to_id = None
    _validate_transfer_fields(new_type, new_acc_id, new_to_id)

    lock_ids = [tx.account_id, new_acc_id]
    if tx.to_account_id:
        lock_ids.append(tx.to_account_id)
    if new_to_id:
        lock_ids.append(new_to_id)
    accounts = await _lock_accounts(db, user_id, lock_ids)

    # 锁定新旧涉及的全部账户，先冲正旧流水对原账户余额的影响。
    old_src_d, old_dst_d = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
    accounts[tx.account_id].current_balance = (
        accounts[tx.account_id].current_balance - old_src_d
    ).quantize(Decimal("0.01"))
    if tx.to_account_id:
        accounts[tx.to_account_id].current_balance = (
            accounts[tx.to_account_id].current_balance - old_dst_d
        ).quantize(Decimal("0.01"))

    # 应用修改后的交易类型、账户与金额变动（同币种转账自动对齐转入额）。
    new_amount = (payload.amount if payload.amount is not None else tx.amount).quantize(
        Decimal("0.01")
    )
    new_to_amount = payload.to_amount if payload.to_amount is not None else tx.to_amount
    if (
        new_type == "transfer"
        and new_to_id
        and accounts[new_acc_id].currency == accounts[new_to_id].currency
    ):
        new_to_amount = new_amount

    new_src_d, new_dst_d = compute_balance_deltas(new_type, new_amount, new_to_amount)
    accounts[new_acc_id].current_balance = (
        accounts[new_acc_id].current_balance + new_src_d
    ).quantize(Decimal("0.01"))
    if new_to_id:
        accounts[new_to_id].current_balance = (
            accounts[new_to_id].current_balance + new_dst_d
        ).quantize(Decimal("0.01"))

    tx.tx_type = new_type
    tx.account_id = new_acc_id
    tx.to_account_id = new_to_id
    tx.amount = new_amount
    tx.currency = accounts[new_acc_id].currency
    tx.to_amount = new_to_amount.quantize(Decimal("0.01")) if new_to_amount is not None else None
    if payload.fx_rate_used is not None:
        tx.fx_rate_used = payload.fx_rate_used
    if payload.category_id is not None:
        tx.category_id = payload.category_id if new_type != "transfer" else None
    if payload.occurred_at is not None:
        tx.occurred_at = payload.occurred_at
    if payload.note is not None:
        tx.note = payload.note
    if payload.tags is not None:
        tx.tags = payload.tags

    # 若修改了发生时间，需从新旧日期较早者起同步回溯受影响区间的日快照。
    await db.flush()
    from app.services.snapshot import sync_daily_snapshots_cash_from_date

    await sync_daily_snapshots_cash_from_date(db, user_id, min(old_occurred_at, tx.occurred_at))
    await db.commit()
    await db.refresh(tx)
    return tx


async def delete_transaction_atomic(
    db: AsyncSession, user_id: uuid.UUID, tx_id: uuid.UUID
) -> None:
    tx = await db.scalar(
        select(Transaction).where(Transaction.id == tx_id, Transaction.user_id == user_id)
    )
    if not tx:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "TRANSACTION_NOT_FOUND", "message": "流水记录不存在", "details": {}},
        )
    # 行锁冲正原流水余额变动后删除记录，并同步回溯受影响区间的日快照。
    lock_ids = [tx.account_id] + ([tx.to_account_id] if tx.to_account_id else [])
    accounts = await _lock_accounts(db, user_id, lock_ids)
    old_src_d, old_dst_d = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
    accounts[tx.account_id].current_balance = (
        accounts[tx.account_id].current_balance - old_src_d
    ).quantize(Decimal("0.01"))
    if tx.to_account_id:
        accounts[tx.to_account_id].current_balance = (
            accounts[tx.to_account_id].current_balance - old_dst_d
        ).quantize(Decimal("0.01"))
    old_occurred_at = tx.occurred_at
    await db.delete(tx)
    await db.flush()
    from app.services.snapshot import sync_daily_snapshots_cash_from_date

    await sync_daily_snapshots_cash_from_date(db, user_id, old_occurred_at)
    await db.commit()


async def reconcile_account(
    db: AsyncSession, user_id: uuid.UUID, account_id: uuid.UUID, auto_fix: bool = False
) -> tuple[Decimal, Decimal, bool]:
    """从 initial_balance 重放该账户全部流出/转入流水，校验并可选修正 current_balance。"""
    accounts = await _lock_accounts(db, user_id, [account_id])
    acc = accounts[account_id]
    txs_out = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user_id, Transaction.account_id == account_id
            )
        )
    ).scalars().all()
    txs_in = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == user_id, Transaction.to_account_id == account_id
            )
        )
    ).scalars().all()

    computed = Decimal(acc.initial_balance)
    for tx in txs_out:
        src_delta, _ = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
        computed += src_delta
    for tx in txs_in:
        _, dst_delta = compute_balance_deltas(tx.tx_type, tx.amount, tx.to_amount)
        computed += dst_delta
    computed = computed.quantize(Decimal("0.01"))
    recorded = Decimal(acc.current_balance).quantize(Decimal("0.01"))
    fixed = False
    if auto_fix and computed != recorded:
        acc.current_balance = computed
        await db.commit()
        fixed = True
    return recorded, computed, fixed


async def bulk_import_transactions_atomic(
    db: AsyncSession,
    user_id: uuid.UUID,
    items: list[tuple[TransactionCreate, str]],
) -> tuple[list[uuid.UUID], int]:
    """原子批量导入去重后的流水，同步维护涉及账户余额与受影响日快照。"""
    # 同时过滤数据库历史 dedup_hash 与当前批次内部重复指纹。
    hashes = [h for _, h in items]
    existing_hashes = set(
        (
            await db.execute(
                select(Transaction.dedup_hash).where(
                    Transaction.user_id == user_id,
                    Transaction.dedup_hash.in_(hashes),
                )
            )
        )
        .scalars()
        .all()
    )

    to_insert: list[tuple[TransactionCreate, str]] = []
    seen_in_batch: set[str] = set()
    skipped_duplicates = 0
    for payload, d_hash in items:
        if d_hash in existing_hashes or d_hash in seen_in_batch:
            skipped_duplicates += 1
            continue
        _validate_transfer_fields(payload.tx_type, payload.account_id, payload.to_account_id)
        seen_in_batch.add(d_hash)
        to_insert.append((payload, d_hash))

    if not to_insert:
        return [], skipped_duplicates

    account_ids: list[uuid.UUID] = []
    for payload, _ in to_insert:
        account_ids.append(payload.account_id)
        if payload.to_account_id:
            account_ids.append(payload.to_account_id)
    accounts = await _lock_accounts(db, user_id, account_ids)

    created_txs: list[Transaction] = []
    for payload, d_hash in to_insert:
        src_acc = accounts[payload.account_id]
        dst_acc = accounts[payload.to_account_id] if payload.to_account_id else None
        to_amount = payload.amount if payload.tx_type == "transfer" else None
        fx_rate = Decimal("1") if payload.tx_type == "transfer" else None
        src_delta, dst_delta = compute_balance_deltas(payload.tx_type, payload.amount, to_amount)
        src_acc.current_balance = (src_acc.current_balance + src_delta).quantize(Decimal("0.01"))
        if dst_acc is not None:
            dst_acc.current_balance = (dst_acc.current_balance + dst_delta).quantize(
                Decimal("0.01")
            )
        tx = Transaction(
            user_id=user_id,
            tx_type=payload.tx_type,
            account_id=payload.account_id,
            to_account_id=payload.to_account_id if payload.tx_type == "transfer" else None,
            category_id=payload.category_id if payload.tx_type != "transfer" else None,
            amount=payload.amount.quantize(Decimal("0.01")),
            currency=(payload.currency or src_acc.currency).upper(),
            to_amount=to_amount.quantize(Decimal("0.01")) if to_amount is not None else None,
            fx_rate_used=fx_rate,
            occurred_at=payload.occurred_at,
            note=payload.note,
            tags=payload.tags,
            source=payload.source,
            dedup_hash=d_hash,
        )
        db.add(tx)
        created_txs.append(tx)

    await db.flush()
    from app.services.snapshot import sync_daily_snapshots_cash_from_date

    await sync_daily_snapshots_cash_from_date(
        db, user_id, min(t.occurred_at for t in created_txs)
    )
    await db.commit()
    return [tx.id for tx in created_txs], skipped_duplicates
