import uuid
from collections.abc import Sequence
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any

import pytest

from app.db.models.investment import Asset, QdiiValuationConfig
from app.db.models.market import AssetPriceDaily
from app.main import app
from app.schemas.market import QdiiValuationConfigOut, QuoteItemOut
from app.services.market.base import BaseQuoteProvider, DailyBar, QuoteAggregator, QuoteData
from app.services.market.cn_fund import EastMoneyFundNavProvider
from app.services.market.fx import FxRateData, FxService
from app.services.market.qdii_holdings import (
    date_str_to_quarter,
    merge_quarterly_and_full_holdings,
    normalize_holding_symbol_and_market,
    parse_eastmoney_jjcc_all_tables,
    parse_eastmoney_jjcc_html,
    parse_eastmoney_jjcc_rows,
    parse_eastmoney_jjcc_years,
)
from app.services.market.qdii_presets import resolve_qdii_preset
from app.services.market.qdii_valuation import (
    QdiiValuationService,
    backfill_official_fund_navs,
    compute_tier1_estimate,
    compute_tier2_estimate,
)


class _StubQuoteProvider(BaseQuoteProvider):
    name = "stub_provider"

    def __init__(self, quotes: dict[str, QuoteData]) -> None:
        self._quotes = quotes

    async def fetch_live_quotes(self, symbols: Sequence[str]) -> dict[str, QuoteData]:
        return {s: self._quotes[s] for s in symbols if s in self._quotes}


class _StubNavProvider(EastMoneyFundNavProvider):
    def __init__(self, bars_by_symbol: dict[str, list[DailyBar]]) -> None:
        self._bars = bars_by_symbol

    async def fetch_daily_history(self, symbol: str, days: int = 30) -> list[DailyBar]:
        return self._bars.get(symbol, [])[-days:]


class _StubFxService(FxService):
    def __init__(self, rate: Decimal) -> None:
        super().__init__()
        self._rate = rate

    async def get_rate(
        self, base_currency: str, quote_currency: str, *, force_refresh: bool = False
    ) -> FxRateData | None:
        return FxRateData(
            base_currency=base_currency.upper(),
            quote_currency=quote_currency.upper(),
            rate=self._rate,
            source="stub_fx",
            stale=False,
            as_of=datetime.now(UTC),
        )


def test_qdii_preset_resolution_exact_and_keyword() -> None:
    p1 = resolve_qdii_preset("270042")
    assert p1 is not None
    assert p1.proxy_symbol == "QQQ"
    assert p1.proxy_market == "US_STOCK"
    assert p1.fx_pair == "USDCNY"

    p2 = resolve_qdii_preset("012348")
    assert p2 is not None
    assert p2.proxy_symbol == "03033"
    assert p2.proxy_market == "HK_STOCK"
    assert p2.fx_pair == "HKDCNY"

    # Unknown fund code falls back to keyword match on name
    p3 = resolve_qdii_preset("999999", "某某标普500指数联接A(QDII)")
    assert p3 is not None
    assert p3.proxy_symbol == "SPY"

    # European equity QDII falls back to VGK + USDCNY
    p4 = resolve_qdii_preset("019450", "摩根欧洲动力策略股票(QDII)C")
    assert p4 is not None
    assert p4.proxy_symbol == "VGK"
    assert p4.fx_pair == "USDCNY"

    # Unrelated active fund returns None
    assert resolve_qdii_preset("888888", "某某全球精选主动混合QDII") is None


