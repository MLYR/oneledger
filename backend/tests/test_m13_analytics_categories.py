import uuid
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

import pytest

from app.api.v1 import categories as categories_api
from app.db.models.ledger import Account, Budget, Category, Transaction
from app.db.models.user import User
from app.main import app
from app.schemas.dashboard import (
    AccountSnapshotItem,
    DashboardTodayResponse,
    MonthPulseSummary,
    RecentTxItem,
)
from app.services import snapshot as snapshot_service
from app.services.expense_analytics import build_dashboard_expenses_report
from app.services.ledger import DEFAULT_CATEGORIES, seed_missing_default_categories
from app.services.market.history_backfill import trigger_snapshot_recalc_for_bars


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


class _FakeCategoryDb:
    def __init__(self, user_id: uuid.UUID) -> None:
        self.user_id = user_id
        self.categories: dict[uuid.UUID, Category] = {}
        self.tx_counts: dict[uuid.UUID, int] = {}
        self.nullified_ids: list[uuid.UUID] = []
        self.deleted_ids: list[uuid.UUID] = []

    def add(self, obj: Category) -> None:
        if obj.id is None:
            obj.id = uuid.uuid4()
        self.categories[obj.id] = obj

    async def flush(self) -> None:
        return None

    async def commit(self) -> None:
        return None

    async def scalar(self, stmt: Any) -> Any:
        compiled = str(stmt)
        if "FROM categories" in compiled:
            if "WHERE categories.id =" in compiled:
                params = stmt.compile().params
                cid = next((v for k, v in params.items() if k.startswith("id")), None)
                return self.categories.get(cid)
            return next(iter(self.categories.keys()), None)
        return None

    async def execute(self, stmt: Any) -> _FakeResult:
        compiled = str(stmt)
        if compiled.startswith("UPDATE"):
            params = stmt.compile().params
            ids = next(
                (v for v in params.values() if isinstance(v, (list, tuple, set))),
                [],
            )
            self.nullified_ids.extend(ids)
            return _FakeResult([])
        if compiled.startswith("DELETE"):
            params = stmt.compile().params
            ids = next(
                (v for v in params.values() if isinstance(v, (list, tuple, set))),
                [],
            )
            for cid in ids:
                self.deleted_ids.append(cid)
                self.categories.pop(cid, None)
            return _FakeResult([])
        if "GROUP BY transactions.category_id" in compiled:
            return _FakeResult(list(self.tx_counts.items()))
        if "FROM categories" in compiled:
            if "parent_id =" in compiled:
                params = stmt.compile().params
                pid = next((v for k, v in params.items() if "parent_id" in k), None)
                return _FakeResult([c.id for c in self.categories.values() if c.parent_id == pid])
            rows = sorted(
                self.categories.values(), key=lambda c: (c.sort_order, str(c.id))
            )
            return _FakeResult(rows)
        return _FakeResult([])


class _FakeExpenseDb:
    def __init__(
        self,
        *,
        txs: list[Transaction],
        cats: list[Category],
        accs: list[Account],
        budgets: list[Budget],
    ) -> None:
        self._txs = txs
        self._cats = cats
        self._accs = accs
        self._budgets = budgets

    async def execute(self, stmt: Any) -> _FakeResult:
        compiled = str(stmt)
        if "FROM transactions" in compiled:
            return _FakeResult(self._txs)
        if "FROM categories" in compiled:
            return _FakeResult(self._cats)
        if "FROM accounts" in compiled:
            return _FakeResult(self._accs)
        if "FROM budgets" in compiled:
            return _FakeResult(self._budgets)
        return _FakeResult([])


