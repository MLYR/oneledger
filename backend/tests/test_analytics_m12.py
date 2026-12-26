import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

import httpx
import pytest

from app.db.models.investment import Asset, InvestmentTransaction
from app.main import app
from app.services.analytics import (
    compute_breakeven_metrics,
    compute_period_analytics,
    next_cn_weekday,
    prev_cn_weekday,
    resolve_equity_live_state,
    resolve_settlement_bar_for_day,
)
from app.services.market import cn_equity as cn_equity_mod
from app.services.market.base import QuoteData
from app.services.market.cn_equity import EastMoneyCnProvider
from app.services.snapshot import _compute_day_attribution_from_events


def test_breakeven_and_profit_cushion_calculations() -> None:
    # Underwater: avg_cost=4.85, latest=2.79 -> gain needed = (4.85-2.79)/2.79*100 = 73.84%
    gain, cushion = compute_breakeven_metrics(
        avg_cost=Decimal("4.8500"),
        latest_price=Decimal("2.79"),
    )
    assert gain == Decimal("73.84")
    assert cushion is None

    # Profitable: avg_cost=2.0251, latest=2.9383 -> cushion = (2.9383-2.0251)/2.9383*100 = 31.08%
    gain2, cushion2 = compute_breakeven_metrics(
        avg_cost=Decimal("2.0251"),
        latest_price=Decimal("2.9383"),
    )
    assert gain2 is None
    assert cushion2 == Decimal("31.08")

    # Zero guards
    assert compute_breakeven_metrics(avg_cost=Decimal("0"), latest_price=Decimal("2.0")) == (
        None,
        None,
    )


def test_qdii_publication_date_settlement_resolution() -> None:
    # QDII official bar trade_date=2026-12-15 (Tuesday) publishes on Wednesday 2026-12-16
    assert next_cn_weekday(date(2026, 12, 15)) == date(2026, 12, 16)
    assert prev_cn_weekday(date(2026, 12, 21)) == date(2026, 12, 18)  # Monday -> Friday

    qdii_bars = {
        date(2026, 12, 14): (Decimal("1.9949"), None),
        date(2026, 12, 15): (Decimal("1.9774"), Decimal("1.9949")),
    }
    # Settlement day 2026-12-16 resolves 2026-12-15 bar!
    close_16, prev_16, nav_d16 = resolve_settlement_bar_for_day(
        asset_class="CN_QDII",
        bars_by_date=qdii_bars,
        target_date=date(2026, 12, 16),
    )
    assert close_16 == Decimal("1.9774")
    assert prev_16 == Decimal("1.9949")
    assert nav_d16 == date(2026, 12, 15)

    # Settlement day 2026-12-17 awaits 2026-12-16 official bar -> None
    close_17, _, _ = resolve_settlement_bar_for_day(
        asset_class="CN_QDII",
        bars_by_date=qdii_bars,
        target_date=date(2026, 12, 17),
    )
    assert close_17 is None

    # A-share matches exact trade_date
    stock_bars = {
        date(2026, 12, 15): (Decimal("2.81"), None),
        date(2026, 12, 16): (Decimal("2.79"), Decimal("2.81")),
    }
    s_close, s_prev, s_date = resolve_settlement_bar_for_day(
        asset_class="CN_STOCK",
        bars_by_date=stock_bars,
        target_date=date(2026, 12, 16),
    )
    assert s_close == Decimal("2.79")
    assert s_prev == Decimal("2.81")
    assert s_date == date(2026, 12, 16)


@pytest.mark.asyncio
async def test_initial_position_attribution_excludes_historical_cost_gap() -> None:
    # User records INITIAL 1000 shares @ avg_cost 4.85 on 2026-12-16, when close goes 2.81 -> 2.79.
    # Day PnL MUST be 1000 * (2.79 - 2.81) = -20.00 (NOT -2060.00 or +2000 ghost profit!)
    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    stock_id = uuid.uuid4()
    qdii_id = uuid.uuid4()

    assets_map = {
        stock_id: Asset(
            id=stock_id,
            asset_class="CN_STOCK",
            symbol="600666",
            name="奥瑞德",
            currency="CNY",
        ),
        qdii_id: Asset(
            id=qdii_id,
            asset_class="CN_QDII",
            symbol="018036",
            name="长城新能源车",
            currency="CNY",
        ),
    }
    t_init = datetime(2026, 12, 16, 8, 0, tzinfo=UTC)
    inv_rows = [
        InvestmentTransaction(
            id=uuid.uuid4(),
            user_id=uid,
            account_id=acc_id,
            asset_id=stock_id,
            event_type="INITIAL",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("4.85"),
            fee=Decimal("0"),
            currency="CNY",
            fx_rate_used=Decimal("1"),
            occurred_at=t_init,
            created_at=t_init,
        ),
        InvestmentTransaction(
            id=uuid.uuid4(),
            user_id=uid,
            account_id=acc_id,
            asset_id=qdii_id,
            event_type="INITIAL",
            quantity_delta=Decimal("5157.49"),
            unit_price=Decimal("2.4903"),
            fee=Decimal("0"),
            currency="CNY",
            fx_rate_used=Decimal("1"),
            occurred_at=t_init,
            created_at=t_init,
        ),
    ]
    bars_by_asset = {
        stock_id: {
            date(2026, 12, 15): (Decimal("2.81"), None),
            date(2026, 12, 16): (Decimal("2.79"), Decimal("2.81")),
        },
        qdii_id: {
            date(2026, 12, 14): (Decimal("1.9949"), None),
            date(2026, 12, 15): (Decimal("1.9774"), Decimal("1.9949")),
        },
    }

    async def _rate(_ccy: str) -> Decimal:
        return Decimal("1")

    start_16 = datetime(2026, 12, 15, 16, 0, tzinfo=UTC)
    end_16 = datetime(2026, 12, 16, 16, 0, tzinfo=UTC)
    (
        inv_tot,
        stock_pnl,
        fund_pnl,
        _pct,
        status_str,
        _has_est,
        _by_cls,
        items,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 16),
        today_local=date(2026, 12, 17),
        start_utc=start_16,
        end_utc=end_16,
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset=None,
        rate_fn=_rate,
    )
    assert stock_pnl == Decimal("-20.00")
    assert fund_pnl == Decimal("-90.26")
    assert inv_tot == Decimal("12988.42")
    assert status_str == "settled"
    assert len(items) == 2

    # Next day 2026-12-17 before QDII 12-16 NAV publishes -> pending_qdii, fund_pnl = 0.00
    start_17 = end_16
    end_17 = datetime(2026, 12, 17, 16, 0, tzinfo=UTC)
    (
        _inv_17,
        stock_17,
        fund_17,
        _pct_17,
        status_17,
        _est_17,
        _cls_17,
        _items_17,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 17),
        today_local=date(2026, 12, 17),
        start_utc=start_17,
        end_utc=end_17,
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset=None,
        rate_fn=_rate,
    )
    assert stock_17 == Decimal("0.00")
    assert fund_17 == Decimal("0.00")
    assert status_17 == "pending_qdii"