def test_tier1_and_tier2_exact_decimal_formulas() -> None:
    # Tier 1: last_nav=2.0000, proxy=+2%, equity_ratio=0.95, fx=+0.5%
    # r_est = 0.02 * 0.95 + 0.005 = 0.024 -> est_price = 2.0480, pct = 2.40%
    est, diff, pct = compute_tier1_estimate(
        last_nav=Decimal("2.0000"),
        proxy_return=Decimal("0.02"),
        equity_ratio=Decimal("0.95"),
        fx_return=Decimal("0.005"),
    )
    assert est == Decimal("2.0480")
    assert diff == Decimal("0.0480")
    assert pct == Decimal("2.40")

    # Tier 2: weights [0.10 (+10%), 0.30 (-2%)] -> normalized = (0.01 - 0.006)/0.40 = 0.01 (+1%)
    # r_est = 0.01 * 0.90 + (-0.002) = 0.007 -> est = 1.5000 * 1.007 = 1.5105
    res = compute_tier2_estimate(
        last_nav=Decimal("1.5000"),
        weighted_returns=[(Decimal("0.10"), Decimal("0.10")), (Decimal("0.30"), Decimal("-0.02"))],
        equity_ratio=Decimal("0.90"),
        fx_return=Decimal("-0.002"),
    )
    assert res is not None
    est2, diff2, pct2 = res
    assert est2 == Decimal("1.5105")
    assert diff2 == Decimal("0.0105")
    assert pct2 == Decimal("0.70")

    assert (
        compute_tier2_estimate(
            last_nav=Decimal("1.5000"),
            weighted_returns=[],
            equity_ratio=Decimal("0.90"),
            fx_return=Decimal("0"),
        )
        is None
    )


def test_parse_eastmoney_jjcc_html_and_symbol_normalization() -> None:
    assert date_str_to_quarter("2026-09-30") == "2026Q3"
    assert date_str_to_quarter("2026-12-31") == "2026Q4"
    assert normalize_holding_symbol_and_market("NVDA.O") == ("NVDA", "US_STOCK")
    assert normalize_holding_symbol_and_market("00700.HK") == ("00700", "HK_STOCK")
    assert normalize_holding_symbol_and_market("700") == ("00700", "HK_STOCK")
    assert normalize_holding_symbol_and_market("600519") == ("600519.SH", "CN_STOCK")

    sample_js = (
        'var apidata={ content:"<div><label>截止至：2026-09-30</label>'
        "<table><thead><tr><th>序号</th><th>股票代码</th><th>股票名称</th><th>占净值比例</th></tr></thead>"
        "<tbody>"
        "<tr><td>1</td><td>NVDA.O</td><td>英伟达</td><td>9.50%</td></tr>"
        "<tr><td>2</td><td>AAPL.O</td><td>苹果</td><td>8.25%</td></tr>"
        "<tr><td>3</td><td>00700</td><td>腾讯控股</td><td>5.10%</td></tr>"
        "</tbody></table></div>\",arryear:[2026]};"
    )
    quarter, holdings = parse_eastmoney_jjcc_html(sample_js)
    assert quarter == "2026Q3"
    assert len(holdings) == 3
    assert holdings[0].symbol == "NVDA"
    assert holdings[0].market == "US_STOCK"
    assert holdings[0].weight == Decimal("0.0950")
    assert holdings[2].symbol == "00700"
    assert holdings[2].market == "HK_STOCK"


