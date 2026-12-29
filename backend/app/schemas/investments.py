"""投资持仓 Schema：定义交易事件、持仓估值明细、昨日/今日分层盈亏与持仓详情结构。"""

import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.schemas.ledger import DecimalStr
from app.schemas.market import AssetClass
from app.schemas.settings import MarketRefreshMode

# 投资事件类型：期初/买入/卖出/现金分红/红利再投/拆股/空投/持仓调整。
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

# 单标的行情状态与组合级缓存状态（offline/manual_only 时严禁阻塞外网）。
LiveQuoteStatus = Literal["live", "estimated", "pending_nav", "closed"]
QuoteCacheStatus = Literal["live", "stale", "offline", "manual_only"]


# 创建投资流水请求；link_cash_account=True 时在同一事务内联动资金账户收支。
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


# 单条持仓视图模型：金额与价格均经 DecimalStr 序列化为十进制字符串。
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

    # 昨日已结算盈亏与今日实时/待公布盈亏解耦输出，另附权重与回本指标供下钻展示。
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
    # 持仓生命周期与轮次元数据（向后兼容默认值，不破坏旧客户端）
    is_closed: bool = False
    round_count: int = 1
    closed_at: date | None = None
    current_round_start_date: date | None = None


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
    round_count: int = 1
    current_round_holding_days: int = 0
    current_round_start_date: date | None = None
    current_round_realized_pnl_base: DecimalStr = Decimal("0.00")
    current_round_dividend_base: DecimalStr = Decimal("0.00")


# 单个持仓轮次明细：每次清仓归零闭合当前轮，再次买入开启新轮。
class PositionRoundOut(BaseModel):
    round_no: int
    status: Literal["open", "closed"]
    started_at: date
    ended_at: date | None = None
    holding_days: int
    buy_cost_base: DecimalStr
    realized_pnl_base: DecimalStr
    dividend_base: DecimalStr
    unrealized_pnl_base: DecimalStr
    total_pnl_base: DecimalStr
    return_pct: DecimalStr | None = None
    tx_count: int
    tx_ids: list[uuid.UUID] = Field(default_factory=list)


# 持仓详情响应：汇总实时指标、价格走势、每日盈亏归因、持仓轮次及历史流水。
class PositionDetailResponse(BaseModel):
    position: PositionItemOut
    metrics: PositionDetailMetrics
    price_series: list[PositionPricePoint] = Field(default_factory=list)
    daily_pnl_series: list[PositionDailyPnlPoint] = Field(default_factory=list)
    transactions: list[InvestmentTxOut] = Field(default_factory=list)
    rounds: list[PositionRoundOut] = Field(default_factory=list)
