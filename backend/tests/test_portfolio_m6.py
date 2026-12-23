import uuid
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from typing import Any

import pytest
from fastapi import HTTPException
from httpx import ASGITransport, AsyncClient

from app.api.deps import get_current_user
from app.api.v1 import investments as investments_api
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Transaction
from app.db.models.user import User
from app.db.session import get_db
from app.main import app
from app.schemas.investments import PositionItemOut
from app.services.market.base import QuoteData
from app.services.market.fx import FxRateData
from app.services.portfolio import (
    ReplayEvent,
    compute_pnl_breakdown,
    create_investment_tx_atomic,
    delete_investment_tx_atomic,
    replay_position_events,
    update_investment_tx_atomic,
)


def test_weighted_average_cost_fx_and_sell_replay() -> None:
    t0 = datetime(2026, 1, 10, 10, 0, tzinfo=UTC)
    events = [
        # Buy 10 shares @ $100, fee $10, fx 7.00 -> cost_native = 1010, avg_cost = 101.0
        ReplayEvent("BUY", Decimal("10"), Decimal("100"), Decimal("10"), Decimal("7.00"), t0),
        # Buy 10 shares @ $120, fee $10, fx 7.20 -> cost_native_add = 1210
        # Total qty = 20, total cost = 2220 -> avg_cost = 111.0
        # avg_cost_fx = (1010*7.00 + 1210*7.20) / 2220 = 15782 / 2220 = 7.10900901
        ReplayEvent(
            "BUY",
            Decimal("10"),
            Decimal("120"),
            Decimal("10"),
            Decimal("7.20"),
            t0 + timedelta(days=1),
        ),
        # Sell 5 shares @ $130, fee $5 -> realized = 5*(130 - 111) - 5 = 90.00
        ReplayEvent(
            "SELL",
            Decimal("5"),
            Decimal("130"),
            Decimal("5"),
            Decimal("7.25"),
            t0 + timedelta(days=2),
        ),
    ]
    state = replay_position_events(events)
    assert state.quantity == Decimal("15.0000000000")
    assert state.avg_cost == Decimal("111.0000000000")
    assert state.avg_cost_fx == Decimal("7.10900901")
    assert state.realized_pnl == Decimal("90.00")
    assert state.dividend_total == Decimal("0.00")


def test_boundary_events_dividend_reinvest_split_airdrop_adjust() -> None:
    t0 = datetime(2026, 2, 1, 10, 0, tzinfo=UTC)
    events = [
        # Initial 100 @ 10.00 (cost = 1000)
        ReplayEvent("INITIAL", Decimal("100"), Decimal("10"), Decimal("0"), Decimal("1"), t0),
        # Cash dividend: 100 * 0.50 - 0 = 50.00
        ReplayEvent(
            "DIVIDEND_CASH",
            Decimal("100"),
            Decimal("0.50"),
            Decimal("0"),
            Decimal("1"),
            t0 + timedelta(days=1),
        ),
        # Reinvest 25 shares at unit_price=0 -> qty=125, avg_cost=1000/125=8.00
        ReplayEvent(
            "DIVIDEND_REINVEST",
            Decimal("25"),
            Decimal("0"),
            Decimal("0"),
            Decimal("1"),
            t0 + timedelta(days=2),
        ),
        # 2-for-1 split -> qty=250, avg_cost=4.00 (total cost still 1000)
        ReplayEvent(
            "SPLIT", Decimal("2"), Decimal("0"), Decimal("0"), Decimal("1"), t0 + timedelta(days=3)
        ),
        # Airdrop 50 units @ 0 -> qty=300, avg_cost=1000/300=3.3333333333
        ReplayEvent(
            "AIRDROP",
            Decimal("50"),
            Decimal("0"),
            Decimal("0"),
            Decimal("1"),
            t0 + timedelta(days=4),
        ),
    ]
    state = replay_position_events(events)
    assert state.quantity == Decimal("300.0000000000")
    assert state.avg_cost == Decimal("3.3333333333")
    assert state.dividend_total == Decimal("50.00")