@pytest.mark.asyncio
async def test_qdii_service_three_tier_priority_and_fallback() -> None:
    us_provider = _StubQuoteProvider(
        {
            "QQQ": QuoteData(
                asset_class="US_STOCK",
                symbol="QQQ",
                name="Invesco QQQ",
                currency="USD",
                price=Decimal("510.00"),
                prev_close=Decimal("500.00"),  # +2.00%
                source="stub_us",
            ),
            "NVDA": QuoteData(
                asset_class="US_STOCK",
                symbol="NVDA",
                name="NVIDIA",
                currency="USD",
                price=Decimal("105.00"),
                prev_close=Decimal("100.00"),  # +5.00%
                source="stub_us",
            ),
            "MSFT": QuoteData(
                asset_class="US_STOCK",
                symbol="MSFT",
                name="Microsoft",
                currency="USD",
                price=Decimal("202.00"),
                prev_close=Decimal("200.00"),  # +1.00%
                source="stub_us",
            ),
        }
    )
    nav_provider = _StubNavProvider(
        {
            "270042": [
                DailyBar(trade_date=date(2026, 12, 11), close_price=Decimal("4.9500")),
                DailyBar(
                    trade_date=date(2026, 12, 14),
                    close_price=Decimal("5.0000"),
                    prev_close=Decimal("4.9500"),
                ),
            ],
            "888888": [
                DailyBar(trade_date=date(2026, 12, 11), close_price=Decimal("1.9800")),
                DailyBar(
                    trade_date=date(2026, 12, 14),
                    close_price=Decimal("2.0000"),
                    prev_close=Decimal("1.9800"),
                ),
            ],
        }
    )
    agg = QuoteAggregator(providers_by_class={"US_STOCK": [us_provider]})
    svc = QdiiValuationService(agg, _StubFxService(Decimal("7.25")), nav_provider=nav_provider)

    # Tier 1: built-in preset for 270042 -> QQQ (+2% * 0.93 = +1.86%) -> 5.0000 * 1.0186 = 5.0930
    q1 = await svc.estimate_qdii_quote(symbol="270042", name="广发纳指100A")
    assert q1 is not None
    assert q1.is_estimated is True
    assert q1.valuation_tier == "tier1_proxy_index"
    assert q1.price == Decimal("5.0930")
    assert q1.nav_date == date(2026, 12, 14)

    # Tier 2: active QDII with top-10 holdings (equal 0.08/0.08 -> +3% * 0.90 = +2.70%)
    cfg_top10 = QdiiValuationConfig(
        asset_id=uuid.uuid4(),
        mode="top10_holdings",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.0800"},
            {"symbol": "MSFT", "market": "US_STOCK", "weight": "0.0800"},
        ],
    )
    q2 = await svc.estimate_qdii_quote(symbol="888888", name="主动精选QDII", config=cfg_top10)
    assert q2 is not None
    assert q2.is_estimated is True
    assert q2.valuation_tier == "tier2_top10_holdings"
    assert q2.price == Decimal("2.0540")
    assert "2026Q3" in (q2.valuation_detail or "")

    # Tier 3: no preset and no top-10 holdings -> falls back to official NAV (is_estimated=False)
    q3 = await svc.estimate_qdii_quote(symbol="888888", name="主动精选QDII", config=None)
    assert q3 is not None
    assert q3.is_estimated is False
    assert q3.valuation_tier == "tier3_official_nav"
    assert q3.price == Decimal("2.0000")
    assert q3.nav_date == date(2026, 12, 14)


class _FakeScalarResult:
    def __init__(self, items: list[Any]) -> None:
        self._items = items

    def scalars(self) -> "_FakeScalarResult":
        return self

    def all(self) -> list[Any]:
        return self._items


class _FakeBackfillSession:
    """Minimal AsyncSession double for verifying T+1/T+2 backfill overwrite & cascade hook."""

    def __init__(
        self,
        assets: list[Asset],
        existing_prices: list[AssetPriceDaily],
        holder_user_ids: list[uuid.UUID],
    ) -> None:
        self._assets = assets
        self._existing_prices = existing_prices
        self._holder_user_ids = holder_user_ids
        self.upserts: list[Any] = []
        self.committed = False
        self._select_step = 0

    async def execute(self, stmt: Any) -> _FakeScalarResult:
        sql_str = str(stmt)
        if sql_str.startswith("INSERT"):
            self.upserts.append(stmt)
            return _FakeScalarResult([])
        if self._select_step == 0:
            self._select_step += 1
            return _FakeScalarResult(self._assets)
        if self._select_step == 1:
            self._select_step += 1
            return _FakeScalarResult(self._existing_prices)
        return _FakeScalarResult(self._holder_user_ids)

    async def commit(self) -> None:
        self.committed = True


@pytest.mark.asyncio
async def test_backfill_official_nav_overwrites_estimated_and_triggers_recalc() -> None:
    asset_id = uuid.uuid4()
    user_id = uuid.uuid4()
    asset = Asset(
        id=asset_id,
        asset_class="CN_QDII",
        symbol="270042",
        name="广发纳指100A",
        currency="CNY",
    )
    existing = [
        AssetPriceDaily(
            asset_id=asset_id,
            trade_date=date(2026, 12, 11),
            close_price=Decimal("4.9000"),
            is_estimated=False,
            source="eastmoney_fund_nav",
        ),
        AssetPriceDaily(
            asset_id=asset_id,
            trade_date=date(2026, 12, 14),
            close_price=Decimal("5.0900"),
            is_estimated=True,
            source="qdii_tier1:yahoo_us_stock",
        ),
    ]
    nav_provider = _StubNavProvider(
        {
            "270042": [
                # Official NAV on 12-11 revised from 4.9000 -> 4.9100
                DailyBar(trade_date=date(2026, 12, 11), close_price=Decimal("4.9100")),
                # Official T+1 NAV arrives for 12-14, replacing estimated 5.0900
                DailyBar(
                    trade_date=date(2026, 12, 14),
                    close_price=Decimal("5.0750"),
                    prev_close=Decimal("4.9100"),
                ),
            ]
        }
    )
    triggered: list[tuple[uuid.UUID, date]] = []

    async def _fake_recalc(_db: Any, uid: uuid.UUID, td: date) -> bool:
        triggered.append((uid, td))
        return True

    fake_db = _FakeBackfillSession([asset], existing, [user_id])
    summary = await backfill_official_fund_navs(
        fake_db,  # type: ignore[arg-type]
        days=5,
        nav_provider=nav_provider,
        recalc_hook=_fake_recalc,
    )
    assert fake_db.committed is True
    assert summary.assets_scanned == 1
    assert summary.bars_upserted == 2
    assert summary.estimated_overwritten == 1
    assert summary.prices_corrected == 1
    assert summary.snapshots_triggered == 2
    assert set(triggered) == {(user_id, date(2026, 12, 11)), (user_id, date(2026, 12, 14))}