def test_compute_period_analytics_win_rate_drawdown_and_ranking() -> None:
    pts: list[dict[str, Any]] = [
        {
            "date": date(2026, 12, 14),
            "daily_pnl": Decimal("200.00"),
            "daily_pnl_pct": Decimal("2.00"),
            "stock_pnl": Decimal("50.00"),
            "fund_pnl": Decimal("120.00"),
            "crypto_pnl": Decimal("30.00"),
            "invest_total": Decimal("10200.00"),
            "settlement_status": "settled",
            "items": [{"symbol": "600666", "name": "奥瑞德", "pnl_base": "50.00"}],
        },
        {
            "date": date(2026, 12, 15),
            "daily_pnl": Decimal("-102.00"),
            "daily_pnl_pct": Decimal("-1.00"),
            "stock_pnl": Decimal("-22.00"),
            "fund_pnl": Decimal("-70.00"),
            "crypto_pnl": Decimal("-10.00"),
            "invest_total": Decimal("10098.00"),
            "settlement_status": "settled",
            "items": [{"symbol": "600666", "name": "奥瑞德", "pnl_base": "-22.00"}],
        },
    ]
    res = compute_period_analytics(pts)
    a = res["analytics"]
    assert a["cumulative_pnl"] == Decimal("98.00")
    assert a["win_days"] == 1
    assert a["loss_days"] == 1
    assert a["win_rate_pct"] == Decimal("50.00")
    assert a["max_drawdown_pct"] == Decimal("1.00")
    assert a["best_day_date"] == date(2026, 12, 14)
    assert a["worst_day_date"] == date(2026, 12, 15)
    assert len(res["monthly_summaries"]) == 1
    assert res["monthly_summaries"][0]["crypto_pnl"] == Decimal("20.00")
    assert res["monthly_summaries"][0]["stock_pnl"] == Decimal("28.00")
    assert res["monthly_summaries"][0]["fund_pnl"] == Decimal("50.00")
    assert res["holding_attribution"][0]["cumulative_pnl"] == Decimal("28.00")


def test_new_m12_routes_registered_in_openapi() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/positions/{position_id}/detail" in paths
    assert "/api/v1/dashboard/investment-stats" in paths


