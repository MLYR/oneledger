import uuid
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from typing import Any

import pytest
from fastapi import HTTPException

from app.db.models.investment import Asset, InvestmentTransaction, Position
from app.db.models.ledger import Account, Transaction
from app.main import app
from app.schemas.investments import InvestmentTxCreate, InvestmentTxUpdate
from app.services.portfolio import (
    create_investment_tx_atomic,
    delete_position_atomic,
    move_position_account_atomic,
    update_investment_tx_atomic,
)


class _ScalarsStub:
    def __init__(self, rows: list[Any]) -> None:
        self._rows = rows

    def all(self) -> list[Any]:
        return list(self._rows)


class _ResultStub:
    def __init__(self, rows: list[Any]) -> None:
        self._rows = rows

    def scalars(self) -> _ScalarsStub:
        return _ScalarsStub(self._rows)

    def all(self) -> list[Any]:
        return list(self._rows)


class _MultiAccountPortfolioDB:
    """In-memory async session stub supporting multi-account move/delete/edit replay tests."""

    def __init__(self, accounts: list[Account]) -> None:
        self.accounts: dict[uuid.UUID, Account] = {a.id: a for a in accounts}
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
        elif isinstance(obj, Position):
            self.positions.pop((obj.user_id, obj.account_id, obj.asset_id), None)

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
            if "account_id" in where_clause and "asset_id" in where_clause:
                uid = next((v for k, v in params.items() if "user_id" in k), None)
                acc_id = next((v for k, v in params.items() if "account_id" in k), None)
                aid = next((v for k, v in params.items() if "asset_id" in k), None)
                for tx in self.inv_txs.values():
                    if tx.user_id == uid and tx.account_id == acc_id and tx.asset_id == aid:
                        return tx.id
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
            if "account_id" in where_clause and "asset_id" in where_clause:
                uid = next((v for k, v in params.items() if "user_id" in k), None)
                acc_id = next((v for k, v in params.items() if "account_id" in k), None)
                aid = next((v for k, v in params.items() if "asset_id" in k), None)
                return self.positions.get((uid, acc_id, aid))
            pos_id = next((v for k, v in params.items() if k.startswith("id")), None)
            for pos in self.positions.values():
                if pos.id == pos_id:
                    return pos
            return None

        if "FROM transactions" in compiled:
            tid = next((v for k, v in params.items() if k.startswith("id")), None)
            return self.ledger_txs.get(tid)

        return None

    async def execute(self, stmt: Any) -> _ResultStub:
        compiled = str(stmt)
        params = stmt.compile().params
        if "FROM accounts" in compiled:
            id_list = next((v for v in params.values() if isinstance(v, list)), [])
            matched_accs = [self.accounts[i] for i in id_list if i in self.accounts]
            return _ResultStub(matched_accs)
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
            return _ResultStub(matched)
        return _ResultStub([])


@pytest.mark.asyncio
async def test_move_position_account_migrates_cash_and_merges_existing_holding() -> None:
    user_id = uuid.uuid4()
    alipay = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="支付宝",
        account_type="alipay",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("10000.00"),
        is_archived=False,
        sort_order=0,
    )
    ths = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="同花顺",
        account_type="brokerage_cash",
        currency="CNY",
        initial_balance=Decimal("20000.00"),
        current_balance=Decimal("20000.00"),
        is_archived=False,
        sort_order=1,
    )
    db = _MultiAccountPortfolioDB([alipay, ths])
    t0 = datetime(2026, 12, 10, 10, 0, tzinfo=UTC)

    # 1. Existing holding in 同花顺: BUY 1000 @ 5.00 -> cost 5000, ths balance = 15000
    _, asset, _ = await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=ths.id,
            asset_class="CN_STOCK",
            symbol="600666",
            asset_name="奥瑞德",
            event_type="BUY",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("5.00"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=t0,
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("1"),
    )
    assert ths.current_balance == Decimal("15000.00")

    # 2. Mistakenly entered holding in 支付宝: BUY 1000 @ 4.00 -> cost 4000, alipay balance = 6000
    await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=alipay.id,
            asset_id=asset.id,
            event_type="BUY",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("4.00"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=t0 + timedelta(days=1),
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("1"),
    )
    assert alipay.current_balance == Decimal("6000.00")
    wrong_pos = db.positions[(user_id, alipay.id, asset.id)]

    # 3. Move position from 支付宝 -> 同花顺 with linked cash migration
    old_id, new_id, moved_txs, moved_cash = await move_position_account_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        position_id=wrong_pos.id,
        target_account_id=ths.id,
        move_linked_cash_txs=True,
    )
    assert old_id == wrong_pos.id
    assert moved_txs == 1
    assert moved_cash == 1
    assert (user_id, alipay.id, asset.id) not in db.positions
    assert alipay.current_balance == Decimal("10000.00")
    assert ths.current_balance == Decimal("11000.00")

    merged_pos = db.positions[(user_id, ths.id, asset.id)]
    assert merged_pos.id == new_id
    assert merged_pos.quantity == Decimal("2000.0000000000")
    assert merged_pos.avg_cost == Decimal("4.5000000000")