def test_qdii_routes_and_decimal_schema_serialization() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/assets/{asset_id}/qdii-config" in paths
    assert "/api/v1/assets/{asset_id}/qdii-config/refresh-top10" in paths
    assert "/api/v1/assets/qdii/backfill" in paths

    cfg_out = QdiiValuationConfigOut(
        asset_id=uuid.uuid4(),
        symbol="270042",
        name="广发纳指100A",
        mode="proxy_index",
        proxy_symbol="QQQ",
        proxy_market="US_STOCK",
        equity_ratio=Decimal("0.9300"),
        fx_pair="USDCNY",
    )
    dumped = cfg_out.model_dump(mode="json")
    assert dumped["equity_ratio"] == "0.9300"
    assert isinstance(dumped["equity_ratio"], str)

    quote_out = QuoteItemOut(
        asset_class="CN_QDII",
        symbol="270042",
        name="广发纳指100A",
        currency="CNY",
        price=Decimal("5.0930"),
        is_estimated=True,
        source="qdii_tier1:yahoo_us_stock",
        as_of=datetime.now(UTC),
        valuation_tier="tier1_proxy_index",
        valuation_detail="指数映射 QQQ (仓位 93%)",
        nav_date=date(2026, 12, 14),
    )
    q_dump = quote_out.model_dump(mode="json")
    assert q_dump["price"] == "5.0930"
    assert q_dump["is_estimated"] is True
    assert q_dump["valuation_tier"] == "tier1_proxy_index"
    assert q_dump["nav_date"] == "2026-12-14"


def test_parse_eastmoney_jjcc_rows_preserves_unify_mkt_and_flags_foreign_spans() -> None:
    sample_js = (
        'var apidata={ content:"<div><label>截止至：2026-09-30</label>'
        "<table><thead><tr><th>序号</th><th>股票代码</th><th>股票名称</th><th>占净值比例</th></tr></thead>"
        "<tbody>"
        "<tr><td>1</td><td><a href='//quote.eastmoney.com/unify/r/105.NVDA'>NVDA</a></td>"
        "<td>英伟达</td><td>7.05%</td></tr>"
        "<tr><td>2</td><td><a href='//quote.eastmoney.com/unify/r/0.002463'>002463</a></td>"
        "<td>沪电股份</td><td>2.41%</td></tr>"
        "<tr><td>3</td><td><span data-texch=''>005930</span></td>"
        "<td>三星电子</td><td>4.11%</td></tr>"
        "<tr><td>4</td><td><span data-texch=''>ALV</span></td>"
        "<td>安联保险</td><td>2.73%</td></tr>"
        "</tbody></table></div>\",arryear:[2026]};"
    )
    quarter, rows = parse_eastmoney_jjcc_rows(sample_js)
    assert quarter == "2026Q3"
    assert len(rows) == 4
    assert rows[0].eastmoney_mkt == "105"
    assert rows[0].is_foreign_span is False
    assert rows[1].eastmoney_mkt == "0"
    assert rows[1].eastmoney_code == "002463"
    assert rows[2].raw_code == "005930"
    assert rows[2].is_foreign_span is True
    assert rows[3].raw_code == "ALV"
    assert rows[3].is_foreign_span is True

    # Sync parser maps unify links accurately and does NOT misclassify foreign spans as A-share/US
    sync_qtr, sync_entries = parse_eastmoney_jjcc_html(sample_js)
    assert sync_qtr == "2026Q3"
    assert [(e.symbol, e.market) for e in sync_entries] == [
        ("NVDA", "US_STOCK"),
        ("002463.SZ", "CN_STOCK"),
    ]


