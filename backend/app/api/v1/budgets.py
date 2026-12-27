"""预算与周期账单接口：月度预算执行进度计算、预算维护及 Cron 周期记账规则管理。"""

import uuid
from datetime import UTC, datetime
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.db.models.ledger import Account, Budget, Category, RecurringRule, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.ledger import (
    BudgetOut,
    BudgetUpsert,
    RecurringRuleCreate,
    RecurringRuleOut,
    RecurringRuleUpdate,
)
from app.services.recurring import compute_next_run_at
from app.services.snapshot import FX_ONE, MONEY_QUANT, ZERO, get_fx_rate_as_of

router = APIRouter(tags=["budgets"])


# 按用户本地时区计算自然月 [月初, 次月初) 对应的 UTC 半开区间，避免跨时区串月。
def _month_bounds(year_month: str, tz_name: str) -> tuple[datetime, datetime]:
    year, month = map(int, year_month.split("-"))
    try:
        tz = ZoneInfo(tz_name)
    except Exception:
        tz = UTC
    start = datetime(year, month, 1, 0, 0, 0, tzinfo=tz)
    if month == 12:
        end = datetime(year + 1, 1, 1, 0, 0, 0, tzinfo=tz)
    else:
        end = datetime(year, month + 1, 1, 0, 0, 0, tzinfo=tz)
    return start.astimezone(UTC), end.astimezone(UTC)


