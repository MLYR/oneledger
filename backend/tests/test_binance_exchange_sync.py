import hashlib
import hmac
import uuid
from datetime import UTC, datetime
from decimal import Decimal
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.api.v1.exchanges import _serialize_connection
from app.core.security import encrypt_secret
from app.db.models.exchange import ExchangeConnection
from app.db.models.user import User
from app.main import app
from app.services.exchange.binance_client import (
    BinanceApiError,
    BinanceReadOnlyClient,
    FuturesAccountSnapshot,
    IncomeTotals,
    NormalizedFuturesPosition,
    build_security_warnings,
    sign_query,
)
from app.services.exchange.binance_history_client import (
    _normalize_trade_row,
    merge_um_position_details,
)
from app.services.exchange.history_sync import build_time_windows
from app.services.exchange.sync_service import (
    build_sync_adjust_params,
    compute_transfer_immune_daily_pnl,
    merge_wallet_balances_dedup_ld,
    sync_exchange_connection,
)
from app.services.market.fx import FxRateData, FxService, normalize_fx_currency
from app.services.portfolio import ReplayEvent, replay_position_events


def test_stablecoin_fx_normalization_and_cache_lookup() -> None:
    for stable in ("USDT", "USDC", "FDUSD", "TUSD", "BUSD", "DAI"):
        assert normalize_fx_currency(stable) == "USD"
    assert normalize_fx_currency("cny") == "CNY"
    assert normalize_fx_currency("hkd") == "HKD"

    svc = FxService()
    svc.seed_rate(
        FxRateData(
            base_currency="USD",
            quote_currency="CNY",
            rate=Decimal("7.25000000"),
            source="test",
            stale=False,
            as_of=datetime.now(UTC),
        )
    )
    usdt_rate = svc.get_cached_rate("USDT", "CNY")
    assert usdt_rate is not None
    assert usdt_rate.base_currency == "USDT"
    assert usdt_rate.quote_currency == "CNY"
    assert usdt_rate.rate == Decimal("7.25000000")

    usdc_usd = svc.get_cached_rate("USDC", "USD")
    assert usdc_usd is not None
    assert usdc_usd.rate == Decimal("1.00000000")


def test_hmac_signature_and_secret_masking() -> None:
    secret = "test_secret_never_leak_999999"
    qs = sign_query({"recvWindow": 5000, "symbol": "BTCUSDT"}, secret, timestamp_ms=1700000000000)
    assert "signature=" in qs
    body, sig = qs.split("&signature=")
    expected = hmac.new(secret.encode("utf-8"), body.encode("utf-8"), hashlib.sha256).hexdigest()
    assert sig == expected

    raw_key = "binance_api_key_very_secret_abcd"
    conn = ExchangeConnection(
        id=uuid.uuid4(),
        user_id=uuid.uuid4(),
        exchange="binance",
        label="币安主账户",
        account_mode="portfolio_margin",
        api_key_enc=encrypt_secret(raw_key),
        api_secret_enc=encrypt_secret(secret),
        spot_account_id=uuid.uuid4(),
        sync_spot=True,
        sync_earn=True,
        sync_funding=True,
        sync_futures_um=True,
        sync_futures_cm=True,
        auto_sync_enabled=True,
        dust_threshold_usd=Decimal("1.00"),
        actual_equity_usd=Decimal("12500.50"),
        account_equity_usd=Decimal("12400.00"),
        futures_unrealized_usd=Decimal("250.50"),
        wallet_summary={},
        last_sync_status="ok",
        created_at=datetime.now(UTC),
    )
    out = _serialize_connection(conn, "币安资金户")
    dumped = out.model_dump_json()
    assert raw_key not in dumped
    assert secret not in dumped
    assert out.api_key_masked == "bin****abcd"