@pytest.mark.asyncio
async def test_qdii_tier2_trade_date_guard_and_min_coverage() -> None:
    nav_provider = _StubNavProvider(
        {
            "019450": [
                DailyBar(
                    trade_date=date(2026, 12, 15),
                    close_price=Decimal("1.9800"),
                    prev_close=Decimal("1.9600"),
                ),
                DailyBar(
                    trade_date=date(2026, 12, 16),
                    close_price=Decimal("2.0000"),
                    prev_close=Decimal("1.9800"),
                ),
            ],
            "014002": [
                DailyBar(
                    trade_date=date(2026, 12, 15),
                    close_price=Decimal("2.0000"),
                    prev_close=Decimal("1.9800"),
                ),
            ],
        }
    )
    us_provider = _StubQuoteProvider(
        {
            "NVDA": QuoteData(
                asset_class="US_STOCK",
                symbol="NVDA",
                name="NVIDIA",
                currency="USD",
                price=Decimal("104.00"),
                prev_close=Decimal("100.00"),  # +4%
                trade_date=date(2026, 12, 16),
                source="stub_us",
            ),
            "AMD": QuoteData(
                asset_class="US_STOCK",
                symbol="AMD",
                name="AMD",
                currency="USD",
                price=Decimal("102.00"),
                prev_close=Decimal("100.00"),  # +2%
                trade_date=date(2026, 12, 16),
                source="stub_us",
            ),
            "OLD": QuoteData(
                asset_class="US_STOCK",
                symbol="OLD",
                name="OLD",
                currency="USD",
                price=Decimal("110.00"),
                prev_close=Decimal("100.00"),
                trade_date=date(2026, 12, 15),  # stale <= nav_date
                source="stub_us",
            ),
        }
    )
    agg = QuoteAggregator(providers_by_class={"US_STOCK": [us_provider]})
    svc = QdiiValuationService(agg, _StubFxService(Decimal("7.25")), nav_provider=nav_provider)

    # 1. Anti-double-counting: official nav_date=12-16 and holdings trade_date=12-16 -> Tier 3
    cfg_stale = QdiiValuationConfig(
        asset_id=uuid.uuid4(),
        mode="top10_holdings",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.1000"},
            {"symbol": "AMD", "market": "US_STOCK", "weight": "0.1000"},
        ],
    )
    q_stale = await svc.estimate_qdii_quote(symbol="019450", name="欧洲", config=cfg_stale)
    assert q_stale is not None
    assert q_stale.is_estimated is False
    assert q_stale.valuation_tier == "tier3_official_nav"
    assert q_stale.price == Decimal("2.0000")

    # 2. Fresh holdings (> nav_date=2026-12-15) with >= 35% weight coverage -> Tier 2
    cfg_fresh = QdiiValuationConfig(
        asset_id=uuid.uuid4(),
        mode="top10_holdings",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.0600"},
            {"symbol": "AMD", "market": "US_STOCK", "weight": "0.0400"},
            {"symbol": "OLD", "market": "US_STOCK", "weight": "0.0500"},
        ],
    )
    # covered fresh weight = 0.10 / 0.15 = 66.7% >= 35%
    # weighted avg return = (0.06*4% + 0.04*2%)/0.10 = 3.2%
    # 3.2% * 0.90 = 2.88% -> 2.0000 * 1.0288 = 2.0576
    q_fresh = await svc.estimate_qdii_quote(symbol="014002", name="全球智能科技", config=cfg_fresh)
    assert q_fresh is not None
    assert q_fresh.is_estimated is True
    assert q_fresh.valuation_tier == "tier2_top10_holdings"
    assert q_fresh.price == Decimal("2.0576")
    assert "覆盖 2/3" in (q_fresh.valuation_detail or "")

    # 3. Insufficient fresh coverage (< 35% of parsed weight) -> falls back to Tier 3
    cfg_low = QdiiValuationConfig(
        asset_id=uuid.uuid4(),
        mode="top10_holdings",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "AMD", "market": "US_STOCK", "weight": "0.0200"},
            {"symbol": "OLD", "market": "US_STOCK", "weight": "0.1800"},
        ],
    )
    svc.invalidate("014002")
    q_low = await svc.estimate_qdii_quote(symbol="014002", name="全球智能科技", config=cfg_low)
    assert q_low is not None
    assert q_low.is_estimated is False
    assert q_low.valuation_tier == "tier3_official_nav"


