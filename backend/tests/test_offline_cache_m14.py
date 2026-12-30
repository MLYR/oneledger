"""M14 unit tests: offline-first quote cache, batching, 429 breaker, closed-market sync."""

import asyncio
import uuid
from collections.abc import Sequence
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest

from app.db.models.investment import Asset, QdiiValuationConfig
from app.db.models.market import AssetPriceDaily, FxRateDaily
from app.services.market.base import (
    BaseQuoteProvider,
    QuoteAggregator,
    QuoteData,
)
from app.services.market.fx import FxRateData, FxService
from app.services.market.qdii_valuation import QdiiValuationService
from app.services.market.quote_cache import last_market_close_utc
from app.services.market.quote_scheduler import should_refresh_asset
from app.services.market.quote_sync import _compute_cache_meta
from app.services.market.registry import get_quote_aggregator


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


@pytest.mark.asyncio
async def test_fx_service_coalesces_concurrent_force_refresh(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    fx = FxService()
    calls = 0

    async def _fake_er(base: str, quote: str) -> FxRateData:
        nonlocal calls
        calls += 1
        await asyncio.sleep(0.05)
        return FxRateData(
            base_currency=base,
            quote_currency=quote,
            rate=Decimal("7.10000000"),
            source="stub_fx",
            stale=False,
            as_of=datetime.now(UTC),
        )

    monkeypatch.setattr(fx, "_fetch_exchangerate_api", _fake_er)
    results = await asyncio.gather(
        *(fx.get_rate("USD", "CNY", force_refresh=True) for _ in range(6))
    )
    assert calls == 1
    assert all(r is not None and r.rate == Decimal("7.10000000") for r in results)

    # Sequential force_refresh must still hit upstream again
    second = await fx.get_rate("USD", "CNY", force_refresh=True)
    assert second is not None
    assert calls == 2


class _CountingBatchProvider(BaseQuoteProvider):
    name = "counting_batch"
    supports_batch = True
    batch_size = 2

    def __init__(self, asset_class: str, delay_sec: float = 0.05) -> None:
        self.asset_class = asset_class
        self.delay_sec = delay_sec
        self.calls: list[list[str]] = []

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        batch = list(symbols)
        self.calls.append(batch)
        await asyncio.sleep(self.delay_sec)
        now = datetime.now(UTC)
        return {
            s: QuoteData(
                asset_class=self.asset_class,
                symbol=s,
                name=s,
                currency="USD" if self.asset_class == "US_STOCK" else "CNY",
                price=Decimal("105.00"),
                prev_close=Decimal("100.00"),
                source=self.name,
                trade_date=now.date(),
                as_of=now,
            )
            for s in batch
        }


@pytest.mark.asyncio
async def test_quote_aggregator_coalesces_concurrent_force_refresh_and_parallel_chunks() -> None:
    provider = _CountingBatchProvider("CN_STOCK", delay_sec=0.05)
    agg = QuoteAggregator(providers_by_class={"CN_STOCK": [provider]})

    # 4 overlapping concurrent force_refresh callers coalesce into 1 upstream chunk
    results = await asyncio.gather(
        *(
            agg.get_live_quotes("CN_STOCK", ["600519", "600666"], force_refresh=True)
            for _ in range(4)
        )
    )
    assert len(provider.calls) == 1
    assert all(len(r) == 2 for r in results)

    # Sequential force_refresh still refreshes upstream; 6 syms with batch_size=2 run in parallel
    provider.calls.clear()
    t0 = asyncio.get_running_loop().time()
    seq_res = await agg.get_live_quotes(
        "CN_STOCK",
        ["600519", "600666", "600777", "000001", "000002", "300308"],
        force_refresh=True,
    )
    elapsed = asyncio.get_running_loop().time() - t0
    assert len(seq_res) == 6
    assert len(provider.calls) == 3
    assert elapsed < 0.12


class _FakeScalarResult:
    def __init__(self, items: list[Any]) -> None:
        self._items = items

    def scalars(self) -> "_FakeScalarResult":
        return self

    def all(self) -> list[Any]:
        return self._items


class _FakeQdiiBatchSession:
    def __init__(
        self,
        cfgs: list[QdiiValuationConfig],
        navs: list[AssetPriceDaily],
        fx_rows: list[FxRateDaily],
    ) -> None:
        self._cfgs = cfgs
        self._navs = navs
        self._fx_rows = fx_rows

    async def execute(self, stmt: Any) -> _FakeScalarResult:
        sql = str(stmt)
        if "qdii_valuation_config" in sql:
            return _FakeScalarResult(self._cfgs)
        if "asset_prices_daily" in sql:
            return _FakeScalarResult(self._navs)
        if "fx_rates_daily" in sql:
            return _FakeScalarResult(self._fx_rows)
        return _FakeScalarResult([])


class _CountingFxService(FxService):
    def __init__(self) -> None:
        super().__init__()
        self.calls: list[tuple[str, str]] = []

    async def get_rate(
        self,
        base_currency: str,
        quote_currency: str,
        *,
        force_refresh: bool = False,
        cache_only: bool = False,
    ) -> FxRateData | None:
        self.calls.append((base_currency, quote_currency))
        return FxRateData(
            base_currency=base_currency,
            quote_currency=quote_currency,
            rate=Decimal("7.10000000"),
            source="stub_fx",
            stale=False,
            as_of=datetime.now(UTC),
        )


@pytest.mark.asyncio
async def test_qdii_batch_deduplicates_constituents_and_fx_across_funds() -> None:
    us_provider = _CountingBatchProvider("US_STOCK", delay_sec=0.01)
    us_provider.batch_size = 50
    cn_provider = _CountingBatchProvider("CN_STOCK", delay_sec=0.01)
    cn_provider.batch_size = 50
    agg = QuoteAggregator(
        providers_by_class={"US_STOCK": [us_provider], "CN_STOCK": [cn_provider]}
    )
    fx = _CountingFxService()
    svc = QdiiValuationService(agg, fx)

    a1 = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="012922", name="全球成长", currency="CNY"
    )
    a2 = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="014002", name="智能科技", currency="CNY"
    )
    a3 = Asset(
        id=uuid.uuid4(),
        asset_class="CN_QDII",
        symbol="019450",
        name="摩根欧洲动力策略股票(QDII)C",
        currency="CNY",
    )
    cfgs = [
        QdiiValuationConfig(
            asset_id=a1.id,
            mode="auto",
            equity_ratio=Decimal("0.9000"),
            fx_pair="USDCNY",
            report_quarter="2026Q3",
            top10_holdings=[
                {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.10"},
                {"symbol": "MSFT", "market": "US_STOCK", "weight": "0.10"},
                {"symbol": "300308.SZ", "market": "CN_STOCK", "weight": "0.05"},
            ],
        ),
        QdiiValuationConfig(
            asset_id=a2.id,
            mode="auto",
            equity_ratio=Decimal("0.9000"),
            fx_pair="USDCNY",
            report_quarter="2026Q3",
            top10_holdings=[
                {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.12"},
                {"symbol": "AMD", "market": "US_STOCK", "weight": "0.08"},
                {"symbol": "300308.SZ", "market": "CN_STOCK", "weight": "0.05"},
            ],
        ),
    ]
    prev_day = date.today() - timedelta(days=2)
    navs = [
        AssetPriceDaily(
            asset_id=a.id,
            trade_date=prev_day,
            close_price=Decimal("2.0000"),
            is_estimated=False,
            source="eastmoney_fund_nav",
        )
        for a in (a1, a2, a3)
    ]
    fx_rows = [
        FxRateDaily(
            base_currency="USD",
            quote_currency="CNY",
            rate_date=prev_day,
            rate=Decimal("7.10000000"),
            source="stub_fx",
            fetched_at=datetime.now(UTC),
        )
    ]
    fake_db = _FakeQdiiBatchSession(cfgs, navs, fx_rows)

    res = await svc.estimate_qdii_quotes_batch(
        fake_db,  # type: ignore[arg-type]
        [a1, a2, a3],
        force_refresh=True,
        skip_bootstrap=True,
    )
    assert set(res.keys()) == {a1.id, a2.id, a3.id}
    assert fx.calls == [("USD", "CNY")]
    # Single deduplicated union batch per market (including VGK preset for 019450)
    assert us_provider.calls == [["AMD", "MSFT", "NVDA", "VGK"]]
    assert cn_provider.calls == [["300308.SZ"]]


def test_registry_prefers_sina_for_cn_and_hk() -> None:
    agg = get_quote_aggregator()
    cn_names = [p.name for p in agg._providers["CN_STOCK"]]
    hk_names = [p.name for p in agg._providers["HK_STOCK"]]
    assert cn_names[0] == "sina_cn"
    assert hk_names[0] == "sina_hk"
    assert hk_names.index("sina_hk") < hk_names.index("yahoo_hk_stock")


@pytest.mark.asyncio
async def test_persist_closed_equity_bars_writes_close_and_skips_holiday(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from app.services.market import quote_sync

    # Mon 2026-12-21 16:00 CST (08:00 UTC) -> CN_STOCK closed; last close 15:05 CST
    now_utc = datetime(2026, 12, 21, 8, 0, tzinfo=UTC)
    a_closed = Asset(
        id=uuid.uuid4(), asset_class="CN_STOCK", symbol="600666", name="奥瑞德", currency="CNY"
    )
    a_holiday = Asset(
        id=uuid.uuid4(), asset_class="CN_STOCK", symbol="600777", name="新潮能源", currency="CNY"
    )
    quotes = {
        a_closed.id: QuoteData(
            asset_class="CN_STOCK",
            symbol="600666",
            name="奥瑞德",
            currency="CNY",
            price=Decimal("2.75"),
            prev_close=Decimal("2.72"),
            stale=False,
            is_estimated=False,
            source="sina_cn",
            as_of=now_utc - timedelta(minutes=5),
            trade_date=date(2026, 12, 21),
        ),
        a_holiday.id: QuoteData(
            asset_class="CN_STOCK",
            symbol="600777",
            name="新潮能源",
            currency="CNY",
            price=Decimal("3.95"),
            prev_close=Decimal("3.95"),
            stale=False,
            is_estimated=False,
            source="sina_cn",
            as_of=now_utc - timedelta(minutes=5),
            trade_date=date(2026, 12, 18),  # prior session -> holiday guard must skip
        ),
    }

    recalc_calls: list[set[date]] = []

    async def _fake_recalc(_db: Any, *, affected_dates: set[date], **_kwargs: Any) -> int:
        recalc_calls.append(set(affected_dates))
        return 1

    monkeypatch.setattr(quote_sync, "trigger_snapshot_recalc_for_bars", _fake_recalc)

    class _FakeBarDb:
        def __init__(self) -> None:
            self.upserts = 0
            self.flushed = False

        async def execute(self, stmt: Any) -> _FakeScalarResult:
            if str(stmt).startswith("INSERT"):
                self.upserts += 1
            return _FakeScalarResult([])

        async def flush(self) -> None:
            self.flushed = True

    fake_db = _FakeBarDb()
    written = await quote_sync._persist_closed_equity_bars_and_recalc(
        fake_db,  # type: ignore[arg-type]
        [a_closed, a_holiday],
        quotes,
        now_utc,
    )
    assert written == 1
    assert fake_db.upserts == 1
    assert fake_db.flushed is True
    assert recalc_calls == [{date(2026, 12, 21)}]


@pytest.mark.asyncio
async def test_expected_latest_qdii_nav_date_and_lagging_refresh(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from app.services.market import quote_sync
    from app.services.market.base import DailyBar

    # Mon 2026-12-21 20:30 CST -> expects Fri 2026-12-18 NAV
    mon_utc = datetime(2026, 12, 21, 12, 30, tzinfo=UTC)
    assert quote_sync.expected_latest_qdii_nav_date(mon_utc) == date(2026, 12, 18)
    # Sat 2026-12-19 10:00 CST -> expects Thu 2026-12-17 NAV (Fri publishes Mon)
    sat_utc = datetime(2026, 12, 19, 2, 0, tzinfo=UTC)
    assert quote_sync.expected_latest_qdii_nav_date(sat_utc) == date(2026, 12, 17)

    a_lag = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="012922", name="易方达", currency="CNY"
    )
    recalc_calls: list[set[date]] = []

    async def _fake_recalc(_db: Any, *, affected_dates: set[date], **_kwargs: Any) -> int:
        recalc_calls.append(set(affected_dates))
        return 1

    monkeypatch.setattr(quote_sync, "trigger_snapshot_recalc_for_bars", _fake_recalc)

    class _StubNav:
        async def fetch_daily_history(self, symbol: str, days: int = 5) -> list[DailyBar]:
            assert symbol == "012922"
            return [
                DailyBar(trade_date=date(2026, 12, 17), close_price=Decimal("3.0520")),
                DailyBar(
                    trade_date=date(2026, 12, 18),
                    close_price=Decimal("3.0946"),
                    prev_close=Decimal("3.0520"),
                ),
            ]

    class _FakeNavDb:
        def __init__(self) -> None:
            self.upserts = 0
            self.flushed = False

        async def execute(self, stmt: Any) -> Any:
            if str(stmt).startswith("INSERT"):
                self.upserts += 1
                return _FakeScalarResult([])

            class _PairResult:
                def all(self) -> list[tuple[uuid.UUID, date]]:
                    return [(a_lag.id, date(2026, 12, 17))]

            return _PairResult()

        async def flush(self) -> None:
            self.flushed = True

    invalidated: list[str | None] = []

    class _SpyQdiiSvc:
        def invalidate(self, symbol: str | None = None) -> None:
            invalidated.append(symbol)

    db = _FakeNavDb()
    written = await quote_sync._refresh_lagging_qdii_official_navs(
        db,  # type: ignore[arg-type]
        qdii_assets=[a_lag],
        qdii_service=_SpyQdiiSvc(),  # type: ignore[arg-type]
        now_utc=mon_utc,
        nav_provider=_StubNav(),  # type: ignore[arg-type]
    )
    assert written == 1
    assert db.upserts == 1
    assert db.flushed is True
    assert invalidated == ["012922"]
    assert recalc_calls == [{date(2026, 12, 18)}]


def test_expected_latest_fund_nav_date_for_cn_fund_and_qdii() -> None:
    from app.services.market.history_backfill import expected_latest_fund_nav_date

    # 周三晚 20:30 CST：CN_FUND 预期当日，CN_QDII 预期前一日（T+1 公布）
    wed_utc = datetime(2026, 12, 30, 12, 30, tzinfo=UTC)
    assert expected_latest_fund_nav_date("CN_FUND", wed_utc) == date(2026, 12, 30)
    assert expected_latest_fund_nav_date("CN_QDII", wed_utc) == date(2026, 12, 29)
    # 周六上午 10:00 CST：CN_FUND 预期周五，CN_QDII 预期周四
    sat_utc = datetime(2026, 12, 19, 2, 0, tzinfo=UTC)
    assert expected_latest_fund_nav_date("CN_FUND", sat_utc) == date(2026, 12, 18)
    assert expected_latest_fund_nav_date("CN_QDII", sat_utc) == date(2026, 12, 17)


@pytest.mark.asyncio
async def test_find_lagging_fund_assets_skips_settled() -> None:
    from app.services.market.history_backfill import find_lagging_fund_assets

    wed_utc = datetime(2026, 12, 30, 12, 30, tzinfo=UTC)
    qdii_ok = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="012922", name="QDII已出", currency="CNY"
    )
    qdii_lag = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="021842", name="QDII滞后", currency="CNY"
    )
    fund_ok = Asset(
        id=uuid.uuid4(), asset_class="CN_FUND", symbol="110011", name="公募已出", currency="CNY"
    )
    fund_lag = Asset(
        id=uuid.uuid4(), asset_class="CN_FUND", symbol="000001", name="公募滞后", currency="CNY"
    )

    class _FakeDb:
        def __init__(self) -> None:
            self.step = 0

        async def execute(self, _stmt: Any) -> Any:
            self.step += 1
            if self.step == 1:
                return _FakeScalarResult([qdii_ok, qdii_lag, fund_ok, fund_lag])

            class _PairResult:
                def all(self) -> list[tuple[uuid.UUID, date]]:
                    return [
                        (qdii_ok.id, date(2026, 12, 29)),
                        (qdii_lag.id, date(2026, 12, 28)),
                        (fund_ok.id, date(2026, 12, 30)),
                        (fund_lag.id, date(2026, 12, 29)),
                    ]

            return _PairResult()

    lagging = await find_lagging_fund_assets(_FakeDb(), now_utc=wed_utc)  # type: ignore[arg-type]
    assert {a.symbol for a in lagging} == {"021842", "000001"}


@pytest.mark.asyncio
async def test_fund_nav_evening_poll_skips_when_all_settled_or_breaker_open(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from contextlib import asynccontextmanager

    from app.jobs import scheduler as sched_mod
    from app.services.market.history_backfill import MultiMarketBackfillSummary

    class _NoopDb:
        async def commit(self) -> None:
            pass

    @asynccontextmanager
    async def _fake_session() -> Any:
        yield _NoopDb()

    monkeypatch.setattr(sched_mod, "AsyncSessionLocal", _fake_session)

    async def _not_manual(_db: Any) -> bool:
        return False

    monkeypatch.setattr(sched_mod, "is_global_manual_only", _not_manual)

    tracked: list[tuple[str, str, dict[str, Any]]] = []

    async def _capture_job(job_id: str, runner: Any, **_kwargs: Any) -> None:
        status, msg, ctx = await runner()
        tracked.append((job_id, status, ctx))

    # scheduler.py 以别名 _run_tracked_job 导入
    monkeypatch.setattr(sched_mod, "_run_tracked_job", _capture_job)

    backfill_calls: list[dict[str, Any]] = []

    async def _fake_backfill(_db: Any, **kwargs: Any) -> MultiMarketBackfillSummary:
        backfill_calls.append(kwargs)
        return MultiMarketBackfillSummary(
            assets_scanned=len(kwargs.get("asset_ids") or []),
            bars_upserted=5,
            estimated_overwritten=0,
            prices_corrected=0,
            affected_dates={date(2026, 12, 29)},
        )

    monkeypatch.setattr(sched_mod, "backfill_all_active_asset_bars", _fake_backfill)

    class _StubBreaker:
        def __init__(self, opened: bool) -> None:
            self._opened = opened

        def is_open(self) -> bool:
            return self._opened

    class _StubAgg:
        def __init__(self, opened: bool) -> None:
            self.network_breaker = _StubBreaker(opened)

    # 1) 熔断开启：跳过且零调用 backfill
    monkeypatch.setattr(sched_mod, "get_quote_aggregator", lambda: _StubAgg(True))
    await sched_mod._run_fund_nav_evening_poll_job()
    assert backfill_calls == []
    assert tracked[-1][1] == "skipped"

    # 2) 全部基金已结算：跳过且零调用 backfill
    monkeypatch.setattr(sched_mod, "get_quote_aggregator", lambda: _StubAgg(False))

    async def _no_lagging(_db: Any) -> list[Asset]:
        return []

    monkeypatch.setattr(sched_mod, "find_lagging_fund_assets", _no_lagging)
    await sched_mod._run_fund_nav_evening_poll_job()
    assert backfill_calls == []
    assert tracked[-1][1] == "skipped"

    # 3) 仅存在 1 只滞后基金：仅扫描该标的并触发缓存刷新
    lag_asset = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="021842", name="国富", currency="CNY"
    )

    async def _one_lagging(_db: Any) -> list[Asset]:
        return [lag_asset]

    async def _fake_recalc(_db: Any, *, affected_dates: set[date]) -> int:
        assert affected_dates == {date(2026, 12, 29)}
        return 1

    refreshed: list[list[str]] = []

    async def _fake_refresh(_db: Any, assets: Sequence[Asset]) -> None:
        refreshed.append([a.symbol for a in assets])

    monkeypatch.setattr(sched_mod, "find_lagging_fund_assets", _one_lagging)
    monkeypatch.setattr(sched_mod, "trigger_snapshot_recalc_for_bars", _fake_recalc)
    monkeypatch.setattr(sched_mod, "_refresh_fund_caches_after_backfill", _fake_refresh)

    await sched_mod._run_fund_nav_evening_poll_job()
    assert len(backfill_calls) == 1
    assert backfill_calls[0]["asset_ids"] == [lag_asset.id]
    assert backfill_calls[0]["max_concurrency"] == 2
    assert backfill_calls[0]["request_gap_sec"] == 0.35
    assert refreshed == [["021842"]]
    assert tracked[-1][1] == "success"


@pytest.mark.asyncio
async def test_scheduler_registers_balanced_nav_backfill_and_evening_poll() -> None:
    from app.jobs import scheduler as sched_mod

    try:
        sched_mod.start_scheduler()
        job_ids = {j.id for j in sched_mod.scheduler.get_jobs()}
        assert "official_nav_backfill_0930" in job_ids
        assert "official_nav_backfill_1530" in job_ids
        assert "official_nav_backfill_2330" in job_ids
        assert "fund_nav_evening_poll" in job_ids
        for removed in ("1800", "1930", "2030", "2100", "2200"):
            assert f"official_nav_backfill_{removed}" not in job_ids
        poll_job = sched_mod.scheduler.get_job("fund_nav_evening_poll")
        assert poll_job is not None
        trigger_str = str(poll_job.trigger)
        assert "18-22" in trigger_str
        assert "0,30" in trigger_str
    finally:
        sched_mod.scheduler.remove_all_jobs()
        sched_mod.stop_scheduler()