def test_api_restrictions_security_warnings() -> None:
    safe_perms = {
        "enableReading": True,
        "enableSpotAndMarginTrading": False,
        "enableFutures": False,
        "enablePortfolioMarginTrading": True,
        "enableWithdrawals": False,
        "enableInternalTransfer": False,
        "ipRestrict": True,
    }
    assert build_security_warnings(safe_perms, "portfolio_margin") == []

    risky_perms = {
        "enableReading": True,
        "enableSpotAndMarginTrading": True,
        "enableFutures": False,
        "enablePortfolioMarginTrading": False,
        "enableWithdrawals": True,
        "enableInternalTransfer": True,
        "ipRestrict": False,
    }
    warnings = build_security_warnings(risky_perms, "portfolio_margin")
    assert any("提现" in w for w in warnings)
    assert any("万向划转" in w for w in warnings)
    assert any("现货与杠杆" in w for w in warnings)
    assert any("-2015" in w for w in warnings)
    assert any("IP 白名单" in w for w in warnings)

    # Once a pure read-only Portfolio Margin connection has synced OK, omit the -2015 hint
    ok_warnings = build_security_warnings(risky_perms, "portfolio_margin", sync_ok=True)
    assert not any("-2015" in w for w in ok_warnings)
    assert any("提现" in w for w in ok_warnings)


def test_merge_wallets_dedups_simple_earn_ld_tokens_and_preserves_ldo() -> None:
    usd_prices = {
        "BTC": Decimal("90000"),
        "ETH": Decimal("3200"),
        "LDO": Decimal("2.1"),
        "USDT": Decimal("1"),
    }
    non_stable, stable_usd, skipped_ld = merge_wallet_balances_dedup_ld(
        spot={
            "LDUSDT": Decimal("500"),
            "LDBTC": Decimal("0.1"),
            "LDO": Decimal("100"),  # real token, MUST NOT be dropped
            "USDT": Decimal("200"),
            "ETH": Decimal("0.5"),
        },
        funding={"USDC": Decimal("150.25"), "BTC": Decimal("0.05")},
        earn={"USDT": Decimal("500"), "BTC": Decimal("0.1"), "FDUSD": Decimal("49.75")},
        usd_prices=usd_prices,
        dedup_ld_tokens=True,
    )
    assert set(skipped_ld) == {"LDUSDT", "LDBTC"}
    assert stable_usd == Decimal("900.00")
    assert non_stable["BTC"] == Decimal("0.15")
    assert non_stable["ETH"] == Decimal("0.5")
    assert non_stable["LDO"] == Decimal("100")


def test_coin_m_positions_and_income_convert_to_usd_and_ignore_transfers() -> None:
    client = BinanceReadOnlyClient("dummy_key_1234", "dummy_secret_1234")
    usd_prices = {"BTC": Decimal("90000"), "ETH": Decimal("3000"), "USDT": Decimal("1")}

    cm_rows = [
        {
            "symbol": "BTCUSD_PERP",
            "positionSide": "BOTH",
            "positionAmt": "10",
            "entryPrice": "85000",
            "markPrice": "90000",
            "liquidationPrice": "70000",
            "leverage": "5",
            "marginType": "cross",
            "notionalValue": "0.1000",  # in BTC
            "unRealizedProfit": "0.0050",  # in BTC
            "marginAsset": "BTC",
        }
    ]
    normalized = client._normalize_positions(cm_rows, "CM", usd_prices)
    assert len(normalized) == 1
    p = normalized[0]
    assert p.position_side == "LONG"
    assert p.notional_usd == Decimal("9000.00")
    assert p.unrealized_pnl_usd == Decimal("450.00")

    # Daily PnL immune to transfers
    income = IncomeTotals(
        realized_pnl_usd=Decimal("120.50"),
        funding_fee_usd=Decimal("-5.25"),
        commission_usd=Decimal("-2.10"),
    )
    daily_pnl = compute_transfer_immune_daily_pnl(
        today_income=income,
        unrealized_now_usd=Decimal("450.00"),
        prev_unrealized_usd=Decimal("300.00"),
    )
    # 120.50 - 5.25 - 2.10 + (450 - 300) = 263.15
    assert daily_pnl == Decimal("263.15")

    # First day without previous unrealized baseline should NOT inflate PnL by legacy unrealized
    first_day = compute_transfer_immune_daily_pnl(
        today_income=income,
        unrealized_now_usd=Decimal("450.00"),
        prev_unrealized_usd=None,
    )
    assert first_day == Decimal("113.15")


