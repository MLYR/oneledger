import asyncio
from collections.abc import Sequence
from datetime import UTC, datetime
from decimal import Decimal

import pytest

from app.main import app
from app.schemas.market import FxRateOut, QuoteItemOut
from app.services.market.base import (
    BaseQuoteProvider,
    CircuitBreaker,
    QuoteAggregator,
    QuoteData,
    market_status_for,
)
from app.services.market.cn_equity import cn_symbol_to_eastmoney_secid, cn_symbol_to_sina_code
from app.services.market.cn_fund import parse_tiantian_jsonp
from app.services.market.crypto import normalize_crypto_base
from app.services.market.fx import FxService
from app.services.market.hk_us_equity import normalize_hk_code, to_yahoo_symbol


class _SlowSuccessProvider(BaseQuoteProvider):
    name = "slow_primary"

    def __init__(self, price: Decimal = Decimal("1500.50")) -> None:
        self.calls = 0
        self.price = price

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        self.calls += 1
        await asyncio.sleep(0.05)
        return {
            s: QuoteData(
                asset_class="CN_STOCK",
                symbol=s,
                name="贵州茅台",
                currency="CNY",
                price=self.price,
                source=self.name,
            )
            for s in symbols
        }


class _AlwaysFailProvider(BaseQuoteProvider):
    name = "broken_primary"

    def __init__(self) -> None:
        self.calls = 0

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        self.calls += 1
        raise RuntimeError("upstream timeout")


@pytest.mark.asyncio
async def test_quote_aggregator_singleflight_prevents_thundering_herd() -> None:
    provider = _SlowSuccessProvider()
    agg = QuoteAggregator(providers_by_class={"CN_STOCK": [provider]})

    results = await asyncio.gather(*(agg.get_live_quotes("CN_STOCK", ["600519"]) for _ in range(8)))
    assert provider.calls == 1
    assert all(r["600519"].price == Decimal("1500.50") for r in results)
    assert all(r["600519"].stale is False for r in results)


@pytest.mark.asyncio
async def test_quote_aggregator_failover_circuit_breaker_and_stale_fallback() -> None:
    broken = _AlwaysFailProvider()
    backup = _SlowSuccessProvider(price=Decimal("100.25"))
    backup.name = "healthy_backup"
    breaker = CircuitBreaker(failure_threshold=3, recovery_sec=60.0)
    agg = QuoteAggregator(providers_by_class={"CN_STOCK": [broken, backup]}, breaker=breaker)

    # 3 forced refreshes trip the breaker on broken_primary while succeeding via backup
    for _ in range(3):
        res = await agg.get_live_quotes("CN_STOCK", ["510300"], force_refresh=True)
        assert res["510300"].source == "healthy_backup"
        assert res["510300"].stale is False
    assert broken.calls == 3
    assert breaker.is_open("broken_primary") is True

    # Next call skips broken_primary entirely because circuit is open
    res4 = await agg.get_live_quotes("CN_STOCK", ["510300"], force_refresh=True)
    assert broken.calls == 3
    assert res4["510300"].price == Decimal("100.25")

    # Now make all providers fail -> aggregator returns cached quote marked stale=True
    agg.register("CN_STOCK", [_AlwaysFailProvider()])
    stale_res = await agg.get_live_quotes("CN_STOCK", ["510300"], force_refresh=True)
    assert stale_res["510300"].price == Decimal("100.25")
    assert stale_res["510300"].stale is True


def test_market_hours_awareness() -> None:
    # Tuesday 2026-12-15 02:30 UTC == 10:30 Asia/Shanghai (CN & HK open)
    tue_cn_open = datetime(2026, 12, 15, 2, 30, 0, tzinfo=UTC)
    assert market_status_for("CN_STOCK", tue_cn_open) == "open"
    assert market_status_for("HK_STOCK", tue_cn_open) == "open"
    assert market_status_for("CRYPTO", tue_cn_open) == "24x7"

    # Saturday -> CN/HK/US closed, Crypto still 24x7
    sat = datetime(2026, 12, 19, 15, 0, 0, tzinfo=UTC)
    assert market_status_for("CN_STOCK", sat) == "closed"
    assert market_status_for("HK_STOCK", sat) == "closed"
    assert market_status_for("US_STOCK", sat) == "closed"
    assert market_status_for("CRYPTO", sat) == "24x7"

    # Tuesday 2026-12-15 15:30 UTC == 10:30 EST (US open)
    tue_us_open = datetime(2026, 12, 15, 15, 30, 0, tzinfo=UTC)
    assert market_status_for("US_STOCK", tue_us_open) == "open"

    # Tuesday 2026-12-15 22:00 UTC == 17:00 EST (US after-hours extended)
    tue_us_ext = datetime(2026, 12, 15, 22, 0, 0, tzinfo=UTC)
    assert market_status_for("US_STOCK", tue_us_ext) == "extended"


