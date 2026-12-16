import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.schemas.ledger import DecimalStr
from app.schemas.market import AssetClass

InvestmentEventType = Literal[
    "INITIAL",
    "BUY",
    "SELL",
    "DIVIDEND_CASH",
    "DIVIDEND_REINVEST",
    "SPLIT",
    "AIRDROP",
    "ADJUST",
]


class InvestmentTxCreate(BaseModel):
    account_id: uuid.UUID
    asset_id: uuid.UUID | None = None
    # 当 asset_id 为空时，可通过以下字段自动创建或复用 assets 表记录
    asset_class: AssetClass | None = None
    symbol: str | None = Field(default=None, min_length=1, max_length=64)
    asset_name: str | None = Field(default=None, min_length=1, max_length=128)
    exchange: str | None = Field(default=None, max_length=32)

    event_type: InvestmentEventType
    quantity_delta: Decimal = Field(default=Decimal("0"))
    unit_price: Decimal = Field(default=Decimal("0"), ge=Decimal("0"))
    fee: Decimal = Field(default=Decimal("0"), ge=Decimal("0"))
    currency: str | None = Field(default=None, min_length=3, max_length=10)
    fx_rate_used: Decimal | None = Field(default=None, gt=Decimal("0"))
    occurred_at: datetime
    note: str | None = Field(default=None, max_length=2000)

    # 可选联动资金户：BUY 扣减余额 / SELL 增加余额 / DIVIDEND_CASH 记入 income
    link_cash_account: bool = False
    cash_account_id: uuid.UUID | None = None


class InvestmentTxUpdate(BaseModel):
    account_id: uuid.UUID | None = None
    event_type: InvestmentEventType | None = None
    quantity_delta: Decimal | None = None
    unit_price: Decimal | None = Field(default=None, ge=Decimal("0"))
    fee: Decimal | None = Field(default=None, ge=Decimal("0"))
    fx_rate_used: Decimal | None = Field(default=None, gt=Decimal("0"))
    occurred_at: datetime | None = None
    note: str | None = Field(default=None, max_length=2000)
    sync_linked_cash_account: bool = True


class PositionMoveAccountRequest(BaseModel):
    target_account_id: uuid.UUID
    move_linked_cash_txs: bool = True


class PositionMoveAccountResponse(BaseModel):
    old_position_id: uuid.UUID
    new_position_id: uuid.UUID
    moved_tx_count: int
    moved_cash_tx_count: int


class PositionDeleteResponse(BaseModel):
    deleted_position_id: uuid.UUID
    deleted_tx_count: int
    reverted_cash_tx_count: int


class InvestmentTxOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    account_id: uuid.UUID
    account_name: str
    asset_id: uuid.UUID
    asset_class: AssetClass
    symbol: str
    asset_name: str
    event_type: InvestmentEventType
    quantity_delta: DecimalStr
    unit_price: DecimalStr
    fee: DecimalStr
    currency: str
    fx_rate_used: DecimalStr
    linked_tx_id: uuid.UUID | None = None
    occurred_at: datetime
    note: str | None = None
    created_at: datetime


class InvestmentTxListResponse(BaseModel):
    items: list[InvestmentTxOut] = Field(default_factory=list)
    total: int
    page: int
    page_size: int


class PositionItemOut(BaseModel):
    position_id: uuid.UUID
    account_id: uuid.UUID
    account_name: str
    asset_id: uuid.UUID
    asset_class: AssetClass
    symbol: str
    name: str
    currency: str

    quantity: DecimalStr
    avg_cost: DecimalStr
    avg_cost_fx: DecimalStr
    realized_pnl: DecimalStr
    dividend_total: DecimalStr

    latest_price: DecimalStr
    prev_close: DecimalStr | None = None
    change_pct: DecimalStr | None = None
    is_estimated: bool = False
    stale: bool = False
    quote_source: str = ""
    valuation_tier: str | None = None
    valuation_detail: str | None = None
    nav_date: date | None = None
    as_of: datetime | None = None

    base_currency: str
    current_fx_rate: DecimalStr
    cost_basis_base: DecimalStr
    market_value_native: DecimalStr
    market_value_base: DecimalStr
    unrealized_pnl_base: DecimalStr
    unrealized_pnl_pct: DecimalStr | None = None
    asset_pnl_base: DecimalStr
    fx_pnl_base: DecimalStr
    today_pnl_base: DecimalStr
    realized_pnl_base: DecimalStr
    dividend_total_base: DecimalStr


class PositionsSummaryOut(BaseModel):
    base_currency: str
    total_market_value: DecimalStr
    total_cost_basis: DecimalStr
    total_unrealized_pnl: DecimalStr
    total_unrealized_pnl_pct: DecimalStr | None = None
    total_asset_pnl: DecimalStr
    total_fx_pnl: DecimalStr
    total_today_pnl: DecimalStr
    total_realized_pnl: DecimalStr
    total_dividend: DecimalStr
    has_estimated: bool = False


class PositionsResponse(BaseModel):
    summary: PositionsSummaryOut
    items: list[PositionItemOut] = Field(default_factory=list)
    fetched_at: datetime
