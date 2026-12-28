"""账本核心 Schema：定义十进制字符串类型、账户、分类、流水、预算及周期规则模型。"""

import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, PlainSerializer

from app.schemas.settings import MarketRefreshMode

# 统一将 Decimal 序列化为非科学计数法的十进制字符串，避免前端 JS Number 精度丢失。
DecimalStr = Annotated[Decimal, PlainSerializer(lambda v: format(v, "f"), return_type=str)]

# 账户类型：credit_card 归入负债组，券商/交易所资金归入投资组，其余归入现金组。
AccountType = Literal[
    "cash",
    "bank",
    "alipay",
    "wechat",
    "credit_card",
    "brokerage_cash",
    "exchange_cash",
]
FlowType = Literal["expense", "income"]
TxType = Literal["expense", "income", "transfer"]


class AccountCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    account_type: AccountType
    currency: str = Field(default="CNY", min_length=3, max_length=10)
    initial_balance: Decimal = Decimal("0.00")
    credit_limit: Decimal | None = None
    sort_order: int = 0


class AccountUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=100)
    credit_limit: Decimal | None = None
    is_archived: bool | None = None
    sort_order: int | None = None
    calibrated_balance: Decimal | None = None
    calibration_note: str | None = Field(default=None, max_length=500)


class AccountOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    account_type: str
    currency: str
    initial_balance: DecimalStr
    current_balance: DecimalStr
    credit_limit: DecimalStr | None
    is_archived: bool
    sort_order: int
    created_at: datetime


class AccountCalibrationCreate(BaseModel):
    target_balance: Decimal
    note: str | None = Field(default=None, max_length=500)


class AccountCalibrationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    account_id: uuid.UUID
    previous_balance: DecimalStr
    new_balance: DecimalStr
    delta: DecimalStr
    currency: str
    source: str
    note: str | None
    calibrated_at: datetime


class AccountCalibrateResponse(BaseModel):
    account: AccountOut
    calibration: AccountCalibrationOut


class AccountCalibrationListResponse(BaseModel):
    items: list[AccountCalibrationOut] = Field(default_factory=list)


class AccountReconcileResponse(BaseModel):
    account_id: uuid.UUID
    recorded_balance: DecimalStr
    computed_balance: DecimalStr
    diff: DecimalStr
    is_balanced: bool
    fixed: bool


AccountGroup = Literal["cash", "investment", "liability"]


# 账户汇总项：现金、负债、持仓市值（含合约权益）与当月收支聚合。
class AccountSummaryItem(BaseModel):
    id: uuid.UUID
    name: str
    account_type: str
    group: AccountGroup
    currency: str
    initial_balance: DecimalStr
    current_balance: DecimalStr
    credit_limit: DecimalStr | None
    is_archived: bool
    sort_order: int
    created_at: datetime
    fx_rate_to_base: DecimalStr
    cash_balance_base: DecimalStr
    invest_market_value_base: DecimalStr
    total_asset_base: DecimalStr
    today_pnl_base: DecimalStr
    unrealized_pnl_base: DecimalStr
    position_count: int
    has_estimated: bool = False
    is_negative_cash: bool = False
    month_expense_base: DecimalStr = Decimal("0.00")
    month_income_base: DecimalStr = Decimal("0.00")
    month_tx_count: int = 0


class AccountDailyHistoryPoint(BaseModel):
    date: date
    inflow: DecimalStr
    outflow: DecimalStr
    net_change: DecimalStr
    closing_balance: DecimalStr
    invest_market_value_base: DecimalStr = Decimal("0.00")
    total_asset_base: DecimalStr = Decimal("0.00")
    total_asset_delta_base: DecimalStr = Decimal("0.00")
    tx_count: int = 0


class AccountDailyHistoryResponse(BaseModel):
    account_id: uuid.UUID
    account_name: str
    account_type: str
    group: AccountGroup
    currency: str
    base_currency: str
    start_date: date
    end_date: date
    current_balance: DecimalStr
    total_inflow: DecimalStr
    total_outflow: DecimalStr
    net_change: DecimalStr
    points: list[AccountDailyHistoryPoint] = Field(default_factory=list)


