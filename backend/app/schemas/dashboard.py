"""看板统计 Schema：定义今日总览、净值/收益走势、区间归因、收支报表及快照回补模型。"""

import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.investments import QuoteCacheStatus
from app.schemas.ledger import BudgetOut, DecimalStr
from app.schemas.market import AssetClass
from app.schemas.settings import MarketRefreshMode

TrendRange = Literal["7d", "30d", "90d", "ytd", "all"]
# 结算状态：已结清 | 待 QDII 净值公布 | 盘中实时 | 休市（不计入胜率分母）。
SettlementStatus = Literal["settled", "pending_qdii", "intraday", "non_trading"]


# 资产分布与今日波动摘要（top_movers 优先按盘中盈亏排序，休市回落至昨日已结算口径）。
class AssetAllocationItem(BaseModel):
    category: str
    label: str
    amount: DecimalStr
    ratio: DecimalStr


class TopMoverItem(BaseModel):
    asset_id: uuid.UUID
    position_id: uuid.UUID | None = None
    symbol: str
    name: str
    asset_class: AssetClass
    latest_price: DecimalStr
    change_pct: DecimalStr | None = None
    today_pnl_base: DecimalStr
    live_pnl_base: DecimalStr | None = None
    yesterday_pnl_base: DecimalStr | None = None
    yesterday_change_pct: DecimalStr | None = None
    live_status: str = "live"
    price_date: date | None = None
    is_estimated: bool = False
    valuation_detail: str | None = None


class TodayExpenseItem(BaseModel):
    id: uuid.UUID
    account_name: str
    category_name: str | None = None
    amount: DecimalStr
    currency: str
    occurred_at: datetime
    note: str | None = None


class MiniTrendPoint(BaseModel):
    date: date
    net_worth: DecimalStr
    cumulative_pnl: DecimalStr = Decimal("0.00")
    daily_pnl: DecimalStr = Decimal("0.00")
    has_full_net_worth: bool = True


class MonthPulseSummary(BaseModel):
    month: str
    month_invest_pnl: DecimalStr = Decimal("0.00")
    month_expense: DecimalStr = Decimal("0.00")
    month_income: DecimalStr = Decimal("0.00")
    month_net_cashflow: DecimalStr = Decimal("0.00")
    month_saving_rate_pct: DecimalStr | None = None
    month_budget_limit: DecimalStr | None = None
    month_budget_used: DecimalStr = Decimal("0.00")
    month_budget_ratio: DecimalStr | None = None


class AccountSnapshotItem(BaseModel):
    id: uuid.UUID
    name: str
    account_type: str
    currency: str
    cash_balance_base: DecimalStr
    invest_value_base: DecimalStr
    total_value_base: DecimalStr


class RecentTxItem(BaseModel):
    id: uuid.UUID
    tx_type: str
    account_id: uuid.UUID | None = None
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    account_name: str
    category_name: str | None = None
    category_icon: str | None = None
    amount: DecimalStr
    currency: str
    amount_base: DecimalStr
    occurred_at: datetime
    note: str | None = None
    source: str = "manual"


class UpcomingRecurringItem(BaseModel):
    id: uuid.UUID
    name: str
    tx_type: str
    amount: DecimalStr
    currency: str
    next_run_at: datetime