def test_resolve_equity_live_state_prevents_preopen_yesterday_leak() -> None:
    tz = ZoneInfo("Asia/Shanghai")
    # 2026-12-18 08:46 CST == 2026-12-18 00:46 UTC (before 09:30 A-share open)
    preopen_utc = datetime(2026, 12, 18, 0, 46, tzinfo=UTC)
    y_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.76"),
        prev_close=Decimal("2.79"),
        change_amount=Decimal("-0.03"),
        change_pct=Decimal("-1.08"),
        market_status="closed",
        source="sina_cn",
        as_of=preopen_utc,
        trade_date=date(2026, 12, 17),
    )
    st, p_date, has_today = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=y_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=preopen_utc,
        user_tz=tz,
    )
    assert st == "closed"
    assert p_date == date(2026, 12, 17)
    assert has_today is False

    # Even if provider omitted trade_date, closed before 09:15 falls back to prior bar
    no_td_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.76"),
        prev_close=Decimal("2.79"),
        market_status="closed",
        source="eastmoney_cn",
        as_of=preopen_utc,
        trade_date=None,
    )
    st2, p_date2, has_today2 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=no_td_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=preopen_utc,
        user_tz=tz,
    )
    assert st2 == "closed"
    assert p_date2 == date(2026, 12, 17)
    assert has_today2 is False

    # Active trading session on 2026-12-18 10:30 CST -> live
    open_utc = datetime(2026, 12, 18, 2, 30, tzinfo=UTC)
    live_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.81"),
        prev_close=Decimal("2.76"),
        change_pct=Decimal("1.81"),
        market_status="open",
        source="eastmoney_cn",
        as_of=open_utc,
        trade_date=date(2026, 12, 18),
    )
    st3, p_date3, has_today3 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=live_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=open_utc,
        user_tz=tz,
    )
    assert st3 == "live"
    assert p_date3 == date(2026, 12, 18)
    assert has_today3 is True

    # After close on same trading day (15:30 CST) -> closed with today's P&L retained
    after_utc = datetime(2026, 12, 18, 7, 30, tzinfo=UTC)
    st4, p_date4, has_today4 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=live_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=after_utc,
        user_tz=tz,
    )
    assert st4 == "closed"
    assert p_date4 == date(2026, 12, 18)
    assert has_today4 is True

    # HK post-close (16:20 CST) -> closed with today's P&L retained
    hk_after_utc = datetime(2026, 12, 18, 8, 20, tzinfo=UTC)
    hk_quote = QuoteData(
        asset_class="HK_STOCK",
        symbol="00700",
        name="腾讯控股",
        currency="HKD",
        price=Decimal("349.80"),
        prev_close=Decimal("341.00"),
        change_pct=Decimal("2.58"),
        market_status="closed",
        source="sina_hk",
        as_of=hk_after_utc,
        trade_date=date(2026, 12, 18),
    )
    st_hk, p_date_hk, has_today_hk = resolve_equity_live_state(
        asset_class="HK_STOCK",
        quote=hk_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=hk_after_utc,
        user_tz=tz,
    )
    assert st_hk == "closed"
    assert p_date_hk == date(2026, 12, 18)
    assert has_today_hk is True

    # Pre-open at 08:58 CST: heartbeat trade_date == 2026-12-18 still must resolve closed
    preopen_0858 = datetime(2026, 12, 18, 0, 58, tzinfo=UTC)
    heartbeat_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.76"),
        prev_close=Decimal("2.76"),
        market_status="closed",
        source="eastmoney_cn",
        as_of=preopen_0858,
        trade_date=date(2026, 12, 18),
    )
    st5, p_date5, has_today5 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=heartbeat_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=preopen_0858,
        user_tz=tz,
    )
    assert st5 == "closed"
    assert p_date5 == date(2026, 12, 17)
    assert has_today5 is False

    # Weekday holiday at 10:30 CST when EastMoney returns f2='-' (trade_date=None, no change fields)
    holiday_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.76"),
        prev_close=Decimal("2.76"),
        change_amount=None,
        change_pct=None,
        market_status="open",
        source="eastmoney_cn",
        as_of=open_utc,
        trade_date=None,
    )
    st6, p_date6, has_today6 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=holiday_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=open_utc,
        user_tz=tz,
    )
    assert st6 == "closed"
    assert p_date6 == date(2026, 12, 17)
    assert has_today6 is False

    # Active flat stock during open hours (0.00% change is explicit Decimal("0.00"), not None)
    flat_quote = QuoteData(
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        price=Decimal("2.76"),
        prev_close=Decimal("2.76"),
        change_amount=Decimal("0.00"),
        change_pct=Decimal("0.00"),
        market_status="open",
        source="eastmoney_cn",
        as_of=open_utc,
        trade_date=date(2026, 12, 18),
    )
    st7, p_date7, has_today7 = resolve_equity_live_state(
        asset_class="CN_STOCK",
        quote=flat_quote,
        latest_bar_date=date(2026, 12, 17),
        now_utc=open_utc,
        user_tz=tz,
    )
    assert st7 == "live"
    assert p_date7 == date(2026, 12, 18)
    assert has_today7 is True


