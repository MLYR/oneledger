import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any

import pytest

from app.db.models.investment import Asset, InvestmentTransaction
from app.main import app
from app.services.analytics import (
    compute_breakeven_metrics,
    compute_period_analytics,
    next_cn_weekday,
    prev_cn_weekday,
    resolve_settlement_bar_for_day,
)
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
            "fund_pnl": Decimal("150.00"),
            "invest_total": Decimal("10200.00"),
            "settlement_status": "settled",
            "items": [{"symbol": "600666", "name": "奥瑞德", "pnl_base": "50.00"}],
        },
        {
            "date": date(2026, 12, 15),
            "daily_pnl": Decimal("-102.00"),
            "daily_pnl_pct": Decimal("-1.00"),
            "stock_pnl": Decimal("-22.00"),
            "fund_pnl": Decimal("-80.00"),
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
    assert res["holding_attribution"][0]["cumulative_pnl"] == Decimal("28.00")


def test_new_m12_routes_registered_in_openapi() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/positions/{position_id}/detail" in paths
    assert "/api/v1/dashboard/investment-stats" in paths
