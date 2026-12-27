"""交易所只读对接 Schema：定义币安连接配置、同步结果、统一账户/经典合约与历史流水模型。"""

import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any, Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import DecimalStr

# 账户模式：统一账户（portfolio_margin）| 经典账户（classic）。
ExchangeAccountMode = Literal["portfolio_margin", "classic"]
ExchangeSyncStatus = Literal["never", "ok", "partial", "error"]


# 创建交易所连接参数：api_key/api_secret 落库前经 AES-GCM 加密，尘埃阈值按 USD 过滤。
class ExchangeConnectionCreate(BaseModel):
    exchange: Literal["binance"] = "binance"
    label: str = Field(default="币安主账户", min_length=1, max_length=100)
    account_mode: ExchangeAccountMode = "portfolio_margin"
    api_key: str = Field(min_length=8, max_length=256)
    api_secret: str = Field(min_length=8, max_length=256)
    spot_account_id: uuid.UUID | None = None
    proxy_url: str | None = Field(default=None, max_length=512)
    sync_spot: bool = True
    sync_earn: bool = True
    sync_funding: bool = True
    sync_futures_um: bool = True
    sync_futures_cm: bool = True
    auto_sync_enabled: bool = True
    dust_threshold_usd: Decimal = Field(default=Decimal("1.00"), ge=Decimal("0"))
    sync_now: bool = True


class ExchangeConnectionUpdate(BaseModel):
    label: str | None = Field(default=None, min_length=1, max_length=100)
    account_mode: ExchangeAccountMode | None = None
    api_key: str | None = Field(default=None, min_length=8, max_length=256)
    api_secret: str | None = Field(default=None, min_length=8, max_length=256)
    spot_account_id: uuid.UUID | None = None
    proxy_url: str | None = Field(default=None, max_length=512)
    sync_spot: bool | None = None
    sync_earn: bool | None = None
    sync_funding: bool | None = None
    sync_futures_um: bool | None = None
    sync_futures_cm: bool | None = None
    auto_sync_enabled: bool | None = None
    dust_threshold_usd: Decimal | None = Field(default=None, ge=Decimal("0"))


class ExchangeTestCredentialsRequest(BaseModel):
    account_mode: ExchangeAccountMode = "portfolio_margin"
    api_key: str = Field(min_length=8, max_length=256)
    api_secret: str = Field(min_length=8, max_length=256)
    proxy_url: str | None = Field(default=None, max_length=512)


class ExchangeTestResponse(BaseModel):
    ok: bool
    message: str
    permissions: dict[str, Any] = Field(default_factory=dict)
    security_warnings: list[str] = Field(default_factory=list)
    actual_equity_usd: DecimalStr | None = None
    account_status: str | None = None


class ExchangeSyncResponse(BaseModel):
    connection_id: uuid.UUID
    label: str
    status: ExchangeSyncStatus
    spot_synced_count: int = 0
    spot_zeroed_count: int = 0
    stablecoin_usd: DecimalStr = Decimal("0.00")
    futures_positions_count: int = 0
    actual_equity_usd: DecimalStr = Decimal("0.00")
    warnings: list[str] = Field(default_factory=list)
    error_message: str | None = None
    synced_at: datetime


# 连接对外序列化模型：仅返回 api_key_masked，永不回传明文密钥。
class ExchangeConnectionOut(BaseModel):
    id: uuid.UUID
    exchange: str
    label: str
    account_mode: ExchangeAccountMode
    api_key_masked: str
    has_api_secret: bool = True
    spot_account_id: uuid.UUID
    spot_account_name: str
    proxy_url: str | None = None
    sync_spot: bool
    sync_earn: bool
    sync_funding: bool
    sync_futures_um: bool
    sync_futures_cm: bool
    auto_sync_enabled: bool
    dust_threshold_usd: DecimalStr
    actual_equity_usd: DecimalStr
    account_equity_usd: DecimalStr
    uni_mmr: DecimalStr | None = None
    account_status: str | None = None
    futures_unrealized_usd: DecimalStr
    wallet_summary: dict[str, Any] = Field(default_factory=dict)
    api_permissions: dict[str, Any] | None = None
    security_warnings: list[str] = Field(default_factory=list)
    last_synced_at: datetime | None = None
    last_sync_status: ExchangeSyncStatus
    last_sync_error: str | None = None
    created_at: datetime


# 统一账户（PM）各币种抵押品余额明细。
class PmCollateralBalanceOut(BaseModel):
    connection_id: uuid.UUID
    connection_label: str
    asset: str
    total_wallet_balance: DecimalStr
    cross_margin_asset: DecimalStr
    cross_margin_borrowed: DecimalStr
    cross_margin_interest: DecimalStr
    um_wallet_balance: DecimalStr
    um_unrealized_pnl: DecimalStr
    cm_wallet_balance: DecimalStr
    cm_unrealized_pnl: DecimalStr
    negative_balance: DecimalStr