@pytest.mark.asyncio
async def test_eastmoney_preopen_dash_ignores_heartbeat_date(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    payload = {
        "rc": 0,
        "data": {
            "total": 1,
            "diff": [
                {
                    "f2": "-",
                    "f3": "-",
                    "f4": "-",
                    "f12": "600666",
                    "f14": "奥瑞德",
                    "f18": 2.76,
                    "f124": 1797553806,
                }
            ],
        },
    }
    transport = httpx.MockTransport(lambda _req: httpx.Response(200, json=payload))
    monkeypatch.setattr(
        cn_equity_mod,
        "build_http_client",
        lambda **_kwargs: httpx.AsyncClient(transport=transport),
    )
    res = await EastMoneyCnProvider().fetch_live_quotes(["600666"])
    q = res["600666"]
    assert q.price == Decimal("2.76")
    assert q.trade_date is None
    assert q.change_pct is None
    assert q.change_amount is None


@pytest.mark.asyncio
async def test_weekend_and_stale_qdii_quotes_do_not_leak_into_daily_snapshot() -> None:
    """Weekend snapshots stay non_trading; stale QDII estimates must not count."""
    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    qdii_id = uuid.uuid4()
    tz = ZoneInfo("Asia/Shanghai")

    assets_map = {
        qdii_id: Asset(
            id=qdii_id,
            asset_class="CN_QDII",
            symbol="018036",
            name="长城新能源车",
            currency="CNY",
        ),
    }
    t_init = datetime(2026, 12, 16, 8, 0, tzinfo=UTC)
    inv_rows = [
        InvestmentTransaction(
            id=uuid.uuid4(),
            user_id=uid,
            account_id=acc_id,
            asset_id=qdii_id,
            event_type="INITIAL",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("2.00"),
            fee=Decimal("0"),
            currency="CNY",
            fx_rate_used=Decimal("1"),
            occurred_at=t_init,
            created_at=t_init,
        ),
    ]
    bars_by_asset = {
        qdii_id: {
            date(2026, 12, 17): (Decimal("2.0788"), Decimal("2.0500")),
        },
    }

    async def _rate(_ccy: str) -> Decimal:
        return Decimal("1")

    # 1. Saturday 2026-12-19 with Saturday 08:59 CST estimate -> non_trading & 0 PnL
    sat_quote = QuoteData(
        asset_class="CN_QDII",
        symbol="018036",
        name="长城新能源车",
        currency="CNY",
        price=Decimal("2.0744"),
        prev_close=Decimal("2.0788"),
        change_pct=Decimal("-0.21"),
        market_status="closed",
        source="qdii_tier2:top10_holdings",
        as_of=datetime(2026, 12, 19, 0, 59, tzinfo=UTC),
        is_estimated=True,
        nav_date=date(2026, 12, 17),
    )
    (
        _inv_sat,
        stock_sat,
        fund_sat,
        _pct_sat,
        status_sat,
        has_est_sat,
        _by_cls_sat,
        _items_sat,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 19),
        today_local=date(2026, 12, 19),
        start_utc=datetime(2026, 12, 18, 16, 0, tzinfo=UTC),
        end_utc=datetime(2026, 12, 19, 16, 0, tzinfo=UTC),
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset={qdii_id: sat_quote},
        rate_fn=_rate,
        user_tz=tz,
    )
    assert stock_sat == Decimal("0.00")
    assert fund_sat == Decimal("0.00")
    assert status_sat == "non_trading"
    assert has_est_sat is False

    # 2. Monday 2026-12-21 at 00:01 CST with Saturday's stale estimate -> pending_qdii & 0 PnL
    (
        _inv_mon,
        stock_mon,
        fund_mon,
        _pct_mon,
        status_mon,
        has_est_mon,
        _by_cls_mon,
        _items_mon,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 21),
        today_local=date(2026, 12, 21),
        start_utc=datetime(2026, 12, 20, 16, 0, tzinfo=UTC),
        end_utc=datetime(2026, 12, 21, 16, 0, tzinfo=UTC),
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset={qdii_id: sat_quote},
        rate_fn=_rate,
        user_tz=tz,
    )
    assert stock_mon == Decimal("0.00")
    assert fund_mon == Decimal("0.00")
    assert status_mon == "pending_qdii"
    assert has_est_mon is False

    # 3. Monday 2026-12-21 with fresh Monday intraday estimate -> intraday & estimated PnL counted
    mon_quote = QuoteData(
        asset_class="CN_QDII",
        symbol="018036",
        name="长城新能源车",
        currency="CNY",
        price=Decimal("2.0988"),
        prev_close=Decimal("2.0788"),
        change_pct=Decimal("0.96"),
        market_status="open",
        source="qdii_tier2:top10_holdings",
        as_of=datetime(2026, 12, 21, 2, 55, tzinfo=UTC),
        is_estimated=True,
        nav_date=date(2026, 12, 17),
    )
    (
        _inv_live,
        _stock_live,
        fund_live,
        _pct_live,
        status_live,
        has_est_live,
        _by_cls_live,
        _items_live,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 21),
        today_local=date(2026, 12, 21),
        start_utc=datetime(2026, 12, 20, 16, 0, tzinfo=UTC),
        end_utc=datetime(2026, 12, 21, 16, 0, tzinfo=UTC),
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset={qdii_id: mon_quote},
        rate_fn=_rate,
        user_tz=tz,
    )
    assert fund_live == Decimal("20.00")
    assert status_live == "intraday"
    assert has_est_live is True