@pytest.mark.asyncio
async def test_serialize_config_with_quotes_computes_prices_and_contributions(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from app.api.v1 import qdii as qdii_api

    us_provider = _StubQuoteProvider(
        {
            "NVDA": QuoteData(
                asset_class="US_STOCK",
                symbol="NVDA",
                name="NVIDIA",
                currency="USD",
                price=Decimal("104.00"),
                prev_close=Decimal("100.00"),
                change_pct=Decimal("4.00"),
                source="tencent_us",
                trade_date=date(2026, 12, 16),
            )
        }
    )
    cn_provider = _StubQuoteProvider(
        {
            "300308.SZ": QuoteData(
                asset_class="CN_STOCK",
                symbol="300308.SZ",
                name="中际旭创",
                currency="CNY",
                price=Decimal("102.00"),
                prev_close=Decimal("100.00"),
                change_pct=Decimal("2.00"),
                source="sina_cn",
                trade_date=date(2026, 12, 17),
            )
        }
    )
    agg = QuoteAggregator(
        providers_by_class={"US_STOCK": [us_provider], "CN_STOCK": [cn_provider]}
    )
    monkeypatch.setattr(qdii_api, "get_quote_aggregator", lambda: agg)

    asset = Asset(
        id=uuid.uuid4(),
        asset_class="CN_QDII",
        symbol="012922",
        name="易方达全球成长精选混合(QDII)人民币C",
        currency="CNY",
    )
    cfg = QdiiValuationConfig(
        asset_id=asset.id,
        mode="auto",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "NVDA", "market": "US_STOCK", "weight": "0.1000", "name": "英伟达"},
            {"symbol": "300308.SZ", "market": "CN_STOCK", "weight": "0.1000", "name": "中际旭创"},
            {"symbol": "MISS", "market": "US_STOCK", "weight": "0.0500", "name": "缺失股"},
        ],
    )

    out = await qdii_api.serialize_config_with_quotes(asset, cfg)
    dumped = out.model_dump(mode="json")

    assert dumped["top10_weight_sum"] == "25.00"
    assert dumped["top10_covered_count"] == 2
    assert dumped["top10_weighted_change_pct"] == "3.00"
    assert dumped["top10_estimated_equity_pct"] == "2.70"

    nvda, zj, miss = dumped["top10_holdings"]
    assert nvda["weight_pct"] == "10.00"
    assert nvda["latest_price"] == "104.00"
    assert nvda["prev_close"] == "100.00"
    assert nvda["change_pct"] == "4.00"
    assert nvda["currency"] == "USD"
    assert nvda["trade_date"] == "2026-12-16"
    assert nvda["contribution_pct"] == "1.80"

    assert zj["latest_price"] == "102.00"
    assert zj["currency"] == "CNY"
    assert zj["trade_date"] == "2026-12-17"
    assert zj["contribution_pct"] == "0.90"

    assert miss["weight_pct"] == "5.00"
    assert miss["latest_price"] is None
    assert miss["contribution_pct"] is None