# UM（U 本位）/ CM（币本位）合约持仓明细，含保证金、盈亏平衡价及委买委卖名义值。
class FuturesPositionOut(BaseModel):
    id: uuid.UUID
    connection_id: uuid.UUID
    connection_label: str
    market_type: Literal["UM", "CM"]
    symbol: str
    position_side: Literal["LONG", "SHORT", "BOTH"]
    position_amt: DecimalStr
    entry_price: DecimalStr
    mark_price: DecimalStr
    liquidation_price: DecimalStr | None = None
    leverage: int
    margin_type: str
    notional_usd: DecimalStr
    unrealized_pnl_usd: DecimalStr
    unrealized_pnl_base: DecimalStr
    initial_margin_usd: DecimalStr = Decimal("0.00")
    maint_margin_usd: DecimalStr = Decimal("0.00")
    roe_pct: DecimalStr | None = None
    break_even_price: DecimalStr | None = None
    open_order_initial_margin_usd: DecimalStr = Decimal("0.00")
    bid_notional_usd: DecimalStr = Decimal("0.00")
    ask_notional_usd: DecimalStr = Decimal("0.00")
    position_updated_at: datetime | None = None
    margin_asset: str
    updated_at: datetime


class ExchangeFuturesConnectionSummary(BaseModel):
    id: uuid.UUID
    label: str
    account_mode: ExchangeAccountMode
    spot_account_id: uuid.UUID
    spot_account_name: str
    actual_equity_usd: DecimalStr
    actual_equity_base: DecimalStr
    account_equity_usd: DecimalStr
    uni_mmr: DecimalStr | None = None
    account_status: str | None = None
    account_initial_margin_usd: DecimalStr
    account_maint_margin_usd: DecimalStr
    futures_unrealized_usd: DecimalStr
    futures_unrealized_base: DecimalStr
    futures_realized_24h_usd: DecimalStr
    futures_funding_24h_usd: DecimalStr
    futures_commission_24h_usd: DecimalStr
    today_pnl_usd: DecimalStr
    today_pnl_base: DecimalStr
    open_position_count: int
    last_synced_at: datetime | None = None
    last_sync_status: ExchangeSyncStatus
    last_sync_error: str | None = None


class ExchangeFuturesOverviewResponse(BaseModel):
    base_currency: str
    usd_to_base_fx: DecimalStr
    connections_count: int
    total_actual_equity_usd: DecimalStr
    total_actual_equity_base: DecimalStr
    total_unrealized_usd: DecimalStr
    total_unrealized_base: DecimalStr
    total_today_pnl_usd: DecimalStr
    total_today_pnl_base: DecimalStr
    total_realized_24h_usd: DecimalStr
    total_funding_24h_usd: DecimalStr
    total_commission_24h_usd: DecimalStr
    total_open_positions: int
    connections: list[ExchangeFuturesConnectionSummary] = Field(default_factory=list)
    positions: list[FuturesPositionOut] = Field(default_factory=list)
    collateral_balances: list[PmCollateralBalanceOut] = Field(default_factory=list)


class FuturesTradeOut(BaseModel):
    id: uuid.UUID
    connection_id: uuid.UUID
    connection_label: str
    market_type: Literal["UM", "CM"]
    symbol: str
    trade_id: int
    order_id: int | None = None
    side: Literal["BUY", "SELL"]
    position_side: Literal["LONG", "SHORT", "BOTH"]
    price: DecimalStr
    qty: DecimalStr
    quote_qty_usd: DecimalStr
    realized_pnl_usd: DecimalStr
    realized_pnl_base: DecimalStr
    commission: DecimalStr
    commission_asset: str
    commission_usd: DecimalStr
    commission_base: DecimalStr
    is_maker: bool = False
    traded_at: datetime


class FuturesTradeSummaryOut(BaseModel):
    total_count: int = 0
    total_quote_usd: DecimalStr = Decimal("0.00")
    total_quote_base: DecimalStr = Decimal("0.00")
    total_realized_pnl_usd: DecimalStr = Decimal("0.00")
    total_realized_pnl_base: DecimalStr = Decimal("0.00")
    total_commission_usd: DecimalStr = Decimal("0.00")
    total_commission_base: DecimalStr = Decimal("0.00")


# 合约历史成交分页与区间汇总（含 USD 与本位币双口径）。
class FuturesTradePageOut(BaseModel):
    base_currency: str
    usd_to_base_fx: DecimalStr
    items: list[FuturesTradeOut] = Field(default_factory=list)
    total: int
    page: int
    page_size: int
    symbols: list[str] = Field(default_factory=list)
    summary: FuturesTradeSummaryOut


class FuturesIncomeOut(BaseModel):
    id: uuid.UUID
    connection_id: uuid.UUID
    connection_label: str
    market_type: Literal["UM", "CM"]
    symbol: str
    income_type: str
    income: DecimalStr
    asset: str
    income_usd: DecimalStr
    income_base: DecimalStr
    tran_id: str
    trade_id: str | None = None
    info: str | None = None
    occurred_at: datetime


class FuturesIncomeSummaryOut(BaseModel):
    total_count: int = 0
    realized_pnl_usd: DecimalStr = Decimal("0.00")
    realized_pnl_base: DecimalStr = Decimal("0.00")
    funding_fee_usd: DecimalStr = Decimal("0.00")
    funding_fee_base: DecimalStr = Decimal("0.00")
    commission_usd: DecimalStr = Decimal("0.00")
    commission_base: DecimalStr = Decimal("0.00")
    net_pnl_usd: DecimalStr = Decimal("0.00")
    net_pnl_base: DecimalStr = Decimal("0.00")


# 合约资金流水（已实现盈亏、资金费率、手续费）分页与区间汇总。
class FuturesIncomePageOut(BaseModel):
    base_currency: str
    usd_to_base_fx: DecimalStr
    items: list[FuturesIncomeOut] = Field(default_factory=list)
    total: int
    page: int
    page_size: int
    symbols: list[str] = Field(default_factory=list)
    summary: FuturesIncomeSummaryOut
