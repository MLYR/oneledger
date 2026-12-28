"""账户余额校准留痕、归档账户永久删除、收支 range=all 与持仓盈亏排行过滤测试。"""

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Any
from unittest.mock import AsyncMock, patch

import pytest
from fastapi import HTTPException

from app.db.models.ledger import Account, AccountCalibration, Transaction
from app.db.models.user import User
from app.services.account_maintenance import (
    apply_account_calibration,
    permanently_delete_archived_account,
    record_reconcile_calibration,
)
from app.services.analytics import compute_period_analytics
from app.services.expense_analytics import build_dashboard_expenses_report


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


class _FakeCalDb:
    def __init__(self) -> None:
        self.added: list[Any] = []
        self.flushed = False

    def add(self, obj: Any) -> None:
        self.added.append(obj)

    async def flush(self) -> None:
        self.flushed = True

    async def scalar(self, stmt: Any) -> Any:
        return Account(
            id=uuid.uuid4(),
            user_id=uuid.uuid4(),
            name="招行",
            account_type="bank",
            currency="CNY",
            initial_balance=Decimal("0.00"),
            current_balance=Decimal("0.00"),
        )


@pytest.mark.asyncio
async def test_apply_account_calibration_shifts_initial_and_logs_record() -> None:
    db = _FakeCalDb()
    acc = Account(
        id=uuid.uuid4(),
        user_id=uuid.uuid4(),
        name="招商银行",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("1000.00"),
        current_balance=Decimal("800.00"),
    )
    with patch(
        "app.services.account_maintenance.sync_daily_snapshots_cash_from_date",
        new=AsyncMock(),
    ) as mock_sync:
        record = await apply_account_calibration(
            db,  # type: ignore[arg-type]
            acc=acc,
            target_balance=Decimal("950.25"),
            source="manual",
            note="  补录手续费差额  ",
        )
    assert record is not None
    assert acc.current_balance == Decimal("950.25")
    assert acc.initial_balance == Decimal("1150.25")
    assert record.previous_balance == Decimal("800.00")
    assert record.new_balance == Decimal("950.25")
    assert record.delta == Decimal("150.25")
    assert record.source == "manual"
    assert record.note == "补录手续费差额"
    assert db.flushed is True
    mock_sync.assert_awaited_once()

    # 目标余额无变化时必须抛出 400 CALIBRATION_NO_CHANGE。
    with pytest.raises(HTTPException) as exc_info:
        await apply_account_calibration(
            db,  # type: ignore[arg-type]
            acc=acc,
            target_balance=Decimal("950.25"),
            require_change=True,
        )
    assert exc_info.value.status_code == 400
    assert exc_info.value.detail["code"] == "CALIBRATION_NO_CHANGE"


@pytest.mark.asyncio
async def test_record_reconcile_calibration_marks_source() -> None:
    db = _FakeCalDb()
    rec = await record_reconcile_calibration(
        db,  # type: ignore[arg-type]
        user_id=uuid.uuid4(),
        account_id=uuid.uuid4(),
        recorded_balance=Decimal("500.00"),
        computed_balance=Decimal("512.30"),
        diff=Decimal("12.30"),
    )
    assert isinstance(rec, AccountCalibration)
    assert rec.source == "reconcile_fix"
    assert rec.delta == Decimal("12.30")


class _FakeDeleteDb:
    def __init__(
        self,
        *,
        target: Account | None,
        has_exchange: bool = False,
        has_active_pos: bool = False,
        related_txs: list[Transaction] | None = None,
        peers: list[Account] | None = None,
    ) -> None:
        self.target = target
        self.has_exchange = has_exchange
        self.has_active_pos = has_active_pos
        self.related_txs = related_txs or []
        self.peers = peers or []
        self.scalar_calls = 0
        self.deleted_objs: list[Any] = []
        self.executed_stmts: list[str] = []
        self.committed = False

    async def scalar(self, stmt: Any) -> Any:
        self.scalar_calls += 1
        sql = str(stmt)
        if "FROM accounts" in sql:
            return self.target
        if "FROM exchange_connections" in sql:
            return uuid.uuid4() if self.has_exchange else None
        if "FROM positions" in sql:
            return uuid.uuid4() if self.has_active_pos else None
        return None

    async def execute(self, stmt: Any) -> _FakeResult:
        sql = str(stmt)
        self.executed_stmts.append(sql)
        if sql.startswith("SELECT transactions"):
            return _FakeResult(self.related_txs)
        if sql.startswith("SELECT accounts"):
            return _FakeResult(self.peers)
        return _FakeResult([])

    async def delete(self, obj: Any) -> None:
        self.deleted_objs.append(obj)

    async def commit(self) -> None:
        self.committed = True