@pytest.mark.asyncio
async def test_sync_daily_snapshots_cash_backfills_past_expense_without_touching_invest() -> None:
    """Backdated expenses sync historical cash/net_worth/expense without touching invest."""
    from app.db.models.ledger import Account, Transaction
    from app.db.models.market import NetWorthSnapshot
    from app.db.models.user import User
    from app.services.snapshot import sync_daily_snapshots_cash_from_date

    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    user = User(
        id=uid,
        email="u@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    acc = Account(
        id=acc_id,
        user_id=uid,
        name="招商银行",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("9900.00"),
        is_archived=False,
    )

    # Backdated expense on 2026-12-20 14:00 CST (06:00 UTC)
    tx_yesterday = Transaction(
        id=uuid.uuid4(),
        user_id=uid,
        tx_type="expense",
        account_id=acc_id,
        amount=Decimal("100.00"),
        currency="CNY",
        occurred_at=datetime(2026, 12, 20, 6, 0, tzinfo=UTC),
        source="manual",
    )

    snap_tzzb = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime(2026, 12, 14, 16, 0, tzinfo=UTC),
        snapshot_date=date(2026, 12, 15),
        base_currency="CNY",
        cash_total=Decimal("0.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("45000.00"),
        net_worth=Decimal("45000.00"),
        daily_pnl=Decimal("-100.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={"source": "tzzb_import", "has_full_net_worth": False},
    )
    snap_20 = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime(2026, 12, 19, 16, 0, tzinfo=UTC),
        snapshot_date=date(2026, 12, 20),
        base_currency="CNY",
        cash_total=Decimal("10000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("46962.88"),
        net_worth=Decimal("56962.88"),
        daily_pnl=Decimal("0.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "source": "oneledger",
            "settlement_status": "non_trading",
            "has_full_net_worth": True,
            "cash": "10000.00",
            "liability": "0.00",
        },
    )
    snap_21 = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime(2026, 12, 20, 16, 0, tzinfo=UTC),
        snapshot_date=date(2026, 12, 21),
        base_currency="CNY",
        cash_total=Decimal("10000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("46962.88"),
        net_worth=Decimal("56962.88"),
        daily_pnl=Decimal("0.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "source": "oneledger",
            "settlement_status": "pending_qdii",
            "has_full_net_worth": True,
            "cash": "10000.00",
            "liability": "0.00",
        },
    )

    class _FakeResult:
        def __init__(self, rows: list[Any]) -> None:
            self._rows = rows

        def scalars(self) -> "_FakeResult":
            return self

        def all(self) -> list[Any]:
            return self._rows

    class _FakeDb:
        def __init__(self) -> None:
            self._exec_calls = 0
            self.flushed = False

        async def scalar(self, _stmt: Any) -> Any:
            return user

        async def execute(self, _stmt: Any) -> _FakeResult:
            self._exec_calls += 1
            if self._exec_calls == 1:
                return _FakeResult([snap_tzzb, snap_20, snap_21])
            if self._exec_calls == 2:
                return _FakeResult([acc])
            return _FakeResult([tx_yesterday])

        async def flush(self) -> None:
            self.flushed = True

    fake_db = _FakeDb()
    updated = await sync_daily_snapshots_cash_from_date(
        fake_db,  # type: ignore[arg-type]
        uid,
        tx_yesterday.occurred_at,
    )
    assert updated == 2
    assert fake_db.flushed is True

    # tzzb_import snapshot untouched
    assert snap_tzzb.cash_total == Decimal("0.00")
    assert snap_tzzb.net_worth == Decimal("45000.00")

    # 2026-12-20 cash, expense, net_worth updated; investment fields untouched
    assert snap_20.cash_total == Decimal("9900.00")
    assert snap_20.daily_expense == Decimal("100.00")
    assert snap_20.net_worth == Decimal("56862.88")
    assert snap_20.invest_total == Decimal("46962.88")
    assert snap_20.breakdown["settlement_status"] == "non_trading"
    assert snap_20.breakdown["cash"] == "9900.00"

    # 2026-12-21 cash & net_worth updated; expense stays 0.00; pending_qdii untouched
    assert snap_21.cash_total == Decimal("9900.00")
    assert snap_21.daily_expense == Decimal("0.00")
    assert snap_21.net_worth == Decimal("56862.88")
    assert snap_21.breakdown["settlement_status"] == "pending_qdii"


@pytest.mark.asyncio
async def test_build_position_detail_does_not_leak_pending_qdii_to_cn_stock() -> None:
    from datetime import timedelta

    from app.db.models.investment import Position
    from app.db.models.ledger import Account
    from app.db.models.market import AssetPriceDaily, NetWorthSnapshot
    from app.db.models.user import User
    from app.schemas.investments import PositionItemOut
    from app.services.position_detail import build_position_detail

    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    asset_id = uuid.uuid4()
    pos_id = uuid.uuid4()
    today_local = datetime.now(UTC).astimezone(ZoneInfo("Asia/Shanghai")).date()
    prev_day = today_local - timedelta(days=3)
    wk_day = today_local - timedelta(days=1)

    user = User(
        id=uid,
        email="posdetail@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    acc = Account(
        id=acc_id,
        user_id=uid,
        name="同花顺",
        account_type="broker",
        currency="CNY",
        current_balance=Decimal("1000.00"),
        is_archived=False,
    )
    asset = Asset(
        id=asset_id,
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
    )
    pos = Position(
        id=pos_id,
        user_id=uid,
        account_id=acc_id,
        asset_id=asset_id,
        quantity=Decimal("1000"),
        avg_cost=Decimal("4.85"),
        avg_cost_fx=Decimal("1.0"),
        realized_pnl=Decimal("0"),
        dividend_total=Decimal("0"),
    )
    bar_prev = AssetPriceDaily(
        asset_id=asset_id,
        trade_date=prev_day,
        close_price=Decimal("2.72"),
        prev_close=Decimal("2.76"),
        is_estimated=False,
        source="sina_cn",
    )
    snap_prev = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime.now(UTC) - timedelta(days=3),
        snapshot_date=prev_day,
        base_currency="CNY",
        cash_total=Decimal("1000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("2720.00"),
        net_worth=Decimal("3720.00"),
        daily_pnl=Decimal("-40.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "settlement_status": "settled",
            "items": [
                {"symbol": "600666", "pnl_base": "-40.00", "change_pct": "-1.45"},
            ],
        },
    )
    snap_wk = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime.now(UTC) - timedelta(days=1),
        snapshot_date=wk_day,
        base_currency="CNY",
        cash_total=Decimal("1000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("2720.00"),
        net_worth=Decimal("3720.00"),
        daily_pnl=Decimal("0.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "settlement_status": "non_trading",
            "items": [
                {"symbol": "600666", "pnl_base": "0.00", "change_pct": None},
            ],
        },
    )
    snap_today = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime.now(UTC),
        snapshot_date=today_local,
        base_currency="CNY",
        cash_total=Decimal("1000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("2720.00"),
        net_worth=Decimal("3720.00"),
        daily_pnl=Decimal("0.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "settlement_status": "pending_qdii",
            "items": [
                {"symbol": "600666", "pnl_base": "0.00", "change_pct": None},
            ],
        },
    )
    live_item = PositionItemOut(
        position_id=pos_id,
        account_id=acc_id,
        account_name="同花顺",
        asset_id=asset_id,
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        quantity=Decimal("1000"),
        avg_cost=Decimal("4.85"),
        avg_cost_fx=Decimal("1.0"),
        realized_pnl=Decimal("0"),
        dividend_total=Decimal("0"),
        latest_price=Decimal("2.75"),
        prev_close=Decimal("2.72"),
        change_pct=Decimal("1.10"),
        price_date=today_local,
        is_estimated=False,
        stale=False,
        quote_source="sina_cn",
        base_currency="CNY",
        current_fx_rate=Decimal("1.0"),
        cost_basis_base=Decimal("4850.00"),
        market_value_native=Decimal("2750.00"),
        market_value_base=Decimal("2750.00"),
        unrealized_pnl_base=Decimal("-2100.00"),
        asset_pnl_base=Decimal("-2100.00"),
        fx_pnl_base=Decimal("0.00"),
        today_pnl_base=Decimal("30.00"),
        realized_pnl_base=Decimal("0.00"),
        dividend_total_base=Decimal("0.00"),
        live_pnl_base=Decimal("30.00"),
        live_change_pct=Decimal("1.10"),
        live_status="closed",
    )

    class _FakeResult:
        def __init__(self, rows: list[Any]) -> None:
            self._rows = rows

        def scalars(self) -> "_FakeResult":
            return self

        def all(self) -> list[Any]:
            return self._rows

    class _FakeDetailDb:
        def __init__(self) -> None:
            self._scalar_idx = 0
            self._exec_idx = 0

        async def scalar(self, _stmt: Any) -> Any:
            vals = [pos, asset, acc]
            val = vals[self._scalar_idx]
            self._scalar_idx += 1
            return val

        async def execute(self, _stmt: Any) -> _FakeResult:
            self._exec_idx += 1
            if self._exec_idx == 1:
                return _FakeResult([acc])
            if self._exec_idx == 2:
                return _FakeResult([])
            if self._exec_idx == 3:
                return _FakeResult([bar_prev])
            return _FakeResult([snap_prev, snap_wk, snap_today])

    detail = await build_position_detail(
        _FakeDetailDb(),  # type: ignore[arg-type]
        current_user=user,
        position_id=pos_id,
        live_position_item=live_item,
        total_portfolio_mv=Decimal("2750.00"),
    )
    by_date = {p.date: p for p in detail.daily_pnl_series}
    assert by_date[today_local].daily_pnl == Decimal("30.00")
    assert by_date[today_local].change_pct == Decimal("1.10")
    assert by_date[today_local].settlement_status == "settled"
    # non_trading day excluded from win/loss/flat stats -> 1 win, 1 loss, 0 flat, 50.00%
    assert detail.metrics.win_days == 1
    assert detail.metrics.loss_days == 1
    assert detail.metrics.flat_days == 0
    assert detail.metrics.win_rate_pct == Decimal("50.00")
    assert detail.price_series[-1].trade_date == today_local
    assert detail.price_series[-1].close_price == Decimal("2.75")


@pytest.mark.asyncio
async def test_pending_qdii_does_not_leak_stale_estimated_price_into_mv() -> None:
    """When a cross-day QDII estimate fails same_day_quote, daily snapshot mv_price must fall back
    to the latest official bar instead of leaking the stale estimate while marking has_estimated=F.
    """
    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    qdii_id = uuid.uuid4()
    assets_map = {
        qdii_id: Asset(
            id=qdii_id,
            asset_class="CN_QDII",
            symbol="012922",
            name="易方达全球成长",
            currency="CNY",
        )
    }
    t_init = datetime(2026, 12, 16, 8, 0, tzinfo=UTC)
    inv_rows = [
        InvestmentTransaction(
            id=uuid.uuid4(),
            user_id=uid,
            account_id=acc_id,
            asset_id=qdii_id,
            event_type="INITIAL",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("2.00"),
            fee=Decimal("0"),
            currency="CNY",
            fx_rate_used=Decimal("1"),
            occurred_at=t_init,
            created_at=t_init,
        )
    ]
    bars_by_asset = {
        qdii_id: {
            date(2026, 12, 21): (Decimal("3.1072"), Decimal("3.0946")),
        }
    }
    # Stale estimate captured late night 2026-12-22 CST (15:58 UTC)
    stale_est = QuoteData(
        asset_class="CN_QDII",
        symbol="012922",
        name="易方达全球成长",
        currency="CNY",
        price=Decimal("2.9186"),
        prev_close=Decimal("3.1072"),
        is_estimated=True,
        source="qdii_tier2:top10_holdings",
        as_of=datetime(2026, 12, 22, 15, 58, tzinfo=UTC),
    )

    async def _rate(_ccy: str) -> Decimal:
        return Decimal("1")

    (
        inv_tot,
        _stock_pnl,
        fund_pnl,
        _pct,
        status_str,
        has_est,
        by_cls,
        _items,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 23),
        today_local=date(2026, 12, 23),
        start_utc=datetime(2026, 12, 22, 16, 0, tzinfo=UTC),
        end_utc=datetime(2026, 12, 23, 16, 0, tzinfo=UTC),
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset={qdii_id: stale_est},
        rate_fn=_rate,
        user_tz=ZoneInfo("Asia/Shanghai"),
    )
    assert status_str == "pending_qdii"
    assert has_est is False
    assert fund_pnl == Decimal("0.00")
    assert inv_tot == Decimal("3107.20")
    assert by_cls["CN_QDII"] == Decimal("3107.20")


