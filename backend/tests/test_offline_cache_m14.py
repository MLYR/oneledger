"""M14 unit tests: offline-first quote cache, batching, 429 breaker, closed-market sync."""

import uuid
from collections.abc import Sequence
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import httpx
import pytest

from app.db.models.investment import Asset, QdiiValuationConfig
from app.services.market.base import (
    BaseQuoteProvider,
    QuoteAggregator,
    QuoteData,
)
from app.services.market.quote_cache import last_market_close_utc
from app.services.market.quote_scheduler import should_refresh_asset
from app.services.market.quote_sync import _compute_cache_meta


class _BatchStubProvider(BaseQuoteProvider):
    name = "batch_stub"
    supports_batch = True
    batch_size = 2

    def __init__(self) -> None:
        self.calls: list[list[str]] = []

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        batch = list(symbols)
        self.calls.append(batch)
        now = datetime.now(UTC)
        return {
            s: QuoteData(
                asset_class="HK_STOCK",
                symbol=s,
                name=s,
                currency="HKD",
                price=Decimal("10.00"),
                prev_close=Decimal("9.90"),
                source=self.name,
                market_status="open",
                as_of=now,
            )
            for s in batch
        }


class _RateLimitProvider(BaseQuoteProvider):
    name = "yahoo_stub"
    supports_batch = False

    def __init__(self) -> None:
        self.call_count = 0

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        self.call_count += 1
        req = httpx.Request("GET", "https://query1.finance.yahoo.com/v8/finance/chart/00700.HK")
        resp = httpx.Response(429, request=req)
        raise httpx.HTTPStatusError("429 Too Many Requests", request=req, response=resp)


@pytest.mark.asyncio
async def test_aggregator_true_batching() -> None:
    provider = _BatchStubProvider()
    agg = QuoteAggregator(providers_by_class={"HK_STOCK": [provider]})
    res = await agg.get_live_quotes("HK_STOCK", ["00700", "09988", "03690", "01810", "09618"])
    assert len(res) == 5
    assert provider.calls == [["00700", "09988"], ["03690", "01810"], ["09618"]]


@pytest.mark.asyncio
async def test_yahoo_429_trips_breaker_immediately() -> None:
    provider = _RateLimitProvider()
    agg = QuoteAggregator(providers_by_class={"HK_STOCK": [provider]})
    assert not agg._breaker.is_open(provider.name)
    res = await agg.get_live_quotes("HK_STOCK", ["00700", "09988"])
    assert res == {}
    assert provider.call_count == 1
    assert agg._breaker.is_open(provider.name)


def test_should_refresh_asset_zero_requests_when_closed() -> None:
    asset = Asset(
        id=uuid.uuid4(),
        asset_class="CN_STOCK",
        symbol="600519",
        name="贵州茅台",
        currency="CNY",
    )
    # Saturday 10:00 CST (02:00 UTC) -> CN_STOCK is closed; last close is Friday 15:05 CST
    sat_utc = datetime(2026, 12, 19, 2, 0, tzinfo=UTC)
    last_close = last_market_close_utc("CN_STOCK", sat_utc)
    assert last_close is not None

    post_close_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600519",
        name="贵州茅台",
        currency="CNY",
        price=Decimal("1500.00"),
        as_of=last_close + timedelta(minutes=1),
    )
    assert should_refresh_asset(asset, None, post_close_quote, sat_utc) is False

    pre_close_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600519",
        name="贵州茅台",
        currency="CNY",
        price=Decimal("1499.00"),
        as_of=last_close - timedelta(minutes=30),
    )
    assert should_refresh_asset(asset, None, pre_close_quote, sat_utc) is True


def test_should_refresh_qdii_follows_underlying_market() -> None:
    asset = Asset(
        id=uuid.uuid4(),
        asset_class="CN_QDII",
        symbol="012922",
        name="纳指QDII",
        currency="CNY",
    )
    cfg = QdiiValuationConfig(
        asset_id=asset.id,
        proxy_symbol="QQQ",
        proxy_market="US_STOCK",
        top10_holdings=[],
    )
    # Sunday 10:00 UTC -> US_STOCK closed
    sun_utc = datetime(2026, 12, 20, 10, 0, tzinfo=UTC)
    last_us_close = last_market_close_utc("US_STOCK", sun_utc)
    assert last_us_close is not None

    q = QuoteData(
        asset_class="CN_QDII",
        symbol="012922",
        name="纳指QDII",
        currency="CNY",
        price=Decimal("1.5000"),
        as_of=last_us_close + timedelta(minutes=2),
    )
    assert should_refresh_asset(asset, cfg, q, sun_utc) is False


def test_compute_cache_meta_modes() -> None:
    now = datetime.now(UTC)
    asset = Asset(
        id=uuid.uuid4(),
        asset_class="CN_STOCK",
        symbol="600519",
        name="贵州茅台",
        currency="CNY",
    )
    q = QuoteData(
        asset_class="CN_STOCK",
        symbol="600519",
        name="贵州茅台",
        currency="CNY",
        price=Decimal("1500.00"),
        as_of=now,
    )
    status_manual, _, _ = _compute_cache_meta(
        assets=[asset],
        quotes_by_asset_id={asset.id: q},
        now_utc=now,
        user_refresh_mode="manual_only",
        network_offline=False,
        refresh_timed_out=False,
    )
    assert status_manual == "manual_only"

    status_offline, _, _ = _compute_cache_meta(
        assets=[asset],
        quotes_by_asset_id={asset.id: q},
        now_utc=now,
        user_refresh_mode="auto",
        network_offline=True,
        refresh_timed_out=False,
    )
    assert status_offline == "offline"

    status_timeout, _, _ = _compute_cache_meta(
        assets=[asset],
        quotes_by_asset_id={asset.id: q},
        now_utc=now,
        user_refresh_mode="auto",
        network_offline=False,
        refresh_timed_out=True,
    )
    assert status_timeout == "stale"