def test_sell_exceeding_quantity_raises_400() -> None:
    t0 = datetime(2026, 3, 1, 10, 0, tzinfo=UTC)
    with pytest.raises(HTTPException) as exc_info:
        replay_position_events(
            [
                ReplayEvent("BUY", Decimal("5"), Decimal("100"), Decimal("0"), Decimal("1"), t0),
                ReplayEvent(
                    "SELL",
                    Decimal("6"),
                    Decimal("110"),
                    Decimal("0"),
                    Decimal("1"),
                    t0 + timedelta(days=1),
                ),
            ]
        )
    assert exc_info.value.status_code == 400


def test_fx_and_asset_pnl_decomposition_identity() -> None:
    # Q=10, avg_cost=100, avg_cost_fx=7.00 -> cost=7000
    # latest=120, prev=115, current_fx=7.30 -> mv=8760, unrealized=1760
    # asset_pnl = 10 * (120-100) * 7.00 = 1400.00
    # fx_pnl    = 10 * 120 * (7.30-7.00) = 360.00
    # 1400 + 360 == 1760
    # today_pnl = 10 * (120-115) * 7.30 = 365.00
    pnl = compute_pnl_breakdown(
        quantity=Decimal("10"),
        avg_cost=Decimal("100"),
        avg_cost_fx=Decimal("7.00"),
        latest_price=Decimal("120"),
        current_fx=Decimal("7.30"),
        prev_close=Decimal("115"),
        realized_pnl_native=Decimal("50"),
        dividend_total_native=Decimal("10"),
    )
    assert pnl.cost_basis_base == Decimal("7000.00")
    assert pnl.market_value_base == Decimal("8760.00")
    assert pnl.asset_pnl_base == Decimal("1400.00")
    assert pnl.fx_pnl_base == Decimal("360.00")
    assert pnl.unrealized_pnl_base == Decimal("1760.00")
    assert pnl.asset_pnl_base + pnl.fx_pnl_base == pnl.unrealized_pnl_base
    assert pnl.today_pnl_base == Decimal("365.00")
    assert pnl.realized_pnl_base == Decimal("365.00")
    assert pnl.dividend_total_base == Decimal("73.00")


def test_flow_adjusted_today_pnl_same_day_buy_and_partial_sell() -> None:
    from app.services.portfolio import compute_flow_adjusted_today_pnl

    t0 = datetime(2026, 12, 23, 2, 28, tzinfo=UTC)
    # 1. Held 1000 @ prev_close 2.64, bought 300 @ 2.60 (fee 0) -> latest 2.59
    #    1000*(2.59-2.64) + 300*(2.59-2.60) = -50 - 3 = -53.00; pct = -53 / 3420 = -1.55%
    pnl_no_fee, pct_no_fee = compute_flow_adjusted_today_pnl(
        ending_qty=Decimal("1300"),
        latest_price=Decimal("2.59"),
        prev_close=Decimal("2.64"),
        current_fx=Decimal("1"),
        today_events=[
            ReplayEvent("BUY", Decimal("300"), Decimal("2.60"), Decimal("0"), Decimal("1"), t0)
        ],
    )
    assert pnl_no_fee == Decimal("-53.00")
    assert pct_no_fee == Decimal("-1.55")

    # 2. Same trade with fee 5.00 -> -58.00; pct = -58 / 3425 = -1.69%
    pnl_with_fee, pct_with_fee = compute_flow_adjusted_today_pnl(
        ending_qty=Decimal("1300"),
        latest_price=Decimal("2.59"),
        prev_close=Decimal("2.64"),
        current_fx=Decimal("1"),
        today_events=[
            ReplayEvent("BUY", Decimal("300"), Decimal("2.60"), Decimal("5"), Decimal("1"), t0)
        ],
    )
    assert pnl_with_fee == Decimal("-58.00")
    assert pct_with_fee == Decimal("-1.69")

    # 3. Partial SELL: held 1000 @ prev_close 10, sold 400 @ 12 (fee 5), close 9 -> ending 600
    #    Remaining 600 * (9-10) = -600; sold 400 * (12-10) - 5 = +795 -> total +195.00
    pnl_sell, pct_sell = compute_flow_adjusted_today_pnl(
        ending_qty=Decimal("600"),
        latest_price=Decimal("9.00"),
        prev_close=Decimal("10.00"),
        current_fx=Decimal("1"),
        today_events=[
            ReplayEvent("SELL", Decimal("-400"), Decimal("12.00"), Decimal("5"), Decimal("1"), t0)
        ],
    )
    assert pnl_sell == Decimal("195.00")
    assert pct_sell == Decimal("1.95")

    # 4. Brand-new same-day BUY (opening_qty = 0): bought 300 @ 2.60, latest 2.59, fee 0 -> -3.00
    pnl_new, pct_new = compute_flow_adjusted_today_pnl(
        ending_qty=Decimal("300"),
        latest_price=Decimal("2.59"),
        prev_close=Decimal("2.64"),
        current_fx=Decimal("1"),
        today_events=[
            ReplayEvent("BUY", Decimal("300"), Decimal("2.60"), Decimal("0"), Decimal("1"), t0)
        ],
    )
    assert pnl_new == Decimal("-3.00")
    assert pct_new == Decimal("-0.38")