def test_account_active_on_date_preserves_archived_before_archive_day() -> None:
    from app.db.models.ledger import Account
    from app.services.snapshot import _account_active_on_date

    tz = ZoneInfo("Asia/Shanghai")
    # Archived on 2026-12-22 17:57 CST (09:57 UTC)
    archived = Account(
        id=uuid.uuid4(),
        user_id=uuid.uuid4(),
        name="币安",
        account_type="exchange_cash",
        currency="CNY",
        current_balance=Decimal("4000.00"),
        is_archived=True,
        updated_at=datetime(2026, 12, 22, 9, 57, tzinfo=UTC),
    )
    active = Account(
        id=uuid.uuid4(),
        user_id=archived.user_id,
        name="招商银行",
        account_type="bank",
        currency="CNY",
        current_balance=Decimal("5000.00"),
        is_archived=False,
    )
    assert _account_active_on_date(archived, date(2026, 12, 21), tz) is True
    assert _account_active_on_date(archived, date(2026, 12, 22), tz) is False
    assert _account_active_on_date(archived, date(2026, 12, 23), tz) is False
    assert _account_active_on_date(active, date(2026, 12, 22), tz) is True


@pytest.mark.asyncio
async def test_crypto_spot_classified_as_crypto_not_stock() -> None:
    from app.services.analytics import classify_holding_category

    assert classify_holding_category("CRYPTO") == "crypto"
    assert classify_holding_category("CRYPTO_FUTURES") == "crypto"
    assert classify_holding_category("CN_STOCK") == "stock"
    assert classify_holding_category("CN_QDII") == "fund"

    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    btc_id = uuid.uuid4()
    assets_map = {
        btc_id: Asset(
            id=btc_id,
            asset_class="CRYPTO",
            symbol="BTC",
            name="Bitcoin",
            currency="USD",
        )
    }
    t_init = datetime(2026, 12, 20, 8, 0, tzinfo=UTC)
    inv_rows = [
        InvestmentTransaction(
            id=uuid.uuid4(),
            user_id=uid,
            account_id=acc_id,
            asset_id=btc_id,
            event_type="INITIAL",
            quantity_delta=Decimal("0.1"),
            unit_price=Decimal("90000"),
            fee=Decimal("0"),
            currency="USD",
            fx_rate_used=Decimal("7.0"),
            occurred_at=t_init,
            created_at=t_init,
        )
    ]
    bars_by_asset = {
        btc_id: {date(2026, 12, 22): (Decimal("95000"), Decimal("90000"))},
    }

    async def _rate(_ccy: str) -> Decimal:
        return Decimal("7.0")

    (
        inv_tot,
        stock_pnl,
        fund_pnl,
        _pct,
        _status,
        _est,
        _by_cls,
        items,
    ) = await _compute_day_attribution_from_events(
        target_date=date(2026, 12, 22),
        today_local=date(2026, 12, 23),
        start_utc=datetime(2026, 12, 21, 16, 0, tzinfo=UTC),
        end_utc=datetime(2026, 12, 22, 16, 0, tzinfo=UTC),
        inv_rows=inv_rows,
        assets_map=assets_map,
        bars_by_asset=bars_by_asset,
        live_quotes_by_asset=None,
        rate_fn=_rate,
        user_tz=ZoneInfo("Asia/Shanghai"),
    )
    assert stock_pnl == Decimal("0.00")
    assert fund_pnl == Decimal("0.00")
    assert inv_tot == Decimal("66500.00")
    assert items[0]["category"] == "crypto"
    assert items[0]["pnl_base"] == "3500.00"


