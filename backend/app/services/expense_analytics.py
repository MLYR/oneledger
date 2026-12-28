"""日常消费与收支统计报表服务：日期窗口解析、环比对比、分类/账户下钻与预算执行汇总。"""

from calendar import monthrange
from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.v1.budgets import _month_bounds
from app.db.models.ledger import Account, Budget, Category, Transaction
from app.db.models.user import User
from app.schemas.dashboard import (
    DashboardExpensesResponse,
    MonthlyExpenseSummaryItem,
)
from app.services.analytics import ONE_HUNDRED, PCT_QUANT
from app.services.expense_analytics_helpers import (
    build_account_breakdown,
    build_category_breakdown,
    build_daily_series_and_habits,
)
from app.services.snapshot import FX_ONE, MONEY_QUANT, ZERO, get_fx_rate_as_of
from app.services.today_pulse import compute_budget_list


def _safe_tz(tz_name: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return ZoneInfo("Asia/Shanghai")


def _resolve_date_window(
    *,
    tz: ZoneInfo,
    month: str | None,
    start_date: date | None,
    end_date: date | None,
) -> tuple[date, date, date, int, str]:
    """解析统计起止日期与对应月份；自定义区间上限为 366 天。"""
    today_local = datetime.now(UTC).astimezone(tz).date()
    if start_date is not None or end_date is not None:
        range_start = start_date or end_date or today_local
        range_end = end_date or start_date or today_local
        if range_end < range_start:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "INVALID_DATE_RANGE",
                    "message": "end_date 不能早于 start_date",
                    "details": {},
                },
            )
        if (range_end - range_start).days + 1 > 366:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail={
                    "code": "DATE_RANGE_TOO_LARGE",
                    "message": "单次查询日期范围不能超过 366 天",
                    "details": {},
                },
            )
        target_month = range_end.strftime("%Y-%m")
    else:
        target_month = month or today_local.strftime("%Y-%m")
        y_num, m_num = map(int, target_month.split("-"))
        range_start = date(y_num, m_num, 1)
        range_end = date(y_num, m_num, monthrange(y_num, m_num)[1])
    span_days = (range_end - range_start).days + 1
    return today_local, range_start, range_end, span_days, target_month


