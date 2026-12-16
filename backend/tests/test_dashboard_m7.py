import uuid
from datetime import UTC, date, datetime
from decimal import Decimal

from app.main import app
from app.schemas.dashboard import (
    DashboardTodayResponse,
    DashboardTrendsResponse,
    TrendPointOut,
)
from app.services.snapshot import (
    compute_daily_pnl_net_of_flows,
    split_cash_and_liability,
    user_day_bounds_utc,
)


def test_compute_daily_pnl_strips_buy_sell_capital_flows() -> None:
    # Day 1 invest = 10000; Day 2 user buys +5000, market gains +300 -> invest_today = 15300
    # daily_pnl = (15300 - 10000) - (5000 - 0) + 0 = 300.00
    pnl = compute_daily_pnl_net_of_flows(
        invest_total_today=Decimal("15300.00"),
        invest_total_prev=Decimal("10000.00"),
        buy_inflow_base=Decimal("5000.00"),
        sell_outflow_base=Decimal("0.00"),
        cash_dividend_base=Decimal("0.00"),
    )
    assert pnl == Decimal("300.00")

    # User sells 2000, receives 150 cash dividend, market drops -100 -> invest_today = 13200
    # daily_pnl = (13200 - 15300) - (0 - 2000) + 150 = -2100 + 2000 + 150 = +50.00
    pnl2 = compute_daily_pnl_net_of_flows(
        invest_total_today=Decimal("13200.00"),
        invest_total_prev=Decimal("15300.00"),
        buy_inflow_base=Decimal("0.00"),
        sell_outflow_base=Decimal("2000.00"),
        cash_dividend_base=Decimal("150.00"),
    )
    assert pnl2 == Decimal("50.00")

    # First day without previous snapshot: only cash dividend counts
    pnl_first = compute_daily_pnl_net_of_flows(
        invest_total_today=Decimal("10000.00"),
        invest_total_prev=None,
        buy_inflow_base=Decimal("10000.00"),
        sell_outflow_base=Decimal("0.00"),
        cash_dividend_base=Decimal("25.50"),
    )
    assert pnl_first == Decimal("25.50")


def test_split_cash_and_liability_handles_credit_cards() -> None:
    cash, liability = split_cash_and_liability(
        [
            ("bank", Decimal("25000.00")),
            ("alipay", Decimal("1200.50")),
            ("credit_card", Decimal("-3450.25")),
            ("credit_card", Decimal("100.00")),  # overpayment counts as cash
        ]
    )
    assert cash == Decimal("26300.50")
    assert liability == Decimal("3450.25")


def test_user_day_bounds_utc_shanghai_timezone() -> None:
    start_utc, end_utc = user_day_bounds_utc(date(2026, 12, 16), "Asia/Shanghai")
    # 2026-12-16 00:00+08:00 == 2026-12-15 16:00 UTC
    assert start_utc == datetime(2026, 12, 15, 16, 0, 0, tzinfo=UTC)
    assert end_utc == datetime(2026, 12, 16, 16, 0, 0, tzinfo=UTC)


def test_dashboard_routes_and_decimal_serialization() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/dashboard/today" in paths
    assert "/api/v1/dashboard/trends" in paths
    assert "/api/v1/dashboard/expenses" in paths
    assert "/api/v1/admin/snapshots/backfill" in paths

    today_out = DashboardTodayResponse(
        base_currency="CNY",
        as_of=datetime.now(UTC),
        net_worth=Decimal("123456.78"),
        total_assets=Decimal("126907.03"),
        cash_total=Decimal("26300.50"),
        invest_total=Decimal("100606.53"),
        liability_total=Decimal("3450.25"),
        today_pnl=Decimal("820.15"),
        today_pnl_pct=Decimal("0.82"),
        today_expense=Decimal("128.50"),
        today_income=Decimal("0.00"),
        has_estimated=True,
    )
    dumped = today_out.model_dump(mode="json")
    assert dumped["net_worth"] == "123456.78"
    assert isinstance(dumped["today_pnl"], str)

    trends_out = DashboardTrendsResponse(
        base_currency="CNY",
        range="30d",
        points=[
            TrendPointOut(
                date=date(2026, 12, 16),
                net_worth=Decimal("123456.78"),
                cash_total=Decimal("26300.50"),
                invest_total=Decimal("100606.53"),
                liability_total=Decimal("3450.25"),
                daily_pnl=Decimal("820.15"),
                daily_expense=Decimal("128.50"),
                has_estimated=True,
            )
        ],
        total_pnl_in_range=Decimal("820.15"),
        total_expense_in_range=Decimal("128.50"),
    )
    t_dump = trends_out.model_dump(mode="json")
    assert t_dump["points"][0]["daily_pnl"] == "820.15"
    assert uuid.UUID(str(uuid.uuid4()))