def test_symbol_helpers_and_tiantian_jsonp_parser() -> None:
    assert cn_symbol_to_eastmoney_secid("600519") == "1.600519"
    assert cn_symbol_to_eastmoney_secid("510300") == "1.510300"
    assert cn_symbol_to_eastmoney_secid("000001") == "0.000001"
    assert cn_symbol_to_sina_code("600519") == "sh600519"
    assert cn_symbol_to_sina_code("000858") == "sz000858"

    assert normalize_hk_code("700") == "00700"
    assert to_yahoo_symbol("00700", "HK_STOCK") == "0700.HK"
    assert to_yahoo_symbol("AAPL", "US_STOCK") == "AAPL"
    assert normalize_crypto_base("BTC-USDT") == "BTC"
    assert normalize_crypto_base("ETHUSDT") == "ETH"

    jsonp = (
        'jsonpgz({"fundcode":"110011","name":"易方达中小盘","jzrq":"2026-12-14",'
        '"dwjz":"4.5120","gsz":"4.5680","gszzl":"1.24"});'
    )
    parsed = parse_tiantian_jsonp(jsonp)
    assert parsed is not None
    assert parsed["fundcode"] == "110011"
    assert parsed["dwjz"] == "4.5120"


@pytest.mark.asyncio
async def test_fx_identity_and_decimal_serialization_and_routes() -> None:
    fx = FxService()
    same = await fx.get_rate("CNY", "CNY")
    assert same is not None
    assert same.rate == Decimal("1.00000000")

    q_out = QuoteItemOut(
        asset_class="US_STOCK",
        symbol="AAPL",
        name="Apple Inc.",
        currency="USD",
        price=Decimal("228.4500"),
        prev_close=Decimal("225.0000"),
        change_amount=Decimal("3.4500"),
        change_pct=Decimal("1.53"),
        source="yahoo_us_stock",
        as_of=datetime.now(UTC),
    )
    q_json = q_out.model_dump(mode="json")
    assert q_json["price"] == "228.4500"
    assert isinstance(q_json["price"], str)

    fx_out = FxRateOut(
        base_currency="USD",
        quote_currency="CNY",
        rate=Decimal("7.24510000"),
        source="exchangerate_api",
        as_of=datetime.now(UTC),
    )
    assert fx_out.model_dump(mode="json")["rate"] == "7.24510000"

    paths = set(app.openapi()["paths"].keys())
    assert {"/api/v1/assets/search", "/api/v1/quotes/live", "/api/v1/fx/rates"}.issubset(paths)


@pytest.mark.asyncio
async def test_cn_fund_search_handles_null_fund_base_info_and_filters_options(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from app.services.market import cn_fund
    from app.services.market.cn_fund import TianTianFundProvider

    class _FakeResp:
        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict[str, object]:
            return {
                "ErrCode": 0,
                "Datas": [
                    {
                        "CODE": "012922",
                        "NAME": "易方达全球成长精选混合(QDII)人民币C",
                        "CATEGORY": 700,
                        "CATEGORYDESC": "基金",
                        "FundBaseInfo": {"FTYPE": "QDII-混合偏股"},
                    },
                    {
                        "CODE": "10012922",
                        "NAME": "科创50沽1月1050",
                        "CATEGORY": 1000,
                        "CATEGORYDESC": "期权",
                        "FundBaseInfo": None,
                    },
                ],
            }

    class _FakeClient:
        async def __aenter__(self) -> "_FakeClient":
            return self

        async def __aexit__(self, *_args: object) -> None:
            return None

        async def get(self, *_args: object, **_kwargs: object) -> _FakeResp:
            return _FakeResp()

    monkeypatch.setattr(cn_fund, "build_http_client", lambda **_kwargs: _FakeClient())
    results = await TianTianFundProvider().search_assets("012922")
    assert len(results) == 1
    assert results[0].symbol == "012922"
    assert results[0].asset_class == "CN_QDII"
    assert results[0].name == "易方达全球成长精选混合(QDII)人民币C"