async def build_dashboard_expenses_report(
    db: AsyncSession,
    *,
    current_user: User,
    month: str | None = None,
    start_date: date | None = None,
    end_date: date | None = None,
    range_key: str | None = None,
) -> DashboardExpensesResponse:
    tz = _safe_tz(current_user.timezone)
    base_ccy = current_user.base_currency.upper()
    is_all_range = range_key == "all" and start_date is None and end_date is None

    if is_all_range:
        today_local = datetime.now(UTC).astimezone(tz).date()
        target_month = month or today_local.strftime("%Y-%m")
        range_end = today_local
        end_utc = datetime.combine(
            range_end + timedelta(days=1), time(0, 0, 0), tzinfo=tz
        ).astimezone(UTC)
        ty, tm = map(int, target_month.split("-"))
        hist_months = []
        hy, hm = ty, tm
        for _ in range(6):
            hist_months.append(f"{hy:04d}-{hm:02d}")
            hm -= 1
            if hm == 0:
                hm = 12
                hy -= 1
        hist_months.reverse()
        _, month_end_utc = _month_bounds(target_month, current_user.timezone)
        # 全历史模式跳过 366 天上限，仅按用户最早非投资联动流水定界且不计算环比。
        tx_rows = (
            await db.execute(
                select(Transaction).where(
                    Transaction.user_id == current_user.id,
                    Transaction.tx_type.in_(("expense", "income")),
                    Transaction.occurred_at < max(end_utc, month_end_utc),
                )
            )
        ).scalars().all()
        earliest_d = min(
            (
                tx.occurred_at.astimezone(tz).date()
                for tx in tx_rows
                if tx.source != "investment_link"
            ),
            default=today_local,
        )
        range_start = min(earliest_d, today_local)
        span_days = max(1, (range_end - range_start).days + 1)
        prev_end = range_start - timedelta(days=2)
        prev_start = prev_end
    else:
        today_local, range_start, range_end, span_days, target_month = _resolve_date_window(
            tz=tz, month=month, start_date=start_date, end_date=end_date
        )

        end_utc = datetime.combine(
            range_end + timedelta(days=1), time(0, 0, 0), tzinfo=tz
        ).astimezone(UTC)
        prev_end = range_start - timedelta(days=1)
        prev_start = prev_end - timedelta(days=span_days - 1)
        prev_start_utc = datetime.combine(prev_start, time(0, 0, 0), tzinfo=tz).astimezone(UTC)

        ty, tm = map(int, target_month.split("-"))
        hist_months = []
        hy, hm = ty, tm
        for _ in range(6):
            hist_months.append(f"{hy:04d}-{hm:02d}")
            hm -= 1
            if hm == 0:
                hm = 12
                hy -= 1
        hist_months.reverse()
        hist_start_utc, _ = _month_bounds(hist_months[0], current_user.timezone)
        _, month_end_utc = _month_bounds(target_month, current_user.timezone)

        # 单次查询同时覆盖环比上一周期与近 6 个月自然月窗口，减少数据库往返。
        tx_rows = (
            await db.execute(
                select(Transaction).where(
                    Transaction.user_id == current_user.id,
                    Transaction.tx_type.in_(("expense", "income")),
                    Transaction.occurred_at >= min(prev_start_utc, hist_start_utc),
                    Transaction.occurred_at < max(end_utc, month_end_utc),
                )
            )
        ).scalars().all()
    cat_rows = (
        await db.execute(select(Category).where(Category.user_id == current_user.id))
    ).scalars().all()
    cat_map = {c.id: c for c in cat_rows}
    children_by_parent: dict[Any, list[Any]] = {}
    for c in cat_rows:
        if c.parent_id:
            children_by_parent.setdefault(c.parent_id, []).append(c.id)
    acc_map = {
        a.id: a
        for a in (
            await db.execute(select(Account).where(Account.user_id == current_user.id))
        )
        .scalars()
        .all()
    }

    fx_cache: dict[str, Decimal] = {base_ccy: FX_ONE}

    async def _rate(ccy: str) -> Decimal:
        c = ccy.upper()
        if c not in fx_cache:
            fx_cache[c] = await get_fx_rate_as_of(db, c, base_ccy, range_end)
        return fx_cache[c]

    total_expense = total_income = prev_expense = prev_income = month_total_exp = ZERO
    tx_count = 0
    spent_by_cat: dict[Any, Decimal] = {}
    count_by_cat: dict[Any, int] = {}
    spent_by_acc: dict[Any, Decimal] = {}
    count_by_acc: dict[Any, int] = {}
    daily_exp: dict[date, Decimal] = {}
    daily_inc: dict[date, Decimal] = {}
    daily_cnt: dict[date, int] = {}
    expense_tx_candidates: list[tuple[Decimal, Transaction]] = []
    month_spent_by_cat: dict[Any, Decimal] = {}
    hist_exp: dict[str, Decimal] = {}
    hist_inc: dict[str, Decimal] = {}

    # 排除投资联动现金流水（investment_link），避免买卖资产虚增日常收支与预算占用。
    for tx in tx_rows:
        if tx.source == "investment_link":
            continue
        fx = await _rate(tx.currency)
        amt = (Decimal(tx.amount) * fx).quantize(MONEY_QUANT)
        local_dt = tx.occurred_at.astimezone(tz)
        d_local = local_dt.date()
        ym = local_dt.strftime("%Y-%m")

        if ym in hist_months:
            target_h = hist_exp if tx.tx_type == "expense" else hist_inc
            target_h[ym] = target_h.get(ym, ZERO) + amt
        if ym == target_month and tx.tx_type == "expense":
            month_total_exp += amt
            month_spent_by_cat[tx.category_id] = month_spent_by_cat.get(tx.category_id, ZERO) + amt
        if not is_all_range and prev_start <= d_local <= prev_end:
            if tx.tx_type == "expense":
                prev_expense += amt
            else:
                prev_income += amt
        if range_start <= d_local <= range_end:
            daily_cnt[d_local] = daily_cnt.get(d_local, 0) + 1
            if tx.tx_type == "income":
                total_income += amt
                daily_inc[d_local] = daily_inc.get(d_local, ZERO) + amt
            else:
                tx_count += 1
                total_expense += amt
                spent_by_cat[tx.category_id] = spent_by_cat.get(tx.category_id, ZERO) + amt
                count_by_cat[tx.category_id] = count_by_cat.get(tx.category_id, 0) + 1
                spent_by_acc[tx.account_id] = spent_by_acc.get(tx.account_id, ZERO) + amt
                count_by_acc[tx.account_id] = count_by_acc.get(tx.account_id, 0) + 1
                daily_exp[d_local] = daily_exp.get(d_local, ZERO) + amt
                expense_tx_candidates.append((amt, tx))

    by_category = build_category_breakdown(
        spent_by_cat=spent_by_cat,
        count_by_cat=count_by_cat,
        cat_map=cat_map,
        total_expense=total_expense,
    )
    by_account = build_account_breakdown(
        spent_by_acc=spent_by_acc,
        count_by_acc=count_by_acc,
        acc_map=acc_map,
        total_expense=total_expense,
    )
    (
        daily_series,
        max_expense_date,
        max_expense_amount,
        avg_daily_expense,
        habits,
        top_expenses,
    ) = build_daily_series_and_habits(
        range_start=range_start,
        range_end=range_end,
        today_local=today_local,
        span_days=span_days,
        total_expense=total_expense,
        tx_count=tx_count,
        daily_exp=daily_exp,
        daily_inc=daily_inc,
        daily_cnt=daily_cnt,
        by_category=by_category,
        expense_tx_candidates=expense_tx_candidates,
        acc_map=acc_map,
        cat_map=cat_map,
    )

    net_cashflow = (total_income - total_expense).quantize(MONEY_QUANT)
    saving_rate_pct = (
        ((net_cashflow / total_income) * ONE_HUNDRED).quantize(PCT_QUANT)
        if total_income > ZERO
        else None
    )
    prev_net = (prev_income - prev_expense).quantize(MONEY_QUANT)
    expense_change_pct = (
        (((total_expense - prev_expense) / prev_expense) * ONE_HUNDRED).quantize(PCT_QUANT)
        if prev_expense > ZERO
        else None
    )
    income_change_pct = (
        (((total_income - prev_income) / prev_income) * ONE_HUNDRED).quantize(PCT_QUANT)
        if prev_income > ZERO
        else None
    )
    monthly_history = [
        MonthlyExpenseSummaryItem(
            year_month=ym,
            expense_total=hist_exp.get(ym, ZERO).quantize(MONEY_QUANT),
            income_total=hist_inc.get(ym, ZERO).quantize(MONEY_QUANT),
            net_cashflow=(hist_inc.get(ym, ZERO) - hist_exp.get(ym, ZERO)).quantize(MONEY_QUANT),
        )
        for ym in hist_months
    ]
    budgets_rows = (
        await db.execute(
            select(Budget).where(
                Budget.user_id == current_user.id, Budget.year_month == target_month
            )
        )
    ).scalars().all()
    budgets_out, _ = compute_budget_list(
        budgets_rows=list(budgets_rows),
        total_expense=month_total_exp,
        spent_by_cat=month_spent_by_cat,
        cat_map=cat_map,
        children_by_parent=children_by_parent,
    )
    days_in_target = monthrange(ty, tm)[1]
    cur_ym = today_local.strftime("%Y-%m")
    remaining_days = (
        max(1, days_in_target - today_local.day + 1)
        if target_month == cur_ym
        else (0 if target_month < cur_ym else days_in_target)
    )

    return DashboardExpensesResponse(
        month=target_month,
        start_date=range_start,
        end_date=range_end,
        span_days=span_days,
        base_currency=base_ccy,
        total_expense=total_expense.quantize(MONEY_QUANT),
        total_income=total_income.quantize(MONEY_QUANT),
        net_cashflow=net_cashflow,
        saving_rate_pct=saving_rate_pct,
        avg_daily_expense=avg_daily_expense,
        max_expense_date=max_expense_date,
        max_expense_amount=max_expense_amount,
        tx_count=tx_count,
        prev_period_expense=prev_expense.quantize(MONEY_QUANT),
        prev_period_income=prev_income.quantize(MONEY_QUANT),
        prev_period_net_cashflow=prev_net,
        expense_change_pct=expense_change_pct,
        income_change_pct=income_change_pct,
        by_category=by_category,
        by_account=by_account,
        daily_series=daily_series,
        monthly_history=monthly_history,
        budgets=budgets_out,
        top_expenses=top_expenses,
        habits=habits,
        remaining_days_in_month=remaining_days,
    )
