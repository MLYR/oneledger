"""今日脉冲看板辅助服务：预算使用率计算、当月收支汇总、账户快照、近期流水与即将到期规则。"""

from collections.abc import Awaitable, Callable
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.v1.budgets import _month_bounds
from app.db.models.ledger import Account, Budget, Category, RecurringRule, Transaction
from app.db.models.user import User
from app.schemas.dashboard import (
    AccountSnapshotItem,
    MonthPulseSummary,
    RecentTxItem,
    UpcomingRecurringItem,
)
from app.schemas.ledger import BudgetOut
from app.services.analytics import ONE_HUNDRED, PCT_QUANT
from app.services.snapshot import MONEY_QUANT, ZERO


def compute_budget_list(
    *,
    budgets_rows: list[Budget],
    total_expense: Decimal,
    spent_by_cat: dict[Any, Decimal],
    cat_map: dict[Any, Category],
    children_by_parent: dict[Any, list[Any]],
) -> tuple[list[BudgetOut], int]:
    """计算预算执行列表与预警数（使用率 >= 85% 计入预警；父分类预算汇总全部子分类支出）。"""
    budgets_out: list[BudgetOut] = []
    over_count = 0
    for b in budgets_rows:
        if b.category_id is None:
            spent = total_expense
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
        ratio = (spent_amt / limit_amt).quantize(Decimal("0.0001")) if limit_amt > ZERO else ZERO
        if ratio >= Decimal("0.85"):
            over_count += 1
        budgets_out.append(
            BudgetOut(
                id=b.id,
                category_id=b.category_id,
                category_name=cat_name,
                year_month=b.year_month,
                amount_limit=limit_amt,
                spent_amount=spent_amt,
                remaining_amount=remaining,
                usage_ratio=ratio,
                currency=b.currency,
            )
        )
    return budgets_out, over_count


