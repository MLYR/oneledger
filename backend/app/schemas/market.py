"""行情与 QDII Schema：定义资产检索、实时报价、汇率及 QDII 估值映射配置模型。"""

import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import DecimalStr

# 支持的资产类别及 QDII 估值模式（自动三级回退 | 代理指数 | 前十大重仓）。
AssetClass = Literal[
    "CN_STOCK",
    "HK_STOCK",
    "US_STOCK",
    "CN_FUND",
    "CN_QDII",
    "CRYPTO",
]
QdiiMode = Literal["auto", "proxy_index", "top10_holdings"]
QdiiProxyMarket = Literal["US_STOCK", "HK_STOCK", "INDEX", "CN_STOCK"]


class AssetSearchItem(BaseModel):
    asset_id: uuid.UUID | None = None
    asset_class: AssetClass
    symbol: str
    name: str
    currency: str
    exchange: str | None = None


class AssetSearchResponse(BaseModel):
    items: list[AssetSearchItem] = Field(default_factory=list)


# 实时报价项：QDII 盘中估值须标记 is_estimated=True 并携带 valuation_tier/detail。
class QuoteItemOut(BaseModel):
    asset_id: uuid.UUID | None = None
    asset_class: AssetClass
    symbol: str
    name: str
    currency: str
    price: DecimalStr
    prev_close: DecimalStr | None = None
    change_amount: DecimalStr | None = None
    change_pct: DecimalStr | None = None
    is_estimated: bool = False
    stale: bool = False
    source: str
    market_status: str = "unknown"
    as_of: datetime
    valuation_tier: str | None = None
    valuation_detail: str | None = None
    nav_date: date | None = None


class LiveQuotesResponse(BaseModel):
    quotes: list[QuoteItemOut] = Field(default_factory=list)
    fx_rates: dict[str, DecimalStr] = Field(default_factory=dict)
    base_currency: str = "CNY"
    fetched_at: datetime


class FxRateOut(BaseModel):
    base_currency: str
    quote_currency: str
    rate: DecimalStr
    source: str
    stale: bool = False
    as_of: datetime


class QdiiHoldingItem(BaseModel):
    symbol: str = Field(min_length=1, max_length=32)
    market: Literal["US_STOCK", "HK_STOCK", "CN_STOCK"] = "US_STOCK"
    weight: DecimalStr
    name: str = ""


class QdiiHoldingQuoteOut(QdiiHoldingItem):
    weight_pct: DecimalStr | None = None
    currency: str | None = None
    latest_price: DecimalStr | None = None
    prev_close: DecimalStr | None = None
    change_pct: DecimalStr | None = None
    trade_date: date | None = None
    quote_source: str | None = None
    stale: bool = False
    contribution_pct: DecimalStr | None = None


class QdiiPresetItem(BaseModel):
    key: str
    label: str
    proxy_symbol: str
    proxy_market: QdiiProxyMarket
    equity_ratio: DecimalStr
    fx_pair: str


# QDII 估值配置输出：含重仓股行情、加权覆盖度与估算权益涨跌幅。
class QdiiValuationConfigOut(BaseModel):
    asset_id: uuid.UUID
    symbol: str
    name: str
    mode: QdiiMode = "auto"
    proxy_symbol: str | None = None
    proxy_market: QdiiProxyMarket | None = None
    equity_ratio: DecimalStr = Decimal("0.9000")
    fx_pair: str = "USDCNY"
    top10_holdings: list[QdiiHoldingQuoteOut] = Field(default_factory=list)
    report_quarter: str | None = None
    top10_weight_sum: DecimalStr | None = None
    top10_covered_count: int = 0
    top10_weighted_change_pct: DecimalStr | None = None
    top10_estimated_equity_pct: DecimalStr | None = None
    is_preset_default: bool = False
    updated_at: datetime | None = None
    presets: list[QdiiPresetItem] = Field(default_factory=list)


class QdiiValuationConfigUpdate(BaseModel):
    mode: QdiiMode = "auto"
    proxy_symbol: str | None = Field(default=None, max_length=64)
    proxy_market: QdiiProxyMarket | None = None
    equity_ratio: Decimal = Field(
        default=Decimal("0.9000"),
        gt=Decimal("0"),
        le=Decimal("1.5000"),
    )
    fx_pair: str = Field(default="USDCNY", min_length=6, max_length=16)
    top10_holdings: list[QdiiHoldingItem] | None = None
    report_quarter: str | None = Field(default=None, max_length=16)


class QdiiBackfillResponse(BaseModel):
    assets_scanned: int
    bars_upserted: int
    estimated_overwritten: int
    prices_corrected: int
    snapshots_triggered: int
