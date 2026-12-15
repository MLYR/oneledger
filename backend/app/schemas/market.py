import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.schemas.ledger import DecimalStr

AssetClass = Literal[
    "CN_STOCK",
    "HK_STOCK",
    "US_STOCK",
    "CN_FUND",
    "CN_QDII",
    "CRYPTO",
]


class AssetSearchItem(BaseModel):
    asset_id: uuid.UUID | None = None
    asset_class: AssetClass
    symbol: str
    name: str
    currency: str
    exchange: str | None = None


class AssetSearchResponse(BaseModel):
    items: list[AssetSearchItem] = Field(default_factory=list)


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