async def build_today_pulse_extras(
    db: AsyncSession,
    *,
    current_user: User,
    today_local: date,
    now_utc: datetime,
    accounts: list[Account],
    pos_items: list[Any],
    recent_snaps: list[Any],
    today_live_pnl: Decimal | None,
    cat_rows: list[Category],
    rate_fn: Callable[[str], Awaitable[Decimal]],
    futures_equity_by_acc: dict[Any, Decimal] | None = None,
) -> tuple[
    MonthPulseSummary,
    list[AccountSnapshotItem],
    list[RecentTxItem],
    list[UpcomingRecurringItem],
    int,
]:
    month_str = today_local.strftime("%Y-%m")
    month_start_d = today_local.replace(day=1)
    m_start_utc, m_end_utc = _month_bounds(month_str, current_user.timezone)

    cat_obj_map = {c.id: c for c in cat_rows}
    children_by_parent: dict[Any, list[Any]] = {}
    for c in cat_rows:
        if c.parent_id:
            children_by_parent.setdefault(c.parent_id, []).append(c.id)
    acc_map = {a.id: a for a in accounts}

    # 当月投资盈亏累加：若今日快照尚未 settled 且已有实时盈亏，以实时盈亏替换防双计。
    month_invest_pnl = ZERO
    today_snap_settled = False
    for s in recent_snaps:
        if s.snapshot_date < month_start_d:
            continue
        bd = s.breakdown if isinstance(s.breakdown, dict) else {}
        is_today_settled = (
            s.snapshot_date == today_local and bd.get("settlement_status") == "settled"
        )
        if is_today_settled:
            today_snap_settled = True
        if s.snapshot_date == today_local and today_live_pnl is not None and not is_today_settled:
            continue
        month_invest_pnl += Decimal(s.daily_pnl)
    if today_live_pnl is not None and not today_snap_settled:
        month_invest_pnl += Decimal(today_live_pnl)

    m_txs = (
        await db.execute(
            select(Transaction).where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.occurred_at >= m_start_utc,
                Transaction.occurred_at < m_end_utc,
            )
        )
    ).scalars().all()

    # 统计当月日常收支，排除 investment_link 投资联动流水以免虚增消费与收入。
    month_exp = ZERO
    month_inc = ZERO
    spent_by_cat: dict[Any, Decimal] = {}
    for tx in m_txs:
        if tx.source == "investment_link":
            continue
        fx = await rate_fn(tx.currency)
        amt = (Decimal(tx.amount) * fx).quantize(MONEY_QUANT)
        if tx.tx_type == "expense":
            month_exp += amt
            spent_by_cat[tx.category_id] = spent_by_cat.get(tx.category_id, ZERO) + amt
        else:
            month_inc += amt

    month_net = (month_inc - month_exp).quantize(MONEY_QUANT)
    saving_rate = (
        ((month_net / month_inc) * ONE_HUNDRED).quantize(PCT_QUANT) if month_inc > ZERO else None
    )

    budgets_rows = (
        await db.execute(
            select(Budget).where(Budget.user_id == current_user.id, Budget.year_month == month_str)
        )
    ).scalars().all()
    budgets_out, over_budget_count = compute_budget_list(
        budgets_rows=list(budgets_rows),
        total_expense=month_exp,
        spent_by_cat=spent_by_cat,
        cat_map=cat_obj_map,
        children_by_parent=children_by_parent,
    )
    total_budget = next((b for b in budgets_out if b.category_id is None), None)
    budget_limit: Decimal | None = None
    budget_ratio: Decimal | None = None
    if total_budget is not None:
        budget_limit = Decimal(total_budget.amount_limit)
        budget_ratio = Decimal(total_budget.usage_ratio)
    elif budgets_out:
        budget_limit = sum((Decimal(b.amount_limit) for b in budgets_out), ZERO).quantize(
            MONEY_QUANT
        )
        budget_ratio = (
            (month_exp / budget_limit).quantize(Decimal("0.0001")) if budget_limit > ZERO else None
        )

    month_pulse = MonthPulseSummary(
        month=month_str,
        month_invest_pnl=month_invest_pnl.quantize(MONEY_QUANT),
        month_expense=month_exp.quantize(MONEY_QUANT),
        month_income=month_inc.quantize(MONEY_QUANT),
        month_net_cashflow=month_net,
        month_saving_rate_pct=saving_rate,
        month_budget_limit=budget_limit,
        month_budget_used=month_exp.quantize(MONEY_QUANT),
        month_budget_ratio=budget_ratio,
    )

    # 账户总资产视图：持仓市值优先采用已结算口径 settled_market_value_base，并叠加合约权益。
    invest_by_acc: dict[Any, Decimal] = {}
    for item in pos_items:
        settled_mv = getattr(item, "settled_market_value_base", None)
        mv_val = Decimal(settled_mv if settled_mv is not None else item.market_value_base)
        invest_by_acc[item.account_id] = invest_by_acc.get(item.account_id, ZERO) + mv_val
    for aid, eq_val in (futures_equity_by_acc or {}).items():
        if eq_val > ZERO:
            invest_by_acc[aid] = invest_by_acc.get(aid, ZERO) + eq_val
    acc_snapshots: list[AccountSnapshotItem] = []
    for acc in accounts:
        fx = await rate_fn(acc.currency)
        cash_b = (Decimal(acc.current_balance) * fx).quantize(MONEY_QUANT)
        inv_b = invest_by_acc.get(acc.id, ZERO).quantize(MONEY_QUANT)
        acc_snapshots.append(
            AccountSnapshotItem(
                id=acc.id,
                name=acc.name,
                account_type=acc.account_type,
                currency=acc.currency,
                cash_balance_base=cash_b,
                invest_value_base=inv_b,
                total_value_base=(cash_b + inv_b).quantize(MONEY_QUANT),
            )
        )
    acc_snapshots.sort(key=lambda a: abs(Decimal(a.total_value_base)), reverse=True)

    recent_rows = (
        await db.execute(
            select(Transaction)
            .where(
                Transaction.user_id == current_user.id,
                Transaction.tx_type.in_(("expense", "income")),
                Transaction.source != "investment_link",
            )
            .order_by(Transaction.occurred_at.desc())
            .limit(10)
        )
    ).scalars().all()
    recent_txs: list[RecentTxItem] = []
    for tx in recent_rows:
        fx = await rate_fn(tx.currency)
        amt_b = (Decimal(tx.amount) * fx).quantize(MONEY_QUANT)
        cat = cat_obj_map.get(tx.category_id) if tx.category_id else None
        recent_txs.append(
            RecentTxItem(
                id=tx.id,
                tx_type=tx.tx_type,
                account_id=tx.account_id,
                to_account_id=tx.to_account_id,
                category_id=tx.category_id,
                account_name=acc_map[tx.account_id].name if tx.account_id in acc_map else "账户",
                category_name=cat.name if cat else None,
                category_icon=cat.icon if cat else None,
                amount=Decimal(tx.amount).quantize(MONEY_QUANT),
                currency=tx.currency,
                amount_base=amt_b,
                occurred_at=tx.occurred_at,
                note=tx.note,
                source=tx.source,
            )
        )

    # 仅展示未来 7 天内待触发的前 5 条启用的周期记账规则。
    horizon = now_utc + timedelta(days=7)
    rec_rows = (
        await db.execute(
            select(RecurringRule)
            .where(
                RecurringRule.user_id == current_user.id,
                RecurringRule.is_active.is_(True),
                RecurringRule.next_run_at <= horizon,
            )
            .order_by(RecurringRule.next_run_at.asc())
            .limit(5)
        )
    ).scalars().all()
    upcoming = [
        UpcomingRecurringItem(
            id=r.id,
            name=r.name,
            tx_type=r.tx_type,
            amount=Decimal(r.amount).quantize(MONEY_QUANT),
            currency=r.currency,
            next_run_at=r.next_run_at,
        )
        for r in rec_rows
    ]

    return month_pulse, acc_snapshots, recent_txs, upcoming, over_budget_count