def test_weekend_crypto_settlement_status_promotion_and_non_crypto_guard() -> None:
    from app.services.snapshot import resolve_weekend_crypto_settlement_status

    sat = date(2026, 12, 26)
    sun = date(2026, 12, 27)
    # 1. Weekend today with active crypto equity/pnl -> intraday (not hidden as non_trading)
    assert (
        resolve_weekend_crypto_settlement_status(
            settlement_status="non_trading",
            target_date=sat,
            today_local=sat,
            fut_eq=Decimal("5480.00"),
            fut_pnl=Decimal("132.60"),
            crypto_pnl=Decimal("132.60"),
        )
        == "intraday"
    )
    # 2. Past weekend day with active crypto -> settled
    assert (
        resolve_weekend_crypto_settlement_status(
            settlement_status="non_trading",
            target_date=sat,
            today_local=sun,
            fut_eq=Decimal("5480.00"),
            fut_pnl=Decimal("132.60"),
            crypto_pnl=Decimal("132.60"),
        )
        == "settled"
    )
    # 3. Weekend without any crypto -> remains non_trading
    assert (
        resolve_weekend_crypto_settlement_status(
            settlement_status="non_trading",
            target_date=sat,
            today_local=sat,
            fut_eq=Decimal("0"),
            fut_pnl=Decimal("0"),
            crypto_pnl=Decimal("0"),
        )
        == "non_trading"
    )


