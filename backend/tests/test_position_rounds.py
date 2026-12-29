"""持仓轮次切分与已清仓汇总回归测试。"""

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

import pytest
from httpx import ASGITransport, AsyncClient

from app.api.deps import get_current_user
from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account
from app.db.models.user import User
from app.db.session import get_db
from app.main import app
from app.schemas.investments import InvestmentTxCreate
from app.services.portfolio import create_investment_tx_atomic
from app.services.position_rounds import RoundTxInput, compute_position_rounds


def _ev(
    etype: str,
    qty: str,
    price: str,
    day: tuple[int, int, int],
    *,
    fee: str = "0",
    fx: str = "1",
) -> RoundTxInput:
    return RoundTxInput(
        id=uuid.uuid4(),
        event_type=etype,
        quantity_delta=Decimal(qty),
        unit_price=Decimal(price),
        fee=Decimal(fee),
        fx_rate_used=Decimal(fx),
        occurred_at=datetime(day[0], day[1], day[2], 10, 0, tzinfo=UTC),
    )


def test_rounds_late_dividend_attaches_to_closed_round() -> None:
    tz = ZoneInfo("Asia/Shanghai")
    evs = [
        _ev("BUY", "100", "10.00", (2026, 1, 1), fee="5"),
        _ev("SELL", "-100", "12.00", (2026, 1, 10), fee="5"),
        # 除息后迟到现金分红：应归属第 1 轮，不得创建 0 份额第 2 轮。
        _ev("DIVIDEND_CASH", "0", "30.00", (2026, 1, 20)),
    ]
    rounds = compute_position_rounds(
        evs,
        current_fx=Decimal("1"),
        latest_price=Decimal("15.00"),
        today_local=date(2026, 2, 1),
        tz=tz,
    )
    assert len(rounds) == 1
    r1 = rounds[0]
    assert r1.status == "closed"
    assert r1.started_at == date(2026, 1, 1)
    assert r1.ended_at == date(2026, 1, 10)
    assert r1.holding_days == 10
    assert r1.buy_cost_base == Decimal("1005.00")
    assert r1.realized_pnl_base == Decimal("190.00")
    assert r1.dividend_base == Decimal("30.00")
    assert r1.unrealized_pnl_base == Decimal("0.00")
    assert r1.total_pnl_base == Decimal("220.00")
    assert r1.return_pct == Decimal("21.89")
    assert r1.tx_count == 3


def test_rounds_rebuy_starts_fresh_round_and_preserves_total() -> None:
    tz = ZoneInfo("Asia/Shanghai")
    evs = [
        _ev("BUY", "100", "10.00", (2026, 1, 1)),
        _ev("SELL", "-100", "12.00", (2026, 1, 11)),  # +200
        _ev("BUY", "50", "20.00", (2026, 6, 1)),  # 第 2 轮，成本 1000
    ]
    rounds = compute_position_rounds(
        evs,
        current_fx=Decimal("1"),
        latest_price=Decimal("18.00"),  # 第 2 轮浮亏 -100
        today_local=date(2026, 6, 5),
        tz=tz,
    )
    assert len(rounds) == 2
    r1, r2 = rounds
    assert r1.round_no == 1 and r1.status == "closed"
    assert r1.total_pnl_base == Decimal("200.00")
    assert r2.round_no == 2 and r2.status == "open"
    assert r2.started_at == date(2026, 6, 1)
    assert r2.ended_at is None
    assert r2.holding_days == 5
    assert r2.buy_cost_base == Decimal("1000.00")
    assert r2.unrealized_pnl_base == Decimal("-100.00")
    assert r2.total_pnl_base == Decimal("-100.00")
    assert r2.return_pct == Decimal("-10.00")
    assert r1.total_pnl_base + r2.total_pnl_base == Decimal("100.00")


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