# 今日总览响应：同时携带已结算基准值与含盘中估值的 estimated_* 字段。
class DashboardTodayResponse(BaseModel):
    base_currency: str
    as_of: datetime
    net_worth: DecimalStr
    total_assets: DecimalStr
    cash_total: DecimalStr
    invest_total: DecimalStr
    liability_total: DecimalStr
    estimated_net_worth: DecimalStr | None = None
    estimated_total_assets: DecimalStr | None = None
    estimated_invest_total: DecimalStr | None = None
    estimated_fund_delta: DecimalStr = Decimal("0.00")
    today_pnl: DecimalStr
    today_pnl_pct: DecimalStr | None = None
    today_expense: DecimalStr
    today_income: DecimalStr
    has_estimated: bool = False

    # 昨日已结算口径与今日盘中实时/待公布计数，避免跨日混算。
    latest_settled_date: date | None = None
    yesterday_settled_pnl: DecimalStr | None = None
    yesterday_settled_pct: DecimalStr | None = None
    yesterday_stock_pnl: DecimalStr | None = None
    yesterday_fund_pnl: DecimalStr | None = None
    today_live_pnl: DecimalStr | None = None
    pending_nav_count: int = 0
    recent_points: list[MiniTrendPoint] = Field(default_factory=list)

    allocation: list[AssetAllocationItem] = Field(default_factory=list)
    top_movers: list[TopMoverItem] = Field(default_factory=list)
    today_expenses: list[TodayExpenseItem] = Field(default_factory=list)
    month_pulse: MonthPulseSummary | None = None
    account_snapshots: list[AccountSnapshotItem] = Field(default_factory=list)
    recent_transactions: list[RecentTxItem] = Field(default_factory=list)
    upcoming_recurring: list[UpcomingRecurringItem] = Field(default_factory=list)
    over_budget_count: int = 0
    quote_cache_status: QuoteCacheStatus = "live"
    stale_quote_count: int = 0
    quotes_updated_at: datetime | None = None
    market_refresh_mode: MarketRefreshMode = "auto"
    refresh_timed_out: bool = False


class DailyHoldingPnlItem(BaseModel):
    symbol: str
    name: str
    asset_class: AssetClass | str
    category: Literal["stock", "fund", "crypto"]
    pnl_base: DecimalStr
    change_pct: DecimalStr | None = None
    market_value_base: DecimalStr | None = None


# 单日走势点：has_full_net_worth=False 表示早于建账日的 TZZB 历史收益导入数据。
class TrendPointOut(BaseModel):
    date: date
    net_worth: DecimalStr
    cash_total: DecimalStr
    invest_total: DecimalStr
    liability_total: DecimalStr
    daily_pnl: DecimalStr
    daily_expense: DecimalStr
    daily_income: DecimalStr = Decimal("0.00")
    net_worth_delta: DecimalStr | None = None
    has_estimated: bool = False

    daily_pnl_pct: DecimalStr | None = None
    stock_pnl: DecimalStr = Decimal("0.00")
    fund_pnl: DecimalStr = Decimal("0.00")
    crypto_pnl: DecimalStr = Decimal("0.00")
    cumulative_pnl: DecimalStr = Decimal("0.00")
    net_value_index: DecimalStr | None = None
    settlement_status: SettlementStatus = "settled"
    has_full_net_worth: bool = True
    note: str | None = None
    items: list[DailyHoldingPnlItem] = Field(default_factory=list)


class MonthlyCompareItem(BaseModel):
    year_month: str
    invest_pnl: DecimalStr
    expense_total: DecimalStr
    income_total: DecimalStr


# 区间投资绩效指标（最大回撤、胜率与盈亏比均剔除 non_trading 休市日）。
class InvestmentPeriodAnalytics(BaseModel):
    cumulative_pnl: DecimalStr = Decimal("0.00")
    cumulative_rate_pct: DecimalStr | None = None
    net_value_index: DecimalStr = Decimal("1000.00")
    trading_days: int = 0
    win_days: int = 0
    loss_days: int = 0
    flat_days: int = 0
    win_rate_pct: DecimalStr | None = None
    max_drawdown_pct: DecimalStr = Decimal("0.00")
    profit_loss_ratio: DecimalStr | None = None
    avg_daily_pnl: DecimalStr = Decimal("0.00")
    best_day_date: date | None = None
    best_day_pnl: DecimalStr | None = None
    worst_day_date: date | None = None
    worst_day_pnl: DecimalStr | None = None


class PeriodSummaryItem(BaseModel):
    period: str
    trading_days: int
    win_days: int
    stock_pnl: DecimalStr
    fund_pnl: DecimalStr
    crypto_pnl: DecimalStr = Decimal("0.00")
    total_pnl: DecimalStr
    win_rate_pct: DecimalStr | None = None


class HoldingCumulativeAttributionItem(BaseModel):
    symbol: str
    name: str
    asset_class: str
    position_id: uuid.UUID | None = None
    cumulative_pnl: DecimalStr
    win_days: int = 0
    loss_days: int = 0
    latest_pnl: DecimalStr = Decimal("0.00")