def test_parse_all_tables_and_merge_quarterly_with_full_holdings() -> None:
    def _make_table(date_str: str, items: list[tuple[str, str, str, str]]) -> str:
        body = "".join(
            f"<tr><td>{idx}</td>"
            f"<td><a href='//quote.eastmoney.com/unify/r/{mkt}.{code}'>{code}</a></td>"
            f"<td>{name}</td><td>{pct}</td></tr>"
            for idx, (mkt, code, name, pct) in enumerate(items, start=1)
        )
        return (
            f"<div><h4>截止至：{date_str}</h4>"
            "<table><thead><tr><th>序号</th><th>股票代码</th><th>股票名称</th><th>占净值比例</th></tr></thead>"
            f"<tbody>{body}</tbody></table></div>"
        )

    q3_items = [
        ("105", f"SYM{i}", f"Stock{i}", f"{9.0 - i * 0.5:.2f}%")
        for i in range(1, 11)
    ]
    # Q2 full report: top-10 includes a liquidated stock SOLD1 (8.00%), plus rank 11..14 tail stocks
    # including SYM10 (which moved up into Q3 top-10 and must be deduplicated)
    q2_items = [
        ("105", "SOLD1", "SoldFormerTop", "8.00%"),
        *[("105", f"SYM{i}", f"Stock{i}", f"{7.0 - i * 0.4:.2f}%") for i in range(1, 10)],
        ("105", "SYM10", "Stock10", "2.10%"),  # rank 11 in Q2, promoted into Q3 top-10
        ("105", "TAIL1", "TailOne", "1.72%"),
        ("116", "00700", "腾讯控股", "1.13%"),
        ("0", "300308", "中际旭创", "0.50%"),
    ]
    raw_js = (
        f'var apidata={{ content:"{_make_table("2026-09-30", q3_items)}'
        f'{_make_table("2026-06-30", q2_items)}",arryear:[2026,2025] }};'
    )

    assert parse_eastmoney_jjcc_years(raw_js) == [2026, 2025]
    tables = parse_eastmoney_jjcc_all_tables(raw_js)
    assert len(tables) == 2
    assert tables[0][0] == "2026Q3"
    assert len(tables[0][1]) == 10
    assert tables[1][0] == "2026Q2"
    assert len(tables[1][1]) == 14  # no 10-row cap

    merged_qtr, merged_rows = merge_quarterly_and_full_holdings(
        tables[0][0], tables[0][1], tables[1][0], tables[1][1]
    )
    assert merged_qtr == "2026Q3"
    merged_codes = [r.raw_code for r in merged_rows]
    # 10 from Q3 + 3 non-duplicate tail rows from Q2 (TAIL1, 00700, 300308) = 13
    assert len(merged_rows) == 13
    assert "SOLD1" not in merged_codes  # liquidated former top-10 is not ghost-reintroduced
    assert merged_codes.count("SYM10") == 1
    assert {"TAIL1", "00700", "300308"}.issubset(set(merged_codes))
    # Latest Q3 weight for SYM10 (4.00%) wins over Q2 weight (2.10%)
    sym10_row = next(r for r in merged_rows if r.raw_code == "SYM10")
    assert sym10_row.weight == Decimal("0.0400")

    # When latest report itself is Q2, full Q2 table is returned directly
    same_qtr, same_rows = merge_quarterly_and_full_holdings(
        "2026Q2", tables[1][1][:10], "2026Q2", tables[1][1]
    )
    assert same_qtr == "2026Q2"
    assert len(same_rows) == 14


@pytest.mark.asyncio
async def test_qdii_cross_market_guard_prevents_premature_tier2_on_012922_shape() -> None:
    """When CN+HK (~41% of parsed weight) are fresh while US (~59%) is still at nav_date,
    Tier 2 must NOT override the newly published official NAV (requires >= 50% fresh weight).
    """
    nav_provider = _StubNavProvider(
        {
            "012922": [
                DailyBar(
                    trade_date=date(2026, 12, 17),
                    close_price=Decimal("3.0520"),
                    prev_close=Decimal("2.9775"),
                ),
                DailyBar(
                    trade_date=date(2026, 12, 18),
                    close_price=Decimal("3.0946"),
                    prev_close=Decimal("3.0520"),
                ),
            ],
        }
    )
    cn_provider = _StubQuoteProvider(
        {
            "300308.SZ": QuoteData(
                asset_class="CN_STOCK",
                symbol="300308.SZ",
                name="中际旭创",
                currency="CNY",
                price=Decimal("98.58"),
                prev_close=Decimal("100.00"),
                trade_date=date(2026, 12, 21),
                source="sina_cn",
            ),
        }
    )
    hk_provider = _StubQuoteProvider(
        {
            "00700": QuoteData(
                asset_class="HK_STOCK",
                symbol="00700",
                name="腾讯控股",
                currency="HKD",
                price=Decimal("101.44"),
                prev_close=Decimal("100.00"),
                trade_date=date(2026, 12, 21),
                source="sina_hk",
            ),
        }
    )
    us_provider = _StubQuoteProvider(
        {
            "TSM": QuoteData(
                asset_class="US_STOCK",
                symbol="TSM",
                name="台积电",
                currency="USD",
                price=Decimal("200.00"),
                prev_close=Decimal("201.00"),
                trade_date=date(2026, 12, 18),  # <= nav_date
                source="tencent_us",
            ),
        }
    )
    agg = QuoteAggregator(
        providers_by_class={
            "CN_STOCK": [cn_provider],
            "HK_STOCK": [hk_provider],
            "US_STOCK": [us_provider],
        }
    )
    svc = QdiiValuationService(agg, _StubFxService(Decimal("6.7084")), nav_provider=nav_provider)
    cfg = QdiiValuationConfig(
        asset_id=uuid.uuid4(),
        mode="auto",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[
            {"symbol": "300308.SZ", "market": "CN_STOCK", "weight": "0.2576"},
            {"symbol": "00700", "market": "HK_STOCK", "weight": "0.0804"},
            {"symbol": "TSM", "market": "US_STOCK", "weight": "0.4817"},
        ],
    )
    q = await svc.estimate_qdii_quote(symbol="012922", name="易方达全球成长", config=cfg)
    assert q is not None
    assert q.is_estimated is False
    assert q.valuation_tier == "tier3_official_nav"
    assert q.price == Decimal("3.0946")
    assert q.change_pct == Decimal("1.40")
    assert q.nav_date == date(2026, 12, 18)