def test_adjust_preserves_manual_avg_cost_and_zeroing() -> None:
    now = datetime.now(UTC)
    events = [
        ReplayEvent("INITIAL", Decimal("1.0"), Decimal("60000"), Decimal("0"), Decimal("7.2"), now),
        # Quantity sync ADJUST with unit_price=0 must keep avg_cost=60000 intact
        ReplayEvent("ADJUST", Decimal("0.5"), Decimal("0"), Decimal("0"), Decimal("7.2"), now),
    ]
    state = replay_position_events(events)
    assert state.quantity == Decimal("1.5000000000")
    assert state.avg_cost == Decimal("60000.0000000000")
    assert state.avg_cost_fx == Decimal("7.20000000")

    # Zeroing sold-out coin
    zero_state = replay_position_events(
        [
            *events,
            ReplayEvent("ADJUST", Decimal("-1.5"), Decimal("0"), Decimal("0"), Decimal("7.2"), now),
        ]
    )
    assert zero_state.quantity == Decimal("0.0000000000")
    assert zero_state.avg_cost == Decimal("0.0000000000")


@pytest.mark.asyncio
async def test_fetch_income_totals_ignores_transfer_entries() -> None:
    client = BinanceReadOnlyClient("dummy_key_1234", "dummy_secret_1234")
    mock_rows = [
        {"incomeType": "TRANSFER", "income": "10000", "asset": "USDT"},
        {"incomeType": "INTERNAL_TRANSFER", "income": "5000", "asset": "USDT"},
        {"incomeType": "REALIZED_PNL", "income": "0.01", "asset": "BTC"},
        {"incomeType": "FUNDING_FEE", "income": "-0.001", "asset": "BTC"},
        {"incomeType": "COMMISSION", "income": "-0.0005", "asset": "BTC"},
    ]

    async def fake_request(*_args: object, **_kwargs: object) -> list[dict[str, str]]:
        return mock_rows

    client._request = MagicMock(side_effect=fake_request)  # type: ignore[method-assign]
    totals = await client.fetch_income_totals(
        "portfolio_margin", "CM", 1700000000000, {"BTC": Decimal("90000")}
    )
    assert totals.realized_pnl_usd == Decimal("900.00")
    assert totals.funding_fee_usd == Decimal("-90.00")
    assert totals.commission_usd == Decimal("-45.00")


def test_exchange_routes_registered() -> None:
    paths = set(app.openapi()["paths"].keys())
    expected_paths = {
        "/api/v1/exchanges/connections",
        "/api/v1/exchanges/connections/{connection_id}",
        "/api/v1/exchanges/connections/test-credentials",
        "/api/v1/exchanges/connections/{connection_id}/test",
        "/api/v1/exchanges/connections/{connection_id}/sync",
        "/api/v1/exchanges/sync-all",
        "/api/v1/exchanges/futures",
        "/api/v1/exchanges/futures/trades",
        "/api/v1/exchanges/futures/incomes",
    }
    assert expected_paths.issubset(paths)