@pytest.mark.asyncio
async def test_position_detail_keeps_stock_non_trading_on_crypto_active_weekend() -> None:
    """When portfolio Saturday snapshot is active (intraday/settled) due to 7x24 crypto,
    an individual A-share holding must still treat Saturday as non_trading (no win-rate dilution).
    """
    from app.db.models.investment import Position
    from app.db.models.ledger import Account
    from app.db.models.market import AssetPriceDaily, NetWorthSnapshot
    from app.db.models.user import User
    from app.schemas.investments import PositionItemOut
    from app.services.position_detail import build_position_detail

    uid = uuid.uuid4()
    acc_id = uuid.uuid4()
    asset_id = uuid.uuid4()
    pos_id = uuid.uuid4()
    fri = date(2026, 12, 25)
    sat = date(2026, 12, 26)

    user = User(
        id=uid,
        email="wk@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    acc = Account(
        id=acc_id,
        user_id=uid,
        name="同花顺",
        account_type="brokerage_cash",
        currency="CNY",
        current_balance=Decimal("1000.00"),
        is_archived=False,
    )
    asset = Asset(
        id=asset_id,
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
    )
    pos = Position(
        id=pos_id,
        user_id=uid,
        account_id=acc_id,
        asset_id=asset_id,
        quantity=Decimal("1000"),
        avg_cost=Decimal("4.33"),
        avg_cost_fx=Decimal("1.0"),
        realized_pnl=Decimal("0"),
        dividend_total=Decimal("0"),
    )
    bar_fri = AssetPriceDaily(
        asset_id=asset_id,
        trade_date=fri,
        close_price=Decimal("2.60"),
        prev_close=Decimal("2.50"),
        is_estimated=False,
        source="sina_cn",
    )
    snap_fri = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime(2026, 12, 24, 16, 0, tzinfo=UTC),
        snapshot_date=fri,
        base_currency="CNY",
        cash_total=Decimal("1000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("2600.00"),
        net_worth=Decimal("3600.00"),
        daily_pnl=Decimal("100.00"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "settlement_status": "settled",
            "items": [{"symbol": "600666", "pnl_base": "100.00", "change_pct": "4.00"}],
        },
    )
    snap_sat = NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=uid,
        granularity="daily",
        snapshot_at=datetime(2026, 12, 25, 16, 0, tzinfo=UTC),
        snapshot_date=sat,
        base_currency="CNY",
        cash_total=Decimal("1000.00"),
        liability_total=Decimal("0.00"),
        invest_total=Decimal("8080.00"),
        net_worth=Decimal("9080.00"),
        daily_pnl=Decimal("132.60"),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={
            "settlement_status": "settled",  # promoted due to 7x24 crypto
            "items": [
                {"symbol": "600666", "pnl_base": "0.00", "change_pct": None},
                {"symbol": "BINANCE_PORTFOLIO_MARGIN", "pnl_base": "132.60", "change_pct": None},
            ],
        },
    )
    live_item = PositionItemOut(
        position_id=pos_id,
        account_id=acc_id,
        account_name="同花顺",
        asset_id=asset_id,
        asset_class="CN_STOCK",
        symbol="600666",
        name="奥瑞德",
        currency="CNY",
        quantity=Decimal("1000"),
        avg_cost=Decimal("4.33"),
        avg_cost_fx=Decimal("1.0"),
        realized_pnl=Decimal("0"),
        dividend_total=Decimal("0"),
        latest_price=Decimal("2.60"),
        prev_close=Decimal("2.50"),
        change_pct=Decimal("4.00"),
        price_date=fri,
        is_estimated=False,
        stale=False,
        quote_source="sina_cn",
        base_currency="CNY",
        current_fx_rate=Decimal("1.0"),
        cost_basis_base=Decimal("4330.00"),
        market_value_native=Decimal("2600.00"),
        market_value_base=Decimal("2600.00"),
        unrealized_pnl_base=Decimal("-1730.00"),
        asset_pnl_base=Decimal("-1730.00"),
        fx_pnl_base=Decimal("0.00"),
        today_pnl_base=Decimal("0.00"),
        realized_pnl_base=Decimal("0.00"),
        dividend_total_base=Decimal("0.00"),
        live_pnl_base=None,
        live_change_pct=None,
        live_status="closed",
    )

    class _FakeRes:
        def __init__(self, rows: list[Any]) -> None:
            self._rows = rows

        def scalars(self) -> "_FakeRes":
            return self

        def all(self) -> list[Any]:
            return self._rows

    class _FakeDb:
        def __init__(self) -> None:
            self._s = 0
            self._e = 0

        async def scalar(self, _stmt: Any) -> Any:
            val = [pos, asset, acc][self._s]
            self._s += 1
            return val

        async def execute(self, _stmt: Any) -> _FakeRes:
            self._e += 1
            if self._e == 1:
                return _FakeRes([acc])
            if self._e == 2:
                return _FakeRes([])
            if self._e == 3:
                return _FakeRes([bar_fri])
            return _FakeRes([snap_fri, snap_sat])

    detail = await build_position_detail(
        _FakeDb(),  # type: ignore[arg-type]
        current_user=user,
        position_id=pos_id,
        live_position_item=live_item,
        total_portfolio_mv=Decimal("8080.00"),
    )
    by_date = {p.date: p for p in detail.daily_pnl_series}
    assert by_date[sat].settlement_status == "non_trading"
    assert detail.metrics.win_days == 1
    assert detail.metrics.flat_days == 0
    assert detail.metrics.win_rate_pct == Decimal("100.00")