@pytest.mark.asyncio
async def test_categories_autoseed_missing_backfill_and_safe_delete() -> None:
    uid = uuid.uuid4()
    user = User(id=uid, email="cat@example.com", password_hash="x", base_currency="CNY")
    db = _FakeCategoryDb(uid)

    # Empty user auto-seeds all 12 root + 34 child = 46 categories
    tree = await categories_api.list_categories(flow_type=None, current_user=user, db=db)  # type: ignore[arg-type]
    expected_roots = len(DEFAULT_CATEGORIES)
    expected_children = sum(len(ch) for _, _, _, ch in DEFAULT_CATEGORIES)
    assert len(tree) == expected_roots
    assert len(db.categories) == expected_roots + expected_children

    # 校验全部默认二级分类均获分配独立于父级的方向 C 专属图标键
    icon_by_name = {c.name: c.icon for c in db.categories.values()}
    assert icon_by_name["早餐"] == "breakfast"
    assert icon_by_name["咖啡饮品"] == "coffee"
    assert icon_by_name["打车"] == "car"
    assert icon_by_name["股票分红"] == "dividend"
    for root in tree:
        for child in root.children:
            assert child.icon and child.icon != root.icon

    # Idempotent backfill adds 0 when complete, and adds back only removed defaults
    assert await seed_missing_default_categories(db, uid) == 0  # type: ignore[arg-type]
    target_root = tree[0]
    db.tx_counts[target_root.children[0].id] = 3
    tree2 = await categories_api.list_categories(flow_type=None, current_user=user, db=db)  # type: ignore[arg-type]
    assert tree2[0].tx_count == 3

    # Safe delete nullifies transactions/recurring and deletes parent + children
    await categories_api.delete_category(target_root.id, current_user=user, db=db)  # type: ignore[arg-type]
    assert target_root.id in db.deleted_ids
    assert target_root.children[0].id in db.deleted_ids
    assert target_root.children[0].id in db.nullified_ids

    added = await seed_missing_default_categories(db, uid)  # type: ignore[arg-type]
    assert added == 1 + len(DEFAULT_CATEGORIES[0][3])


@pytest.mark.asyncio
async def test_expense_report_range_comparison_habits_and_serialization() -> None:
    uid = uuid.uuid4()
    user = User(
        id=uid,
        email="exp@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    acc_ali = Account(
        id=uuid.uuid4(),
        user_id=uid,
        name="支付宝",
        account_type="alipay",
        currency="CNY",
        initial_balance=Decimal("0"),
        current_balance=Decimal("1000"),
    )
    cat_food = Category(
        id=uuid.uuid4(),
        user_id=uid,
        name="餐饮美食",
        flow_type="expense",
        icon="fork-spoon",
    )
    cat_coffee = Category(
        id=uuid.uuid4(),
        user_id=uid,
        parent_id=cat_food.id,
        name="咖啡饮品",
        flow_type="expense",
        icon="fork-spoon",
    )
    txs = [
        # Previous period (2026-12-08): 100.00
        Transaction(
            id=uuid.uuid4(),
            user_id=uid,
            tx_type="expense",
            account_id=acc_ali.id,
            category_id=cat_coffee.id,
            amount=Decimal("100.00"),
            currency="CNY",
            occurred_at=datetime(2026, 12, 8, 4, 0, tzinfo=UTC),
            note="旧期咖啡",
            source="manual",
        ),
        # Current 3-day range (2026-12-10 ~ 2026-12-12): 150.00 expense + 300.00 income
        Transaction(
            id=uuid.uuid4(),
            user_id=uid,
            tx_type="expense",
            account_id=acc_ali.id,
            category_id=cat_coffee.id,
            amount=Decimal("50.00"),
            currency="CNY",
            occurred_at=datetime(2026, 12, 10, 4, 0, tzinfo=UTC),
            note="拿铁",
            source="manual",
        ),
        Transaction(
            id=uuid.uuid4(),
            user_id=uid,
            tx_type="expense",
            account_id=acc_ali.id,
            category_id=cat_food.id,
            amount=Decimal("100.00"),
            currency="CNY",
            occurred_at=datetime(2026, 12, 12, 4, 0, tzinfo=UTC),
            note="周末聚餐",
            source="manual",
        ),
        Transaction(
            id=uuid.uuid4(),
            user_id=uid,
            tx_type="income",
            account_id=acc_ali.id,
            amount=Decimal("300.00"),
            currency="CNY",
            occurred_at=datetime(2026, 12, 11, 4, 0, tzinfo=UTC),
            note="副业",
            source="manual",
        ),
    ]
    fake_db = _FakeExpenseDb(txs=txs, cats=[cat_food, cat_coffee], accs=[acc_ali], budgets=[])
    report = await build_dashboard_expenses_report(
        fake_db,  # type: ignore[arg-type]
        current_user=user,
        start_date=date(2026, 12, 10),
        end_date=date(2026, 12, 12),
    )
    dumped = report.model_dump(mode="json")
    assert dumped["span_days"] == 3
    assert dumped["total_expense"] == "150.00"
    assert dumped["total_income"] == "300.00"
    assert dumped["prev_period_expense"] == "100.00"
    assert dumped["expense_change_pct"] == "50.00"
    assert dumped["by_account"][0]["account_name"] == "支付宝"
    assert dumped["by_category"][0]["category_name"] == "餐饮美食"
    assert len(dumped["by_category"][0]["children"]) == 2
    assert dumped["habits"]["active_expense_days"] == 2
    assert dumped["habits"]["zero_expense_days"] == 1
    assert dumped["top_expenses"][0]["note"] == "周末聚餐"