def test_position_detail_merge_and_history_windows_and_trades() -> None:
    pos = NormalizedFuturesPosition(
        market_type="UM",
        symbol="SNXXUSDT",
        position_side="LONG",
        position_amt=Decimal("10"),
        entry_price=Decimal("15"),
        mark_price=Decimal("14"),
        liquidation_price=None,
        leverage=10,
        margin_type="cross",
        notional_usd=Decimal("140.00"),
        unrealized_pnl_usd=Decimal("-10.00"),
        margin_asset="USDT",
    )
    merge_um_position_details(
        [pos],
        {
            ("SNXXUSDT", "LONG"): {
                "initialMargin": "14.00",
                "maintMargin": "7.00",
                "openOrderInitialMargin": "2.50",
                "bidNotional": "10.00",
                "askNotional": "25.00",
                "breakEvenPrice": "15.12",
                "updateTime": 1797922945335,
            }
        },
    )
    assert pos.initial_margin_usd == Decimal("14.00")
    assert pos.maint_margin_usd == Decimal("7.00")
    assert pos.open_order_initial_margin_usd == Decimal("2.50")
    assert pos.bid_notional_usd == Decimal("10.00")
    assert pos.ask_notional_usd == Decimal("25.00")
    assert pos.break_even_price == Decimal("15.12")
    assert pos.position_updated_at is not None

    # 28d splits into <= 4 slices, each <= 7d - 60s
    end_ms = 1798000000000
    start_ms = end_ms - 28 * 86400 * 1000
    wins = build_time_windows(start_ms, end_ms)
    assert 1 <= len(wins) <= 4
    for ws, we in wins:
        assert we - ws <= 7 * 86400 * 1000 - 60_000

    # Trade normalization
    trade = _normalize_trade_row(
        {
            "symbol": "MUUUSDT",
            "id": 39473316,
            "orderId": 975989586,
            "side": "BUY",
            "positionSide": "LONG",
            "price": "14.03",
            "qty": "3.56",
            "quoteQty": "49.9468",
            "realizedPnl": "0",
            "commission": "0.01997",
            "commissionAsset": "USDT",
            "maker": False,
            "time": 1797929756979,
        },
        "UM",
        {"USDT": Decimal("1")},
    )
    assert trade is not None
    assert trade.trade_id == 39473316
    assert trade.quote_qty_usd == Decimal("49.95")
    assert trade.commission_usd == Decimal("0.02")


def test_reentry_after_zeroing_restores_cost_basis() -> None:
    now = datetime.now(UTC)
    # 1. Previously zeroed position -> re-entering 0.4 BTC at market price 92000
    diff, adj_price, adj_fx, note = build_sync_adjust_params(
        cur_quantity=Decimal("0"),
        cur_avg_cost_fx=Decimal("7.1"),
        target_qty=Decimal("0.4"),
        market_price=Decimal("92000"),
        usd_to_base=Decimal("7.25"),
    )
    assert diff == Decimal("0.4")
    assert adj_price == Decimal("92000")
    assert adj_fx == Decimal("7.25")
    assert "重新建仓" in note

    reentered = replay_position_events(
        [
            ReplayEvent(
                "INITIAL", Decimal("1.0"), Decimal("60000"), Decimal("0"), Decimal("7.1"), now
            ),
            ReplayEvent("ADJUST", Decimal("-1.0"), Decimal("0"), Decimal("0"), Decimal("7.1"), now),
            ReplayEvent("ADJUST", diff, adj_price, Decimal("0"), adj_fx, now),
        ]
    )
    assert reentered.quantity == Decimal("0.4000000000")
    assert reentered.avg_cost == Decimal("92000.0000000000")
    assert reentered.avg_cost_fx == Decimal("7.25000000")

    # 2. Active holding quantity calibration still keeps manual avg_cost untouched
    diff2, adj_price2, adj_fx2, _ = build_sync_adjust_params(
        cur_quantity=Decimal("0.4"),
        cur_avg_cost_fx=Decimal("7.25"),
        target_qty=Decimal("0.6"),
        market_price=Decimal("95000"),
        usd_to_base=Decimal("7.30"),
    )
    assert diff2 == Decimal("0.2")
    assert adj_price2 == Decimal("0")
    assert adj_fx2 == Decimal("7.25")


