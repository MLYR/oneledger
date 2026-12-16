import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import BudgetOut, DecimalStr
from app.schemas.market import AssetClass

TrendRange = Literal["7d", "30d", "ytd", "all"]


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
    allocation: list[AssetAllocationItem] = Field(default_factory=list)
    top_movers: list[TopMoverItem] = Field(default_factory=list)
    today_expenses: list[TodayExpenseItem] = Field(default_factory=list)


class TrendPointOut(BaseModel):
    date: date
    net_worth: DecimalStr
    cash_total: DecimalStr
    invest_total: DecimalStr
    liability_total: DecimalStr
    daily_pnl: DecimalStr
    daily_expense: DecimalStr
    has_estimated: bool = False


class MonthlyCompareItem(BaseModel):
    year_month: str
    invest_pnl: DecimalStr
    expense_total: DecimalStr
    income_total: DecimalStr


class DashboardTrendsResponse(BaseModel):
    base_currency: str
    range: TrendRange
    points: list[TrendPointOut] = Field(default_factory=list)
    monthly_compare: list[MonthlyCompareItem] = Field(default_factory=list)
    total_pnl_in_range: DecimalStr
    total_expense_in_range: DecimalStr


class CategoryExpenseItem(BaseModel):
    category_id: uuid.UUID | None = None
    category_name: str
    amount: DecimalStr
    ratio: DecimalStr
    tx_count: int


class DailyExpensePoint(BaseModel):
    date: date
    amount: DecimalStr


class DashboardExpensesResponse(BaseModel):
    month: str
    base_currency: str
    total_expense: DecimalStr
    total_income: DecimalStr
    net_cashflow: DecimalStr
    by_category: list[CategoryExpenseItem] = Field(default_factory=list)
    daily_series: list[DailyExpensePoint] = Field(default_factory=list)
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