# 汇总月度支出计算预算进度：剔除投资联动流水；一级分类预算自动叠加其子分类支出。
@router.get("/budgets", response_model=list[BudgetOut], operation_id="listBudgets")
async def list_budgets(
    month: str = Query(pattern=r"^\d{4}-\d{2}$"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[BudgetOut]:
    start_utc, end_utc = _month_bounds(month, current_user.timezone)
    budgets = (
        await db.execute(
            select(Budget).where(Budget.user_id == current_user.id, Budget.year_month == month)
        )
    ).scalars().all()

    cat_rows = (
        await db.execute(select(Category).where(Category.user_id == current_user.id))
    ).scalars().all()
    cat_map = {c.id: c for c in cat_rows}
    children_by_parent: dict[uuid.UUID, list[uuid.UUID]] = {}
    for c in cat_rows:
        if c.parent_id:
            children_by_parent.setdefault(c.parent_id, []).append(c.id)

    try:
        tz = ZoneInfo(current_user.timezone)
    except Exception:
        tz = ZoneInfo("Asia/Shanghai")
    today_local = datetime.now(UTC).astimezone(tz).date()
    fx_cache: dict[tuple[str, str], Decimal] = {}

    async def _rate(src_ccy: str, dst_ccy: str) -> Decimal:
        s = src_ccy.upper()
        d = dst_ccy.upper()
        if s == d:
            return FX_ONE
        if (s, d) not in fx_cache:
            fx_cache[(s, d)] = await get_fx_rate_as_of(db, s, d, today_local)
        return fx_cache[(s, d)]

    tx_sums = (
        await db.execute(
            select(
                Transaction.category_id,
                Transaction.currency,
                func.coalesce(func.sum(Transaction.amount), 0),
            )
            .where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type == "expense",
                Transaction.source != "investment_link",
                Transaction.occurred_at >= start_utc,
                Transaction.occurred_at < end_utc,
            )
            .group_by(Transaction.category_id, Transaction.currency)
        )
    ).all()

    output: list[BudgetOut] = []
    for b in budgets:
        target_ccy = (b.currency or current_user.base_currency).upper()
        spent_by_cat: dict[uuid.UUID | None, Decimal] = {}
        total_spent = ZERO
        for cat_id, ccy, total in tx_sums:
            fx = await _rate(str(ccy), target_ccy)
            amt = (Decimal(total) * fx).quantize(MONEY_QUANT)
            spent_by_cat[cat_id] = spent_by_cat.get(cat_id, ZERO) + amt
            total_spent += amt

        if b.category_id is None:
            spent = total_spent
            cat_name = None
        else:
            child_ids = children_by_parent.get(b.category_id, [])
            spent = spent_by_cat.get(b.category_id, ZERO) + sum(
                (spent_by_cat.get(cid, ZERO) for cid in child_ids), ZERO
            )
            cat_name = cat_map[b.category_id].name if b.category_id in cat_map else None

        limit_amt = Decimal(b.amount_limit).quantize(MONEY_QUANT)
        spent_amt = spent.quantize(MONEY_QUANT)
        remaining = (limit_amt - spent_amt).quantize(MONEY_QUANT)
        ratio = (
            (spent_amt / limit_amt).quantize(Decimal("0.0001"))
            if limit_amt > ZERO
            else ZERO
        )
        output.append(
            BudgetOut(
                id=b.id,
                category_id=b.category_id,
                category_name=cat_name,
                year_month=b.year_month,
                amount_limit=limit_amt,
                spent_amount=spent_amt,
                remaining_amount=remaining,
                usage_ratio=ratio,
                currency=target_ccy,
            )
        )
    return output


@router.put("/budgets", response_model=BudgetOut, operation_id="upsertBudget")
async def upsert_budget(
    payload: BudgetUpsert,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> BudgetOut:
    stmt = select(Budget).where(
        Budget.user_id == current_user.id,
        Budget.year_month == payload.year_month,
        Budget.category_id.is_(None)
        if payload.category_id is None
        else Budget.category_id == payload.category_id,
    )
    existing = await db.scalar(stmt)
    limit_amt = payload.amount_limit.quantize(Decimal("0.01"))
    if existing:
        existing.amount_limit = limit_amt
        existing.currency = payload.currency.upper()
        budget = existing
    else:
        budget = Budget(
            user_id=current_user.id,
            category_id=payload.category_id,
            year_month=payload.year_month,
            amount_limit=limit_amt,
            currency=payload.currency.upper(),
        )
        db.add(budget)
    await db.commit()
    await db.refresh(budget)

    all_items = await list_budgets(month=payload.year_month, current_user=current_user, db=db)
    for item in all_items:
        if item.id == budget.id:
            return item
    raise HTTPException(status_code=500, detail="预算保存后读取失败")


@router.delete(
    "/budgets/{budget_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    operation_id="deleteBudget",
)
async def delete_budget(
    budget_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    budget = await db.scalar(
        select(Budget).where(Budget.id == budget_id, Budget.user_id == current_user.id)
    )
    if not budget:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"code": "BUDGET_NOT_FOUND", "message": "预算记录不存在", "details": {}},
        )
    await db.delete(budget)
    await db.commit()


@router.get(
    "/recurring-rules", response_model=list[RecurringRuleOut], operation_id="listRecurringRules"
)
async def list_recurring_rules(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[RecurringRuleOut]:
    rows = (
        await db.execute(
            select(RecurringRule)
            .where(RecurringRule.user_id == current_user.id)
            .order_by(RecurringRule.created_at.desc())
        )
    ).scalars().all()
    return [RecurringRuleOut.model_validate(r) for r in rows]


# 创建周期规则时按用户主时区预计算首次触发时间 next_run_at。
@router.post(
    "/recurring-rules",
    response_model=RecurringRuleOut,
    status_code=status.HTTP_201_CREATED,
    operation_id="createRecurringRule",
)
async def create_recurring_rule(
    payload: RecurringRuleCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> RecurringRuleOut:
    next_run = compute_next_run_at(payload.cron_expr, tz_name=current_user.timezone)
    rule = RecurringRule(
        user_id=current_user.id,
        name=payload.name.strip(),
        tx_type=payload.tx_type,
        account_id=payload.account_id,
        to_account_id=payload.to_account_id,
        category_id=payload.category_id,
        amount=payload.amount.quantize(Decimal("0.01")),
        currency=payload.currency.upper(),
        cron_expr=payload.cron_expr.strip(),
        next_run_at=next_run,
        is_active=payload.is_active,
    )
    db.add(rule)
    await db.commit()
    await db.refresh(rule)
    return RecurringRuleOut.model_validate(rule)


@router.patch(
    "/recurring-rules/{rule_id}",
    response_model=RecurringRuleOut,
    operation_id="updateRecurringRule",
)
async def update_recurring_rule(
    rule_id: uuid.UUID,
    payload: RecurringRuleUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> RecurringRuleOut:
    rule = await db.scalar(
        select(RecurringRule).where(
            RecurringRule.id == rule_id, RecurringRule.user_id == current_user.id
        )
    )
    if not rule:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "code": "RECURRING_RULE_NOT_FOUND",
                "message": "周期账单规则不存在",
                "details": {},
            },
        )
    # 利用 model_fields_set 区分“未传字段”与“显式传入 null 清空转入账户/分类”。
    fields_set = payload.model_fields_set
    if payload.name is not None:
        rule.name = payload.name.strip()
    if payload.tx_type is not None:
        rule.tx_type = payload.tx_type
    if payload.account_id is not None:
        acc = await db.scalar(
            select(Account).where(
                Account.id == payload.account_id, Account.user_id == current_user.id
            )
        )
        if not acc:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail={"code": "ACCOUNT_NOT_FOUND", "message": "账户不存在", "details": {}},
            )
        rule.account_id = acc.id
        if payload.currency is None:
            rule.currency = acc.currency.upper()
    if "to_account_id" in fields_set:
        if payload.to_account_id is not None:
            to_acc = await db.scalar(
                select(Account).where(
                    Account.id == payload.to_account_id, Account.user_id == current_user.id
                )
            )
            if not to_acc:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail={
                    "code": "ACCOUNT_NOT_FOUND",
                    "message": "转入账户不存在",
                    "details": {},
                },
                )
            rule.to_account_id = to_acc.id
        else:
            rule.to_account_id = None
    if "category_id" in fields_set:
        if payload.category_id is not None:
            cat = await db.scalar(
                select(Category).where(
                    Category.id == payload.category_id, Category.user_id == current_user.id
                )
            )
            if not cat:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail={"code": "CATEGORY_NOT_FOUND", "message": "分类不存在", "details": {}},
                )
            rule.category_id = cat.id
        else:
            rule.category_id = None
    # 转账规则禁止关联分类且转出/转入账户必须不同；非转账规则强制清空 to_account_id。
    if rule.tx_type == "transfer":
        rule.category_id = None
        if rule.to_account_id is None or rule.to_account_id == rule.account_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "INVALID_TRANSFER_ACCOUNT",
                    "message": "转账规则必须选择不同的转入账户",
                    "details": {},
                },
            )
    else:
        rule.to_account_id = None
    if payload.amount is not None:
        rule.amount = payload.amount.quantize(Decimal("0.01"))
    if payload.currency is not None:
        rule.currency = payload.currency.upper()
    if payload.cron_expr is not None:
        next_cron = payload.cron_expr.strip()
        if next_cron != rule.cron_expr:
            rule.cron_expr = next_cron
            rule.next_run_at = compute_next_run_at(rule.cron_expr, tz_name=current_user.timezone)
    if payload.is_active is not None:
        rule.is_active = payload.is_active
    await db.commit()
    await db.refresh(rule)
    return RecurringRuleOut.model_validate(rule)


@router.delete(
    "/recurring-rules/{rule_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    operation_id="deleteRecurringRule",
)
async def delete_recurring_rule(
    rule_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    rule = await db.scalar(
        select(RecurringRule).where(
            RecurringRule.id == rule_id, RecurringRule.user_id == current_user.id
        )
    )
    if not rule:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "code": "RECURRING_RULE_NOT_FOUND",
                "message": "周期账单规则不存在",
                "details": {},
            },
        )
    await db.delete(rule)
    await db.commit()
