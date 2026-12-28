"""消费统计纯计算辅助模块：两级分类占比归并、账户分布、日序列与消费习惯指标。"""

from datetime import date, timedelta
from decimal import Decimal
from typing import Any

from app.db.models.ledger import Account, Category, Transaction
from app.schemas.dashboard import (
    AccountExpenseItem,
    CategoryExpenseItem,
    DailyExpensePoint,
    ExpenseHabitInsights,
    RecentTxItem,
    SubCategoryExpenseItem,
)
from app.services.snapshot import MONEY_QUANT, ZERO


def build_category_breakdown(
    *,
    spent_by_cat: dict[Any, Decimal],
    count_by_cat: dict[Any, int],
    cat_map: dict[Any, Category],
    total_expense: Decimal,
) -> list[CategoryExpenseItem]:
    """将子分类消费汇总归并到一级父分类，若父分类存在直接挂账则单列「未细分」项。"""
    top_cat_amount: dict[Any, Decimal] = {}
    top_cat_count: dict[Any, int] = {}
    sub_items_by_top: dict[Any, list[tuple[Any, Decimal, int]]] = {}
    for cat_id, amt in spent_by_cat.items():
        cnt = count_by_cat.get(cat_id, 0)
        if cat_id is not None and cat_id in cat_map and cat_map[cat_id].parent_id is not None:
            top_id = cat_map[cat_id].parent_id
        else:
            top_id = cat_id
        top_cat_amount[top_id] = top_cat_amount.get(top_id, ZERO) + amt
        top_cat_count[top_id] = top_cat_count.get(top_id, 0) + cnt
        if cat_id is not None and cat_id != top_id:
            sub_items_by_top.setdefault(top_id, []).append((cat_id, amt, cnt))

    out: list[CategoryExpenseItem] = []
    for top_id, amt in sorted(top_cat_amount.items(), key=lambda kv: kv[1], reverse=True):
        top_cat = cat_map.get(top_id) if top_id is not None else None
        name = top_cat.name if top_cat else "未分类"
        icon = top_cat.icon if top_cat else None
        ratio = (amt / total_expense).quantize(Decimal("0.0001")) if total_expense > ZERO else ZERO
        subs = sorted(sub_items_by_top.get(top_id, []), key=lambda x: x[1], reverse=True)
        child_list = [
            SubCategoryExpenseItem(
                category_id=cid,
                category_name=cat_map[cid].name if cid in cat_map else "子分类",
                amount=sub_amt.quantize(MONEY_QUANT),
                ratio=(sub_amt / amt).quantize(Decimal("0.0001")) if amt > ZERO else ZERO,
                tx_count=sub_cnt,
            )
            for cid, sub_amt, sub_cnt in subs
        ]
        if child_list and top_id in spent_by_cat and spent_by_cat[top_id] > ZERO:
            direct_amt = spent_by_cat[top_id]
            child_list.append(
                SubCategoryExpenseItem(
                    category_id=top_id,
                    category_name=f"{name}（未细分）",
                    amount=direct_amt.quantize(MONEY_QUANT),
                    ratio=(direct_amt / amt).quantize(Decimal("0.0001")) if amt > ZERO else ZERO,
                    tx_count=count_by_cat.get(top_id, 0),
                )
            )
        out.append(
            CategoryExpenseItem(
                category_id=top_id,
                category_name=name,
                icon=icon,
                amount=amt.quantize(MONEY_QUANT),
                ratio=ratio,
                tx_count=top_cat_count.get(top_id, 0),
                children=child_list,
            )
        )
    return out


def build_account_breakdown(
    *,
    spent_by_acc: dict[Any, Decimal],
    count_by_acc: dict[Any, int],
    acc_map: dict[Any, Account],
    total_expense: Decimal,
) -> list[AccountExpenseItem]:
    return [
        AccountExpenseItem(
            account_id=acc_id,
            account_name=acc_map[acc_id].name,
            account_type=acc_map[acc_id].account_type,
            amount=amt.quantize(MONEY_QUANT),
            ratio=(amt / total_expense).quantize(Decimal("0.0001"))
            if total_expense > ZERO
            else ZERO,
            tx_count=count_by_acc.get(acc_id, 0),
        )
        for acc_id, amt in sorted(spent_by_acc.items(), key=lambda kv: kv[1], reverse=True)
        if acc_id in acc_map
    ]