class _FakeScalars:
    def __init__(self, rows: list[Any]) -> None:
        self._rows = rows

    def all(self) -> list[Any]:
        return list(self._rows)


class _FakeResult:
    def __init__(self, rows: list[Any]) -> None:
        self._rows = rows

    def scalars(self) -> _FakeScalars:
        return _FakeScalars(self._rows)

    def all(self) -> list[Any]:
        return list(self._rows)


class _InMemoryPortfolioDB:
    """Minimal in-memory async session stub for testing M6 portfolio atomic workflows."""

    def __init__(self, account: Account) -> None:
        self.accounts: dict[uuid.UUID, Account] = {account.id: account}
        self.assets: dict[uuid.UUID, Asset] = {}
        self.positions: dict[tuple[uuid.UUID, uuid.UUID, uuid.UUID], Position] = {}
        self.inv_txs: dict[uuid.UUID, InvestmentTransaction] = {}
        self.ledger_txs: dict[uuid.UUID, Transaction] = {}

    def add(self, obj: Any) -> None:
        now = datetime.now(UTC)
        if isinstance(obj, Asset):
            if obj.id is None:
                obj.id = uuid.uuid4()
            self.assets[obj.id] = obj
        elif isinstance(obj, InvestmentTransaction):
            if obj.id is None:
                obj.id = uuid.uuid4()
            if obj.created_at is None:
                obj.created_at = now
            self.inv_txs[obj.id] = obj
        elif isinstance(obj, Position):
            if obj.id is None:
                obj.id = uuid.uuid4()
            self.positions[(obj.user_id, obj.account_id, obj.asset_id)] = obj
        elif isinstance(obj, Transaction):
            if obj.id is None:
                obj.id = uuid.uuid4()
            self.ledger_txs[obj.id] = obj

    async def flush(self) -> None:
        return None

    async def commit(self) -> None:
        return None

    async def refresh(self, _obj: Any) -> None:
        return None

    async def delete(self, obj: Any) -> None:
        if isinstance(obj, InvestmentTransaction):
            self.inv_txs.pop(obj.id, None)
        elif isinstance(obj, Transaction):
            self.ledger_txs.pop(obj.id, None)

    async def scalar(self, stmt: Any) -> Any:
        compiled = str(stmt)
        where_clause = compiled.split("WHERE", 1)[1] if "WHERE" in compiled else ""
        params = stmt.compile().params
        if "FROM investment_transactions" in compiled:
            if "idempotency_key" in where_clause:
                idem = next((v for k, v in params.items() if "idempotency_key" in k), None)
                uid = next((v for k, v in params.items() if "user_id" in k), None)
                for tx in self.inv_txs.values():
                    if tx.user_id == uid and tx.idempotency_key == idem:
                        return tx
                return None
            tx_id = next((v for k, v in params.items() if k.startswith("id")), None)
            return self.inv_txs.get(tx_id)
        if "FROM accounts" in compiled:
            acc_id = next((v for k, v in params.items() if k.startswith("id")), None)
            return self.accounts.get(acc_id)
        if "FROM assets" in compiled:
            if "symbol" in where_clause:
                sym = next((v for k, v in params.items() if "symbol" in k), None)
                cls = next((v for k, v in params.items() if "asset_class" in k), None)
                for a in self.assets.values():
                    if a.symbol == sym and a.asset_class == cls:
                        return a
                return None
            aid = next((v for k, v in params.items() if k.startswith("id")), None)
            return self.assets.get(aid)
        if "FROM positions" in compiled:
            uid = next((v for k, v in params.items() if "user_id" in k), None)
            acc_id = next((v for k, v in params.items() if "account_id" in k), None)
            aid = next((v for k, v in params.items() if "asset_id" in k), None)
            return self.positions.get((uid, acc_id, aid))
        if "FROM transactions" in compiled:
            tid = next((v for k, v in params.items() if k.startswith("id")), None)
            return self.ledger_txs.get(tid)
        return None

    async def execute(self, stmt: Any) -> _FakeResult:
        compiled = str(stmt)
        params = stmt.compile().params
        if "FROM investment_transactions" in compiled:
            uid = next((v for k, v in params.items() if "user_id" in k), None)
            acc_id = next((v for k, v in params.items() if "account_id" in k), None)
            aid = next((v for k, v in params.items() if "asset_id" in k), None)
            matched = [
                tx
                for tx in self.inv_txs.values()
                if tx.user_id == uid and tx.account_id == acc_id and tx.asset_id == aid
            ]
            matched.sort(key=lambda t: (t.occurred_at, t.created_at, t.id))
            return _FakeResult(matched)
        if "FROM positions" in compiled:
            rows = []
            for pos in self.positions.values():
                if "quantity >" in compiled and pos.quantity <= Decimal("0"):
                    continue
                rows.append((pos, self.assets[pos.asset_id], self.accounts[pos.account_id]))
            return _FakeResult(rows)
        if "FROM qdii_valuation_config" in compiled:
            return _FakeResult([])
        return _FakeResult([])