@pytest.mark.asyncio
async def test_partial_wallet_and_um_failures_preserve_existing_data() -> None:
    conn = ExchangeConnection(
        id=uuid.uuid4(),
        user_id=uuid.uuid4(),
        exchange="binance",
        label="币安测试",
        account_mode="portfolio_margin",
        api_key_enc="enc_k",
        api_secret_enc="enc_s",
        spot_account_id=uuid.uuid4(),
        sync_spot=True,
        sync_earn=True,
        sync_funding=False,
        sync_futures_um=True,
        sync_futures_cm=True,
        auto_sync_enabled=True,
        dust_threshold_usd=Decimal("1.00"),
        actual_equity_usd=Decimal("1000.00"),
        account_equity_usd=Decimal("1000.00"),
        futures_unrealized_usd=Decimal("50.00"),
        wallet_summary={},
        last_sync_status="ok",
        created_at=datetime.now(UTC),
    )
    user = User(
        id=conn.user_id,
        email="u@example.com",
        password_hash="h",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )

    mock_client = MagicMock(spec=BinanceReadOnlyClient)
    mock_client.fetch_spot_ticker_prices = AsyncMock(return_value={"BTC": Decimal("90000")})
    mock_client.fetch_spot_balances = AsyncMock(return_value={"BTC": Decimal("0.1")})
    # Simple Earn fails -> must NOT wipe spot/cash
    mock_client.fetch_simple_earn_balances = AsyncMock(
        side_effect=BinanceApiError(500, "earn timeout")
    )
    mock_client.fetch_pm_account = AsyncMock(
        return_value=FuturesAccountSnapshot(
            actual_equity_usd=Decimal("2000.00"),
            account_equity_usd=Decimal("2000.00"),
            account_status="NORMAL",
        )
    )
    mock_client.fetch_pm_balances = AsyncMock(return_value=[])
    # UM positions fail -> must ONLY delete CM market_type rows
    mock_client.fetch_um_positions = AsyncMock(side_effect=BinanceApiError(500, "um timeout"))
    cm_pos = NormalizedFuturesPosition(
        market_type="CM",
        symbol="BTCUSD_PERP",
        position_side="LONG",
        position_amt=Decimal("1"),
        entry_price=Decimal("88000"),
        mark_price=Decimal("90000"),
        liquidation_price=None,
        leverage=5,
        margin_type="cross",
        notional_usd=Decimal("100.00"),
        unrealized_pnl_usd=Decimal("2.50"),
        margin_asset="BTC",
    )
    mock_client.fetch_cm_positions = AsyncMock(return_value=[cm_pos])
    mock_client.fetch_income_totals = AsyncMock(return_value=IncomeTotals())

    executed_stmts: list[object] = []

    async def fake_execute(stmt: object) -> MagicMock:
        executed_stmts.append(stmt)
        res = MagicMock()
        res.scalars.return_value.all.return_value = [Decimal("12.00"), Decimal("2.50")]
        return res

    db = MagicMock()
    db.execute = AsyncMock(side_effect=fake_execute)
    db.scalar = AsyncMock(return_value=Decimal("10.00"))
    db.flush = AsyncMock()
    db.commit = AsyncMock()
    db.add = MagicMock()

    with patch(
        "app.services.exchange.sync_service.sync_spot_and_cash", new_callable=AsyncMock
    ) as mock_spot_sync:
        summary = await sync_exchange_connection(db, conn, user, client=mock_client)

    # Wallet partial failure must skip destructive spot/cash sync completely
    mock_spot_sync.assert_not_awaited()
    assert summary.status == "partial"
    assert conn.last_sync_status == "partial"
    assert any("已跳过现货清仓" in w for w in summary.warnings)

    # DELETE on exchange_futures_positions must be scoped strictly to market_type IN ('CM')
    delete_sqls = [
        str(s.compile(compile_kwargs={"literal_binds": True}))
        for s in executed_stmts
        if str(s).startswith("DELETE")
    ]
    assert len(delete_sqls) == 1
    assert "CM" in delete_sqls[0]
    assert "UM" not in delete_sqls[0]
    # Unrealized PnL sums retained UM + synced CM from DB
    assert conn.futures_unrealized_usd == Decimal("14.50")
    assert summary.futures_positions_count == 2