def build_daily_series_and_habits(
    *,
    range_start: date,
    range_end: date,
    today_local: date,
    span_days: int,
    total_expense: Decimal,
    tx_count: int,
    daily_exp: dict[date, Decimal],
    daily_inc: dict[date, Decimal],
    daily_cnt: dict[date, int],
    by_category: list[CategoryExpenseItem],
    expense_tx_candidates: list[tuple[Decimal, Transaction]],
    acc_map: dict[Any, Account],
    cat_map: dict[Any, Category],
) -> tuple[
    list[DailyExpensePoint],
    date | None,
    Decimal,
    Decimal,
    ExpenseHabitInsights,
    list[RecentTxItem],
]:
    # 仅截断至 today_local 生成逐日序列；超过 5 年的 all 区间仅保留有流水日与近 365 天防响应膨胀。
    daily_series: list[DailyExpensePoint] = []
    series_end = min(range_end, today_local)
    if (series_end - range_start).days > 1825:
        recent_start = series_end - timedelta(days=364)
        all_days = sorted(
            {
                d
                for d in (set(daily_exp.keys()) | set(daily_inc.keys()) | set(daily_cnt.keys()))
                if range_start <= d <= series_end
            }
            | {recent_start + timedelta(days=i) for i in range(365)}
        )
        for cur_d in all_days:
            d_exp = daily_exp.get(cur_d, ZERO).quantize(MONEY_QUANT)
            d_inc = daily_inc.get(cur_d, ZERO).quantize(MONEY_QUANT)
            daily_series.append(
                DailyExpensePoint(
                    date=cur_d,
                    amount=d_exp,
                    income_amount=d_inc,
                    net_amount=(d_inc - d_exp).quantize(MONEY_QUANT),
                    tx_count=daily_cnt.get(cur_d, 0),
                )
            )
    else:
        cur_d = range_start
        while cur_d <= series_end:
            d_exp = daily_exp.get(cur_d, ZERO).quantize(MONEY_QUANT)
            d_inc = daily_inc.get(cur_d, ZERO).quantize(MONEY_QUANT)
            daily_series.append(
                DailyExpensePoint(
                    date=cur_d,
                    amount=d_exp,
                    income_amount=d_inc,
                    net_amount=(d_inc - d_exp).quantize(MONEY_QUANT),
                    tx_count=daily_cnt.get(cur_d, 0),
                )
            )
            cur_d += timedelta(days=1)

    max_expense_date: date | None = None
    max_expense_amount = ZERO
    for d_k, d_v in daily_exp.items():
        if d_v > max_expense_amount:
            max_expense_amount = d_v.quantize(MONEY_QUANT)
            max_expense_date = d_k

    active_end = min(range_end, today_local) if range_start <= today_local else range_end
    elapsed_days = (
        max(1, (active_end - range_start).days + 1) if active_end >= range_start else span_days
    )
    avg_daily_expense = (
        (total_expense / Decimal(elapsed_days)).quantize(MONEY_QUANT)
        if total_expense > ZERO
        else ZERO
    )

    weekday_days = weekend_days = active_expense_days = 0
    weekday_sum = weekend_sum = ZERO
    for offset in range(elapsed_days):
        day = range_start + timedelta(days=offset)
        day_amt = daily_exp.get(day, ZERO)
        if day_amt > ZERO:
            active_expense_days += 1
        if day.weekday() < 5:
            weekday_days += 1
            weekday_sum += day_amt
        else:
            weekend_days += 1
            weekend_sum += day_amt

    top_freq = max(by_category, key=lambda c: c.tx_count, default=None)
    habits = ExpenseHabitInsights(
        weekday_avg_expense=(weekday_sum / Decimal(weekday_days)).quantize(MONEY_QUANT)
        if weekday_days > 0
        else ZERO,
        weekend_avg_expense=(weekend_sum / Decimal(weekend_days)).quantize(MONEY_QUANT)
        if weekend_days > 0
        else ZERO,
        weekday_days=weekday_days,
        weekend_days=weekend_days,
        zero_expense_days=max(0, elapsed_days - active_expense_days),
        active_expense_days=active_expense_days,
        avg_per_tx=(total_expense / Decimal(tx_count)).quantize(MONEY_QUANT)
        if tx_count > 0
        else ZERO,
        top_frequency_category=top_freq.category_name if top_freq else None,
        top_frequency_count=top_freq.tx_count if top_freq else 0,
    )

    expense_tx_candidates.sort(key=lambda pair: (pair[0], pair[1].occurred_at), reverse=True)
    top_expenses = [
        RecentTxItem(
            id=tx.id,
            tx_type=tx.tx_type,
            account_name=acc_map[tx.account_id].name if tx.account_id in acc_map else "账户",
            category_name=cat_map[tx.category_id].name
            if (tx.category_id and tx.category_id in cat_map)
            else None,
            category_icon=cat_map[tx.category_id].icon
            if (tx.category_id and tx.category_id in cat_map)
            else None,
            amount=Decimal(tx.amount).quantize(MONEY_QUANT),
            currency=tx.currency,
            amount_base=amt_base.quantize(MONEY_QUANT),
            occurred_at=tx.occurred_at,
            note=tx.note,
            source=tx.source,
        )
        for amt_base, tx in expense_tx_candidates[:10]
    ]
    return (
        daily_series,
        max_expense_date,
        max_expense_amount,
        avg_daily_expense,
        habits,
        top_expenses,
    )