def test_position_decimal_string_serialization() -> None:
    item = PositionItemOut(
        position_id=uuid.uuid4(),
        account_id=uuid.uuid4(),
        account_name="IBKR USD",
        asset_id=uuid.uuid4(),
        asset_class="US_STOCK",
        symbol="AAPL",
        name="Apple Inc.",
        currency="USD",
        quantity=Decimal("10.0000000000"),
        avg_cost=Decimal("200.5000000000"),
        avg_cost_fx=Decimal("7.00000000"),
        realized_pnl=Decimal("0.00"),
        dividend_total=Decimal("0.00"),
        latest_price=Decimal("220.00"),
        prev_close=Decimal("210.00"),
        change_pct=Decimal("4.76"),
        base_currency="CNY",
        current_fx_rate=Decimal("7.25000000"),
        cost_basis_base=Decimal("14035.00"),
        market_value_native=Decimal("2200.00"),
        market_value_base=Decimal("15950.00"),
        unrealized_pnl_base=Decimal("1915.00"),
        unrealized_pnl_pct=Decimal("13.64"),
        asset_pnl_base=Decimal("1365.00"),
        fx_pnl_base=Decimal("550.00"),
        today_pnl_base=Decimal("725.00"),
        realized_pnl_base=Decimal("0.00"),
        dividend_total_base=Decimal("0.00"),
    )
    dumped = item.model_dump(mode="json")
    assert isinstance(dumped["market_value_base"], str)
    assert dumped["asset_pnl_base"] == "1365.00"
    assert dumped["fx_pnl_base"] == "550.00"