class AccountsSummaryResponse(BaseModel):
    base_currency: str
    total_cash_base: DecimalStr
    total_invest_base: DecimalStr
    total_liability_base: DecimalStr
    net_worth_base: DecimalStr
    total_today_pnl_base: DecimalStr
    items: list[AccountSummaryItem] = Field(default_factory=list)
    quote_cache_status: Literal["live", "stale", "offline", "manual_only"] = "live"
    stale_quote_count: int = 0
    quotes_updated_at: datetime | None = None
    market_refresh_mode: MarketRefreshMode = "auto"
    refresh_timed_out: bool = False


class CategoryCreate(BaseModel):
    name: str = Field(min_length=1, max_length=64)
    flow_type: FlowType
    parent_id: uuid.UUID | None = None
    icon: str | None = Field(default=None, max_length=64)
    sort_order: int = 0


class CategoryUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=64)
    parent_id: uuid.UUID | None = None
    icon: str | None = Field(default=None, max_length=64)
    sort_order: int | None = None


class CategoryOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    parent_id: uuid.UUID | None
    name: str
    flow_type: str
    icon: str | None
    sort_order: int
    tx_count: int = 0


class CategoryTreeOut(CategoryOut):
    children: list[CategoryOut] = Field(default_factory=list)


# 流水创建请求；occurred_at 须带时区，转账类型需同时传入 to_account_id。
class TransactionCreate(BaseModel):
    tx_type: TxType
    account_id: uuid.UUID
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    amount: Decimal = Field(gt=Decimal("0"))
    currency: str | None = Field(default=None, min_length=3, max_length=10)
    to_amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    fx_rate_used: Decimal | None = Field(default=None, gt=Decimal("0"))
    occurred_at: datetime
    note: str | None = Field(default=None, max_length=2000)
    tags: list[str] = Field(default_factory=list)
    source: str = Field(default="manual", max_length=32)


class TransactionUpdate(BaseModel):
    tx_type: TxType | None = None
    account_id: uuid.UUID | None = None
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    to_amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    fx_rate_used: Decimal | None = Field(default=None, gt=Decimal("0"))
    occurred_at: datetime | None = None
    note: str | None = Field(default=None, max_length=2000)
    tags: list[str] | None = None


class TransactionOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    tx_type: str
    account_id: uuid.UUID
    to_account_id: uuid.UUID | None
    category_id: uuid.UUID | None
    amount: DecimalStr
    currency: str
    to_amount: DecimalStr | None
    fx_rate_used: DecimalStr | None
    occurred_at: datetime
    note: str | None
    tags: list[str]
    source: str
    created_at: datetime


# 流水分页响应：额外返回当前筛选条件下的本位币收支合计与可用标签集。
class TransactionPageOut(BaseModel):
    items: list[TransactionOut]
    total: int
    page: int
    page_size: int
    base_currency: str = "CNY"
    filtered_expense_base: DecimalStr = Decimal("0.00")
    filtered_income_base: DecimalStr = Decimal("0.00")
    filtered_net_base: DecimalStr = Decimal("0.00")
    available_tags: list[str] = Field(default_factory=list)


class BudgetUpsert(BaseModel):
    category_id: uuid.UUID | None = None
    year_month: str = Field(pattern=r"^\d{4}-\d{2}$")
    amount_limit: Decimal = Field(gt=Decimal("0"))
    currency: str = Field(default="CNY", min_length=3, max_length=10)


class BudgetOut(BaseModel):
    id: uuid.UUID
    category_id: uuid.UUID | None
    category_name: str | None
    year_month: str
    amount_limit: DecimalStr
    spent_amount: DecimalStr
    remaining_amount: DecimalStr
    usage_ratio: DecimalStr
    currency: str


class RecurringRuleCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    tx_type: TxType
    account_id: uuid.UUID
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    amount: Decimal = Field(gt=Decimal("0"))
    currency: str = Field(default="CNY", min_length=3, max_length=10)
    cron_expr: str = Field(min_length=5, max_length=64)
    is_active: bool = True


# 周期账单规则：cron_expr 变更时后端自动按用户主时区重算 next_run_at。
class RecurringRuleUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=100)
    tx_type: TxType | None = None
    account_id: uuid.UUID | None = None
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    currency: str | None = Field(default=None, min_length=3, max_length=10)
    cron_expr: str | None = Field(default=None, min_length=5, max_length=64)
    is_active: bool | None = None


class RecurringRuleOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    tx_type: str
    account_id: uuid.UUID
    to_account_id: uuid.UUID | None
    category_id: uuid.UUID | None
    amount: DecimalStr
    currency: str
    cron_expr: str
    next_run_at: datetime
    is_active: bool
    created_at: datetime
