import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import BudgetOut, DecimalStr
from app.schemas.market import AssetClass

TrendRange = Literal["7d", "30d", "90d", "ytd", "all"]
SettlementStatus = Literal["settled", "pending_qdii", "intraday", "non_trading"]


class AssetAllocationItem(BaseModel):
    category: str
    label: str
    amount: DecimalStr
    ratio: DecimalStr


class TopMoverItem(BaseModel):
    asset_id: uuid.UUID
    symbol: str
    name: str
    asset_class: AssetClass
    latest_price: DecimalStr
    change_pct: DecimalStr | None = None
    today_pnl_base: DecimalStr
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


class DashboardTodayResponse(BaseModel):
    base_currency: str
    as_of: datetime
    net_worth: DecimalStr
    total_assets: DecimalStr
    cash_total: DecimalStr
    invest_total: DecimalStr
    liability_total: DecimalStr
    today_pnl: DecimalStr
    today_pnl_pct: DecimalStr | None = None
    today_expense: DecimalStr
    today_income: DecimalStr
    has_estimated: bool = False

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


class DailyHoldingPnlItem(BaseModel):
    symbol: str
    name: str
    asset_class: AssetClass | str
    category: Literal["stock", "fund"]
    pnl_base: DecimalStr
    change_pct: DecimalStr | None = None
    market_value_base: DecimalStr | None = None


class TrendPointOut(BaseModel):
    date: date
    net_worth: DecimalStr
    cash_total: DecimalStr
    invest_total: DecimalStr
    liability_total: DecimalStr
    daily_pnl: DecimalStr
    daily_expense: DecimalStr
    has_estimated: bool = False

    daily_pnl_pct: DecimalStr | None = None
    stock_pnl: DecimalStr = Decimal("0.00")
    fund_pnl: DecimalStr = Decimal("0.00")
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


class CategoryExpenseItem(BaseModel):
    category_id: uuid.UUID | None = None
    category_name: str
    amount: DecimalStr
    ratio: DecimalStr
    tx_count: int


class DailyExpensePoint(BaseModel):
    date: date
    amount: DecimalStr


class MonthlyExpenseSummaryItem(BaseModel):
    year_month: str
    expense_total: DecimalStr
    income_total: DecimalStr
    net_cashflow: DecimalStr


class DashboardExpensesResponse(BaseModel):
    month: str
    base_currency: str
    total_expense: DecimalStr
    total_income: DecimalStr
    net_cashflow: DecimalStr
    saving_rate_pct: DecimalStr | None = None
    avg_daily_expense: DecimalStr = Decimal("0.00")
    max_expense_date: date | None = None
    max_expense_amount: DecimalStr = Decimal("0.00")
    tx_count: int = 0
    by_category: list[CategoryExpenseItem] = Field(default_factory=list)
    daily_series: list[DailyExpensePoint] = Field(default_factory=list)
    monthly_history: list[MonthlyExpenseSummaryItem] = Field(default_factory=list)
    budgets: list[BudgetOut] = Field(default_factory=list)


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