@pytest.mark.asyncio
async def test_investments_atomic_workflow_idempotency_and_positions_api(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    class _FakeAgg:
        async def get_live_quotes(
            self, asset_class: str, symbols: list[str], *, force_refresh: bool = False
        ) -> dict[str, QuoteData]:
            return {
                sym.upper(): QuoteData(
                    asset_class=asset_class,
                    symbol=sym.upper(),
                    name="Apple Inc.",
                    currency="USD",
                    price=Decimal("220.00"),
                    prev_close=Decimal("210.00"),
                    change_amount=Decimal("10.00"),
                    change_pct=Decimal("4.76"),
                    is_estimated=False,
                    stale=False,
                    source="fake_us",
                )
                for sym in symbols
            }

    class _FakeFx:
        async def get_rate(
            self, base: str, quote: str, *, force_refresh: bool = False
        ) -> FxRateData:
            return FxRateData(
                base_currency=base,
                quote_currency=quote,
                rate=Decimal("7.25000000"),
                source="fake_fx",
                stale=False,
                as_of=datetime.now(UTC),
            )

    monkeypatch.setattr(investments_api, "get_quote_aggregator", lambda: _FakeAgg())
    monkeypatch.setattr(investments_api, "get_fx_service", lambda: _FakeFx())

    user_id = uuid.uuid4()
    fake_user = User(
        id=user_id,
        email="m6@example.com",
        password_hash="hashed",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    account = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="IBKR USD",
        account_type="brokerage_cash",
        currency="USD",
        initial_balance=Decimal("5000.00"),
        current_balance=Decimal("5000.00"),
        is_archived=False,
        sort_order=0,
    )
    fake_db = _InMemoryPortfolioDB(account)

    from app.schemas.investments import InvestmentTxCreate, InvestmentTxUpdate

    # 1. Atomic BUY with linked cash deduction + idempotency
    buy_payload = InvestmentTxCreate(
        account_id=account.id,
        asset_class="US_STOCK",
        symbol="AAPL",
        asset_name="Apple Inc.",
        event_type="BUY",
        quantity_delta=Decimal("10"),
        unit_price=Decimal("200.00"),
        fee=Decimal("5.00"),
        currency="USD",
        fx_rate_used=Decimal("7.00"),
        occurred_at=datetime(2026, 12, 10, 10, 0, tzinfo=UTC),
        link_cash_account=True,
    )
    tx1, _asset1, _acc1 = await create_investment_tx_atomic(
        fake_db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=buy_payload,
        fx_rate_resolved=Decimal("7.00"),
        idempotency_key="idem-aapl-1",
    )
    tx1_dup, _, _ = await create_investment_tx_atomic(
        fake_db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=buy_payload,
        fx_rate_resolved=Decimal("7.00"),
        idempotency_key="idem-aapl-1",
    )
    assert tx1_dup.id == tx1.id
    assert account.current_balance == Decimal("2995.00")

    # 2. Query GET /api/v1/positions via FastAPI with dependency overrides
    async def _override_db():
        yield fake_db

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_current_user] = lambda: fake_user
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            pos_r = await client.get("/api/v1/positions")
            assert pos_r.status_code == 200
            body = pos_r.json()
            assert len(body["items"]) == 1
            item = body["items"][0]
            assert item["symbol"] == "AAPL"
            assert Decimal(item["avg_cost"]) == Decimal("200.5")
            assert (
                Decimal(item["asset_pnl_base"]) + Decimal(item["fx_pnl_base"])
                == Decimal(item["unrealized_pnl_base"])
            )
            assert Decimal(body["summary"]["total_market_value"]) == Decimal("15950.00")

            # 3. Update historical unit_price -> replay recomputes avg_cost to 190.5
            await update_investment_tx_atomic(
                fake_db,  # type: ignore[arg-type]
                user_id=user_id,
                tx_id=tx1.id,
                payload=InvestmentTxUpdate(unit_price=Decimal("190.00")),
            )
            pos_r2 = await client.get("/api/v1/positions")
            assert Decimal(pos_r2.json()["items"][0]["avg_cost"]) == Decimal("190.5")

            # 4. Delete tx -> cash restored to 5000.00 & active positions empty
            await delete_investment_tx_atomic(
                fake_db,  # type: ignore[arg-type]
                user_id=user_id,
                tx_id=tx1.id,
            )
            assert account.current_balance == Decimal("5000.00")
            pos_r3 = await client.get("/api/v1/positions")
            assert pos_r3.json()["items"] == []
    finally:
        app.dependency_overrides.clear()