class DashboardTrendsResponse(BaseModel):
    base_currency: str
    range: TrendRange
    latest_settled_date: date | None = None
    points: list[TrendPointOut] = Field(default_factory=list)
    monthly_compare: list[MonthlyCompareItem] = Field(default_factory=list)
    total_pnl_in_range: DecimalStr
    total_expense_in_range: DecimalStr
    analytics: InvestmentPeriodAnalytics = Field(default_factory=InvestmentPeriodAnalytics)
    weekly_summaries: list[PeriodSummaryItem] = Field(default_factory=list)
    monthly_summaries: list[PeriodSummaryItem] = Field(default_factory=list)
    yearly_summaries: list[PeriodSummaryItem] = Field(default_factory=list)
    holding_attribution: list[HoldingCumulativeAttributionItem] = Field(default_factory=list)


class SubCategoryExpenseItem(BaseModel):
    category_id: uuid.UUID | None = None
    category_name: str
    amount: DecimalStr
    ratio: DecimalStr
    tx_count: int


class CategoryExpenseItem(BaseModel):
    category_id: uuid.UUID | None = None
    category_name: str
    icon: str | None = None
    amount: DecimalStr
    ratio: DecimalStr
    tx_count: int
    children: list[SubCategoryExpenseItem] = Field(default_factory=list)


class AccountExpenseItem(BaseModel):
    account_id: uuid.UUID
    account_name: str
    account_type: str
    amount: DecimalStr
    ratio: DecimalStr
    tx_count: int


class ExpenseHabitInsights(BaseModel):
    weekday_avg_expense: DecimalStr = Decimal("0.00")
    weekend_avg_expense: DecimalStr = Decimal("0.00")
    weekday_days: int = 0
    weekend_days: int = 0
    zero_expense_days: int = 0
    active_expense_days: int = 0
    avg_per_tx: DecimalStr = Decimal("0.00")
    top_frequency_category: str | None = None
    top_frequency_count: int = 0


class DailyExpensePoint(BaseModel):
    date: date
    amount: DecimalStr
    income_amount: DecimalStr = Decimal("0.00")
    net_amount: DecimalStr = Decimal("0.00")
    tx_count: int = 0


class MonthlyExpenseSummaryItem(BaseModel):
    year_month: str
    expense_total: DecimalStr
    income_total: DecimalStr
    net_cashflow: DecimalStr


# 收支分析报表响应：支持自然月或任意起止区间，并附带等长上一周期环比基准。
class DashboardExpensesResponse(BaseModel):
    month: str
    start_date: date | None = None
    end_date: date | None = None
    span_days: int = 0
    base_currency: str
    total_expense: DecimalStr
    total_income: DecimalStr
    net_cashflow: DecimalStr
    saving_rate_pct: DecimalStr | None = None
    avg_daily_expense: DecimalStr = Decimal("0.00")
    max_expense_date: date | None = None
    max_expense_amount: DecimalStr = Decimal("0.00")
    tx_count: int = 0
    prev_period_expense: DecimalStr = Decimal("0.00")
    prev_period_income: DecimalStr = Decimal("0.00")
    prev_period_net_cashflow: DecimalStr = Decimal("0.00")
    expense_change_pct: DecimalStr | None = None
    income_change_pct: DecimalStr | None = None
    by_category: list[CategoryExpenseItem] = Field(default_factory=list)
    by_account: list[AccountExpenseItem] = Field(default_factory=list)
    daily_series: list[DailyExpensePoint] = Field(default_factory=list)
    monthly_history: list[MonthlyExpenseSummaryItem] = Field(default_factory=list)
    budgets: list[BudgetOut] = Field(default_factory=list)
    top_expenses: list[RecentTxItem] = Field(default_factory=list)
    habits: ExpenseHabitInsights = Field(default_factory=ExpenseHabitInsights)
    remaining_days_in_month: int = 0


class SnapshotBackfillRequest(BaseModel):
    start_date: date
    end_date: date
    fetch_official_nav: bool = True


class SnapshotBackfillResponse(BaseModel):
    start_date: date
    end_date: date
    dates_processed: int
    nav_bars_upserted: int
    snapshots_recalculated: int