@pytest.mark.asyncio
async def test_delete_position_reverts_cash_and_removes_position() -> None:
    user_id = uuid.uuid4()
    alipay = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="支付宝",
        account_type="alipay",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("10000.00"),
        is_archived=False,
        sort_order=0,
    )
    db = _MultiAccountPortfolioDB([alipay])

    _, asset, _ = await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=alipay.id,
            asset_class="CN_STOCK",
            symbol="600666",
            asset_name="奥瑞德",
            event_type="BUY",
            quantity_delta=Decimal("2000"),
            unit_price=Decimal("4.85"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=datetime(2026, 12, 12, 10, 0, tzinfo=UTC),
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("1"),
    )
    assert alipay.current_balance == Decimal("300.00")
    pos = db.positions[(user_id, alipay.id, asset.id)]

    deleted_id, del_txs, rev_cash = await delete_position_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        position_id=pos.id,
    )
    assert deleted_id == pos.id
    assert del_txs == 1
    assert rev_cash == 1
    assert alipay.current_balance == Decimal("10000.00")
    assert db.positions == {}
    assert db.inv_txs == {}
    assert db.ledger_txs == {}


@pytest.mark.asyncio
async def test_update_tx_account_id_replays_both_accounts_and_blocks_oversell() -> None:
    user_id = uuid.uuid4()
    acc_a = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="账户A",
        account_type="brokerage_cash",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("10000.00"),
        is_archived=False,
        sort_order=0,
    )
    acc_b = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="账户B",
        account_type="brokerage_cash",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("10000.00"),
        is_archived=False,
        sort_order=1,
    )
    db = _MultiAccountPortfolioDB([acc_a, acc_b])
    t0 = datetime(2026, 12, 10, 10, 0, tzinfo=UTC)

    buy_tx, asset, _ = await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=acc_a.id,
            asset_class="CN_STOCK",
            symbol="600777",
            asset_name="新潮能源",
            event_type="BUY",
            quantity_delta=Decimal("1000"),
            unit_price=Decimal("4.00"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=t0,
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("1"),
    )
    await create_investment_tx_atomic(
        db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=acc_a.id,
            asset_id=asset.id,
            event_type="SELL",
            quantity_delta=Decimal("600"),
            unit_price=Decimal("4.20"),
            fee=Decimal("0"),
            currency="CNY",
            occurred_at=t0 + timedelta(days=1),
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("1"),
    )

    # Moving the initial BUY away from acc_a while SELL 600 remains must fail with 400
    with pytest.raises(HTTPException) as exc_info:
        await update_investment_tx_atomic(
            db,  # type: ignore[arg-type]
            user_id=user_id,
            tx_id=buy_tx.id,
            payload=InvestmentTxUpdate(account_id=acc_b.id),
        )
    assert exc_info.value.status_code == 400


def test_position_move_and_delete_routes_registered() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/positions/{position_id}/move-account" in paths
    assert "/api/v1/positions/{position_id}" in paths