class _ClosedPosMemoryDB:
    """轻量内存数据库替身：用于验证 list_positions 含已清仓汇总与明细返回。"""

    def __init__(self, account: Account) -> None:
        self.accounts: dict[uuid.UUID, Account] = {account.id: account}
        self.assets: dict[uuid.UUID, Asset] = {}
        self.positions: dict[tuple[uuid.UUID, uuid.UUID, uuid.UUID], Position] = {}
        self.inv_txs: dict[uuid.UUID, InvestmentTransaction] = {}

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

    async def flush(self) -> None:
        return None

    async def commit(self) -> None:
        return None

    async def refresh(self, _obj: Any) -> None:
        return None

    async def scalar(self, stmt: Any) -> Any:
        compiled = str(stmt)
        where_clause = compiled.split("WHERE", 1)[1] if "WHERE" in compiled else ""
        params = stmt.compile().params
        if "FROM investment_transactions" in compiled:
            return None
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
                if tx.user_id == uid
                and (acc_id is None or tx.account_id == acc_id)
                and (aid is None or tx.asset_id == aid)
            ]
            matched.sort(key=lambda t: (t.occurred_at, t.created_at, t.id))
            return _FakeResult(matched)
        if "FROM positions" in compiled:
            return _FakeResult(
                [
                    (pos, self.assets[pos.asset_id], self.accounts[pos.account_id])
                    for pos in self.positions.values()
                ]
            )
        return _FakeResult([])


@pytest.mark.asyncio
async def test_list_positions_preserves_closed_realized_pnl() -> None:
    uid = uuid.uuid4()
    acc = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="券商人民币",
        account_type="brokerage_cash",
        currency="CNY",
        current_balance=Decimal("10000.00"),
    )
    user = User(
        id=uid,
        email="closed@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    db = _ClosedPosMemoryDB(acc)

    await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=uid,
        payload=InvestmentTxCreate(
            account_id=acc.id,
            asset_class="CN_STOCK",
            symbol="600519",
            asset_name="贵州茅台",
            event_type="BUY",
            quantity_delta=Decimal("10"),
            unit_price=Decimal("100.00"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=datetime(2026, 1, 2, 10, 0, tzinfo=UTC),
            link_cash_account=False,
        ),
        fx_rate_resolved=Decimal("1"),
    )
    await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=uid,
        payload=InvestmentTxCreate(
            account_id=acc.id,
            asset_class="CN_STOCK",
            symbol="600519",
            asset_name="贵州茅台",
            event_type="SELL",
            quantity_delta=Decimal("-10"),
            unit_price=Decimal("125.00"),
            fee=Decimal("5.00"),
            currency="CNY",
            occurred_at=datetime(2026, 1, 15, 10, 0, tzinfo=UTC),
            link_cash_account=False,
        ),
        fx_rate_resolved=Decimal("1"),
    )

    async def _override_db():
        yield db

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_current_user] = lambda: user
    try:
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://test"
        ) as client:
            # 默认 include_closed=false：items 不含清仓标的，但 summary 必须保留已实现盈亏。
            r_active = await client.get("/api/v1/positions")
            assert r_active.status_code == 200
            body_active = r_active.json()
            assert body_active["items"] == []
            assert Decimal(body_active["summary"]["total_realized_pnl"]) == Decimal("245.00")

            # include_closed=true：返回已清仓标的行与轮次元数据，但不计入市值。
            r_all = await client.get("/api/v1/positions?include_closed=true")
            assert r_all.status_code == 200
            body_all = r_all.json()
            assert len(body_all["items"]) == 1
            item = body_all["items"][0]
            assert item["is_closed"] is True
            assert item["round_count"] == 1
            assert item["closed_at"] == "2026-01-15"
            assert Decimal(item["realized_pnl_base"]) == Decimal("245.00")
            assert Decimal(body_all["summary"]["total_market_value"]) == Decimal("0.00")
    finally:
        app.dependency_overrides.clear()