@pytest.mark.asyncio
async def test_permanent_delete_guards_unarchived_exchange_and_positions() -> None:
    uid = uuid.uuid4()
    active_acc = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="活跃账户",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("0.00"),
        current_balance=Decimal("0.00"),
        is_archived=False,
    )
    with pytest.raises(HTTPException) as e1:
        await permanently_delete_archived_account(
            _FakeDeleteDb(target=active_acc),  # type: ignore[arg-type]
            user_id=uid,
            account_id=active_acc.id,
        )
    assert e1.value.status_code == 400
    assert e1.value.detail["code"] == "ACCOUNT_NOT_ARCHIVED"

    archived = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="归档账户",
        account_type="exchange_cash",
        currency="USD",
        initial_balance=Decimal("0.00"),
        current_balance=Decimal("0.00"),
        is_archived=True,
    )
    with pytest.raises(HTTPException) as e2:
        await permanently_delete_archived_account(
            _FakeDeleteDb(target=archived, has_exchange=True),  # type: ignore[arg-type]
            user_id=uid,
            account_id=archived.id,
        )
    assert e2.value.status_code == 409
    assert e2.value.detail["code"] == "ACCOUNT_HAS_EXCHANGE_CONNECTION"

    with pytest.raises(HTTPException) as e3:
        await permanently_delete_archived_account(
            _FakeDeleteDb(target=archived, has_active_pos=True),  # type: ignore[arg-type]
            user_id=uid,
            account_id=archived.id,
        )
    assert e3.value.status_code == 409
    assert e3.value.detail["code"] == "ACCOUNT_HAS_ACTIVE_POSITIONS"


@pytest.mark.asyncio
async def test_permanent_delete_archived_account_preserves_peer_balance() -> None:
    uid = uuid.uuid4()
    archived = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="旧卡",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("100.00"),
        current_balance=Decimal("0.00"),
        is_archived=True,
    )
    peer = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="主力卡",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("500.00"),
        current_balance=Decimal("620.00"),
        is_archived=False,
    )
    # 1) 旧卡 -> 主力卡转出 200（删后主力卡期初应 +200）
    tx_out = Transaction(
        id=uuid.uuid4(),
        user_id=uid,
        tx_type="transfer",
        account_id=archived.id,
        to_account_id=peer.id,
        amount=Decimal("200.00"),
        currency="CNY",
        occurred_at=datetime.now(UTC),
    )
    # 2) 主力卡 -> 旧卡转出 80（删后主力卡期初应 -80）
    tx_in = Transaction(
        id=uuid.uuid4(),
        user_id=uid,
        tx_type="transfer",
        account_id=peer.id,
        to_account_id=archived.id,
        amount=Decimal("80.00"),
        currency="CNY",
        occurred_at=datetime.now(UTC),
    )
    db = _FakeDeleteDb(target=archived, related_txs=[tx_out, tx_in], peers=[peer])
    await permanently_delete_archived_account(
        db,  # type: ignore[arg-type]
        user_id=uid,
        account_id=archived.id,
    )
    # 500 + 200 - 80 = 620，与主力卡 current_balance 恒等！
    assert peer.initial_balance == Decimal("620.00")
    assert db.deleted_objs == [archived]
    assert db.committed is True


class _FakeExpenseAllDb:
    def __init__(self, txs: list[Transaction], acc: Account) -> None:
        self.txs = txs
        self.acc = acc

    async def execute(self, stmt: Any) -> _FakeResult:
        sql = str(stmt)
        if "FROM transactions" in sql:
            return _FakeResult(self.txs)
        if "FROM accounts" in sql:
            return _FakeResult([self.acc])
        return _FakeResult([])


@pytest.mark.asyncio
async def test_expenses_range_all_spans_over_366_days_without_error() -> None:
    user = User(
        id=uuid.uuid4(),
        email="all@oneledger.local",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    acc = Account(
        id=uuid.uuid4(),
        user_id=user.id,
        name="微信",
        account_type="wechat",
        currency="CNY",
        initial_balance=Decimal("0.00"),
        current_balance=Decimal("0.00"),
    )
    tx_old = Transaction(
        id=uuid.uuid4(),
        user_id=user.id,
        tx_type="expense",
        account_id=acc.id,
        amount=Decimal("120.00"),
        currency="CNY",
        occurred_at=datetime(2024, 1, 10, 12, 0, tzinfo=UTC),
        source="manual",
    )
    tx_recent = Transaction(
        id=uuid.uuid4(),
        user_id=user.id,
        tx_type="income",
        account_id=acc.id,
        amount=Decimal("500.00"),
        currency="CNY",
        occurred_at=datetime.now(UTC),
        source="manual",
    )
    report = await build_dashboard_expenses_report(
        _FakeExpenseAllDb([tx_old, tx_recent], acc),  # type: ignore[arg-type]
        current_user=user,
        range_key="all",
    )
    assert report.span_days > 366
    assert report.total_expense == Decimal("120.00")
    assert report.total_income == Decimal("500.00")
    assert report.expense_change_pct is None
    assert report.income_change_pct is None


def test_holding_attribution_excludes_zero_pnl_idle_holdings() -> None:
    raw_points = [
        {
            "date": date(2026, 12, 27),
            "daily_pnl": Decimal("188.50"),
            "stock_pnl": Decimal("0.00"),
            "fund_pnl": Decimal("0.00"),
            "crypto_pnl": Decimal("188.50"),
            "settlement_status": "settled",
            "items": [
                {
                    "symbol": "BTCUSDT",
                    "name": "BTC",
                    "asset_class": "CRYPTO",
                    "pnl_base": "188.50",
                },
                {
                    "symbol": "600519.SH",
                    "name": "贵州茅台",
                    "asset_class": "CN_STOCK",
                    "pnl_base": "0.00",
                },
            ],
        }
    ]
    bundle = compute_period_analytics(raw_points)
    symbols = [h["symbol"] for h in bundle["holding_attribution"]]
    assert symbols == ["BTCUSDT"]