@pytest.mark.asyncio
async def test_qdii_batch_uses_fx_rate_as_of_nav_date_not_latest_today() -> None:
    from app.db.models.market import FxRateDaily

    us_provider = _StubQuoteProvider(
        {
            "NVDA": QuoteData(
                asset_class="US_STOCK",
                symbol="NVDA",
                name="NVIDIA",
                currency="USD",
                price=Decimal("100.00"),
                prev_close=Decimal("100.00"),  # 0% stock move to isolate FX term
                trade_date=date(2026, 12, 21),
                source="tencent_us",
            )
        }
    )
    agg = QuoteAggregator(providers_by_class={"US_STOCK": [us_provider]})
    # Live FX = 7.07 (same as 2026-12-21 row), while nav_date=2026-12-18 had FX = 7.00 -> +1.00% FX
    svc = QdiiValuationService(agg, _StubFxService(Decimal("7.07000000")))

    asset = Asset(
        id=uuid.uuid4(), asset_class="CN_QDII", symbol="014002", name="全球智能", currency="CNY"
    )
    cfg = QdiiValuationConfig(
        asset_id=asset.id,
        mode="top10_holdings",
        equity_ratio=Decimal("0.9000"),
        fx_pair="USDCNY",
        report_quarter="2026Q3",
        top10_holdings=[{"symbol": "NVDA", "market": "US_STOCK", "weight": "0.5000"}],
    )
    navs = [
        AssetPriceDaily(
            asset_id=asset.id,
            trade_date=date(2026, 12, 18),
            close_price=Decimal("2.0000"),
            is_estimated=False,
            source="eastmoney_fund_nav",
        )
    ]
    fx_rows = [
        FxRateDaily(
            base_currency="USD",
            quote_currency="CNY",
            rate_date=date(2026, 12, 21),
            rate=Decimal("7.07000000"),
            source="live_fx",
            fetched_at=datetime.now(UTC),
        ),
        FxRateDaily(
            base_currency="USD",
            quote_currency="CNY",
            rate_date=date(2026, 12, 18),
            rate=Decimal("7.00000000"),
            source="exchangerate_api",
            fetched_at=datetime.now(UTC),
        ),
    ]

    class _FxBatchDb:
        async def execute(self, stmt: Any) -> _FakeScalarResult:
            sql = str(stmt)
            if "qdii_valuation_config" in sql:
                return _FakeScalarResult([cfg])
            if "asset_prices_daily" in sql:
                return _FakeScalarResult(navs)
            if "fx_rates_daily" in sql:
                return _FakeScalarResult(fx_rows)
            return _FakeScalarResult([])

    res = await svc.estimate_qdii_quotes_batch(
        _FxBatchDb(),  # type: ignore[arg-type]
        [asset],
        force_refresh=True,
        skip_bootstrap=True,
    )
    q = res[asset.id]
    assert q.is_estimated is True
    assert q.change_pct == Decimal("1.00")
    assert q.price == Decimal("2.0200")