def test_today_new_fields_and_category_seed_route() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/categories/seed-defaults" in paths

    today = DashboardTodayResponse(
        base_currency="CNY",
        as_of=datetime.now(UTC),
        net_worth=Decimal("10000.00"),
        total_assets=Decimal("10000.00"),
        cash_total=Decimal("5000.00"),
        invest_total=Decimal("5000.00"),
        liability_total=Decimal("0.00"),
        today_pnl=Decimal("0.00"),
        today_expense=Decimal("0.00"),
        today_income=Decimal("0.00"),
        month_pulse=MonthPulseSummary(month="2026-12", month_invest_pnl=Decimal("120.50")),
        account_snapshots=[
            AccountSnapshotItem(
                id=uuid.uuid4(),
                name="支付宝",
                account_type="alipay",
                currency="CNY",
                cash_balance_base=Decimal("5000.00"),
                invest_value_base=Decimal("5000.00"),
                total_value_base=Decimal("10000.00"),
            )
        ],
        recent_transactions=[
            RecentTxItem(
                id=uuid.uuid4(),
                tx_type="expense",
                account_name="支付宝",
                amount=Decimal("25.00"),
                currency="CNY",
                amount_base=Decimal("25.00"),
                occurred_at=datetime.now(UTC),
            )
        ],
    )
    out = today.model_dump(mode="json")
    assert out["month_pulse"]["month_invest_pnl"] == "120.50"
    assert out["account_snapshots"][0]["total_value_base"] == "10000.00"
    assert out["recent_transactions"][0]["amount_base"] == "25.00"


@pytest.mark.asyncio
async def test_future_dates_blocked_in_snapshots_backfill_and_expense_series(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    uid = uuid.uuid4()
    user = User(
        id=uid,
        email="tz@example.com",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    today_cn = datetime.now(UTC).astimezone(ZoneInfo("Asia/Shanghai")).date()
    tomorrow_cn = today_cn + timedelta(days=1)

    class _UserDb:
        async def scalar(self, _stmt: Any) -> User:
            return user

        async def execute(self, _stmt: Any) -> _FakeResult:
            return _FakeResult([(uid, "Asia/Shanghai")])

    # 1. Direct recalculate_daily_snapshot refuses future dates
    assert (
        await snapshot_service.recalculate_daily_snapshot(
            _UserDb(),  # type: ignore[arg-type]
            uid,
            tomorrow_cn,
        )
        is False
    )

    # 2. trigger_snapshot_recalc_for_bars never calls recalculate for next_cn_weekday(>today)
    called_dates: list[date] = []

    async def _fake_recalc(
        _db: Any, _uid: uuid.UUID, s_date: date, *, cascade_next_day: bool = False
    ) -> bool:
        called_dates.append(s_date)
        return True

    monkeypatch.setattr(snapshot_service, "recalculate_daily_snapshot", _fake_recalc)
    await trigger_snapshot_recalc_for_bars(
        _UserDb(),  # type: ignore[arg-type]
        affected_dates={today_cn},
    )
    assert called_dates == [today_cn]
    assert all(d <= today_cn for d in called_dates)

    # 3. Current-month expense report caps daily_series at today_local
    exp_db = _FakeExpenseDb(txs=[], cats=[], accs=[], budgets=[])
    cur_month = today_cn.strftime("%Y-%m")
    report = await build_dashboard_expenses_report(
        exp_db,  # type: ignore[arg-type]
        current_user=user,
        month=cur_month,
    )
    assert report.daily_series[-1].date == today_cn
    assert all(pt.date <= today_cn for pt in report.daily_series)
