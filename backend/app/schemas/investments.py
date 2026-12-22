import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.schemas.ledger import DecimalStr
from app.schemas.market import AssetClass
from app.schemas.settings import MarketRefreshMode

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

LiveQuoteStatus = Literal["live", "estimated", "pending_nav", "closed"]
QuoteCacheStatus = Literal["live", "stale", "offline", "manual_only"]


class InvestmentTxCreate(BaseModel):
    account_id: uuid.UUID
    asset_id: uuid.UUID | None = None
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


class PositionClassSlice(BaseModel):
    asset_class: AssetClass | Literal["CRYPTO_FUTURES"]
    label: str
    market_value_base: DecimalStr
    weight_pct: DecimalStr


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
    price_date: date | None = None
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
    settled_market_value_base: DecimalStr | None = None
    unrealized_pnl_base: DecimalStr
    unrealized_pnl_pct: DecimalStr | None = None
    asset_pnl_base: DecimalStr
    fx_pnl_base: DecimalStr
    today_pnl_base: DecimalStr
    realized_pnl_base: DecimalStr
    dividend_total_base: DecimalStr

    # Separated yesterday settled vs today live/pending + drilldown metrics
    yesterday_pnl_base: DecimalStr | None = None
    yesterday_change_pct: DecimalStr | None = None
    settled_date: date | None = None
    live_pnl_base: DecimalStr | None = None
    live_change_pct: DecimalStr | None = None
    live_status: LiveQuoteStatus = "closed"
    weight_pct: DecimalStr = Decimal("0.00")
    breakeven_gain_pct: DecimalStr | None = None
    profit_cushion_pct: DecimalStr | None = None
    sparkline: list[DecimalStr] = Field(default_factory=list)


class PositionsSummaryOut(BaseModel):
    base_currency: str
    total_market_value: DecimalStr
    settled_market_value: DecimalStr | None = None
    estimated_fund_delta: DecimalStr = Decimal("0.00")
    total_cost_basis: DecimalStr
    total_unrealized_pnl: DecimalStr
    total_unrealized_pnl_pct: DecimalStr | None = None
    total_asset_pnl: DecimalStr
    total_fx_pnl: DecimalStr
    total_today_pnl: DecimalStr
    total_realized_pnl: DecimalStr
    total_dividend: DecimalStr
    has_estimated: bool = False
    futures_equity_base: DecimalStr = Decimal("0.00")
    futures_unrealized_pnl_base: DecimalStr = Decimal("0.00")
    futures_today_pnl_base: DecimalStr = Decimal("0.00")
    futures_position_count: int = 0

    latest_settled_date: date | None = None
    yesterday_settled_pnl: DecimalStr | None = None
    yesterday_settled_pct: DecimalStr | None = None
    yesterday_stock_pnl: DecimalStr | None = None
    yesterday_fund_pnl: DecimalStr | None = None
    today_live_pnl: DecimalStr | None = None
    today_live_count: int = 0
    pending_nav_count: int = 0
    allocation_by_class: list[PositionClassSlice] = Field(default_factory=list)
    settled_allocation_by_class: list[PositionClassSlice] = Field(default_factory=list)


class PositionsResponse(BaseModel):
    summary: PositionsSummaryOut
    items: list[PositionItemOut] = Field(default_factory=list)
    fetched_at: datetime
    quote_cache_status: QuoteCacheStatus = "live"
    stale_quote_count: int = 0
    quotes_updated_at: datetime | None = None
    market_refresh_mode: MarketRefreshMode = "auto"
    refresh_timed_out: bool = False


class PositionPricePoint(BaseModel):
    trade_date: date
    close_price: DecimalStr
    is_estimated: bool = False


class PositionDailyPnlPoint(BaseModel):
    date: date
    daily_pnl: DecimalStr
    change_pct: DecimalStr | None = None
    cumulative_pnl: DecimalStr
    settlement_status: str = "settled"


class PositionDetailMetrics(BaseModel):
    portfolio_weight_pct: DecimalStr = Decimal("0.00")
    total_asset_weight_pct: DecimalStr = Decimal("0.00")
    breakeven_gain_pct: DecimalStr | None = None
    profit_cushion_pct: DecimalStr | None = None
    total_return_base: DecimalStr
    total_return_pct: DecimalStr | None = None
    holding_days: int = 0
    first_tx_date: date | None = None
    period_high_price: DecimalStr | None = None
    period_low_price: DecimalStr | None = None
    win_days: int = 0
    loss_days: int = 0
    flat_days: int = 0
    win_rate_pct: DecimalStr | None = None
    best_day_date: date | None = None
    best_day_pnl: DecimalStr | None = None
    worst_day_date: date | None = None
    worst_day_pnl: DecimalStr | None = None
    cumulative_daily_pnl: DecimalStr = Decimal("0.00")


class PositionDetailResponse(BaseModel):
    position: PositionItemOut
    metrics: PositionDetailMetrics
    price_series: list[PositionPricePoint] = Field(default_factory=list)
    daily_pnl_series: list[PositionDailyPnlPoint] = Field(default_factory=list)
    transactions: list[InvestmentTxOut] = Field(default_factory=list)
