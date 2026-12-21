import uuid
from datetime import UTC, datetime
from decimal import Decimal
from typing import Any

import pytest
from fastapi import HTTPException

from app.api.v1 import budgets as budgets_api
from app.api.v1 import transactions as tx_api
from app.db.models.ledger import Budget, Category, Transaction
from app.db.models.user import User
from app.schemas.ledger import AccountSummaryItem, TransactionPageOut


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


def _make_user() -> User:
    return User(
        id=uuid.uuid4(),
        email="tester@oneledger.local",
        password_hash="hashed",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )


def test_new_ledger_schema_fields_serialize_as_decimal_strings() -> None:
    now = datetime.now(UTC)
    acc = AccountSummaryItem(
        id=uuid.uuid4(),
        name="招商银行",
        account_type="bank",
        group="cash",
        currency="CNY",
        initial_balance=Decimal("1000.00"),
        current_balance=Decimal("900.00"),
        credit_limit=None,
        is_archived=False,
        sort_order=0,
        created_at=now,
        fx_rate_to_base=Decimal("1"),
        cash_balance_base=Decimal("900.00"),
        invest_market_value_base=Decimal("0.00"),
        total_asset_base=Decimal("900.00"),
        today_pnl_base=Decimal("0.00"),
        unrealized_pnl_base=Decimal("0.00"),
        position_count=0,
        month_expense_base=Decimal("320.50"),
        month_income_base=Decimal("1200.00"),
        month_tx_count=4,
    )
    dump_acc = acc.model_dump(mode="json")
    assert dump_acc["month_expense_base"] == "320.50"
    assert dump_acc["month_income_base"] == "1200.00"
    assert dump_acc["month_tx_count"] == 4

    page = TransactionPageOut(
        items=[],
        total=2,
        page=1,
        page_size=30,
        base_currency="CNY",
        filtered_expense_base=Decimal("180.25"),
        filtered_income_base=Decimal("500.00"),
        filtered_net_base=Decimal("319.75"),
        available_tags=["报销", "旅行"],
    )
    dump_page = page.model_dump(mode="json")
    assert dump_page["filtered_expense_base"] == "180.25"
    assert dump_page["filtered_income_base"] == "500.00"
    assert dump_page["filtered_net_base"] == "319.75"
    assert dump_page["available_tags"] == ["报销", "旅行"]


class _FakeTxListDb:
    def __init__(self, user_id: uuid.UUID, parent_id: uuid.UUID, child_id: uuid.UUID) -> None:
        self.user_id = user_id
        self.parent_id = parent_id
        self.child_id = child_id
        self.seen_in_params: list[uuid.UUID] = []
        self.saw_exclude_investment_link = False

    async def scalar(self, stmt: Any) -> Any:
        return 2

    async def execute(self, stmt: Any) -> _FakeResult:
        sql = str(stmt)
        if "SELECT categories.id" in sql:
            return _FakeResult([self.child_id])
        if "GROUP BY transactions.tx_type, transactions.currency" in sql:
            if "investment_link" in str(stmt.compile().params.values()):
                self.saw_exclude_investment_link = True
            return _FakeResult(
                [
                    ("expense", "CNY", Decimal("88.50")),
                    ("expense", "USD", Decimal("10.00")),
                    ("income", "CNY", Decimal("500.00")),
                ]
            )
        if "unnest(transactions.tags)" in sql:
            return _FakeResult([" 旅行 ", "报销", "", "报销", "出差"])
        if "FROM transactions" in sql:
            params = stmt.compile().params
            for v in params.values():
                if isinstance(v, (list, tuple)) and self.parent_id in v:
                    self.seen_in_params = list(v)
            now = datetime.now(UTC)
            tx = Transaction(
                id=uuid.uuid4(),
                user_id=self.user_id,
                tx_type="expense",
                account_id=uuid.uuid4(),
                to_account_id=None,
                category_id=self.child_id,
                amount=Decimal("88.50"),
                currency="CNY",
                to_amount=None,
                fx_rate_used=None,
                occurred_at=now,
                note="午饭",
                tags=["报销"],
                source="manual",
                created_at=now,
            )
            return _FakeResult([tx])
        return _FakeResult([])


@pytest.mark.asyncio
async def test_list_transactions_recursive_category_totals_and_tags(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    user = _make_user()
    parent_id = uuid.uuid4()
    child_id = uuid.uuid4()
    db = _FakeTxListDb(user.id, parent_id, child_id)

    async def _fake_fx(_db: Any, src: str, dst: str, _as_of: Any) -> Decimal:
        if src == "USD" and dst == "CNY":
            return Decimal("7.20")
        return Decimal("1")

    monkeypatch.setattr(tx_api, "get_fx_rate_as_of", _fake_fx)

    res = await tx_api.list_transactions(
        start=None,
        end=None,
        account_id=None,
        category_id=parent_id,
        tx_type=None,
        tag=None,
        q=None,
        page=1,
        page_size=30,
        current_user=user,
        db=db,  # type: ignore[arg-type]
    )
    assert parent_id in db.seen_in_params
    assert child_id in db.seen_in_params
    assert db.saw_exclude_investment_link is True
    assert res.base_currency == "CNY"
    # 88.50 + 10.00 * 7.20 = 160.50; income = 500.00; net = 339.50
    assert format(res.filtered_expense_base, "f") == "160.50"
    assert format(res.filtered_income_base, "f") == "500.00"
    assert format(res.filtered_net_base, "f") == "339.50"
    assert res.available_tags == ["出差", "报销", "旅行"]


class _FakeBudgetDb:
    def __init__(self, budgets: list[Budget], cats: list[Category]) -> None:
        self.budgets = {b.id: b for b in budgets}
        self.cats = cats
        self.deleted: list[uuid.UUID] = []
        self.committed = False
        self.saw_exclude_investment_link = False

    async def scalar(self, stmt: Any) -> Any:
        params = stmt.compile().params
        bid = next((v for k, v in params.items() if k.startswith("id")), None)
        return self.budgets.get(bid)

    async def delete(self, obj: Budget) -> None:
        self.deleted.append(obj.id)
        self.budgets.pop(obj.id, None)

    async def commit(self) -> None:
        self.committed = True

    async def execute(self, stmt: Any) -> _FakeResult:
        sql = str(stmt)
        if "FROM budgets" in sql:
            return _FakeResult(list(self.budgets.values()))
        if "FROM categories" in sql:
            return _FakeResult(self.cats)
        if "FROM transactions" in sql:
            if "investment_link" in str(stmt.compile().params.values()):
                self.saw_exclude_investment_link = True
            parent_id = self.cats[0].id
            child_id = self.cats[1].id
            return _FakeResult(
                [
                    (parent_id, "CNY", Decimal("100.00")),
                    (child_id, "USD", Decimal("10.00")),
                ]
            )
        return _FakeResult([])


@pytest.mark.asyncio
async def test_list_budgets_fx_and_delete_budget(monkeypatch: pytest.MonkeyPatch) -> None:
    user = _make_user()
    parent_cat = Category(
        id=uuid.uuid4(),
        user_id=user.id,
        parent_id=None,
        name="餐饮美食",
        flow_type="expense",
        icon="fork-spoon",
        sort_order=0,
    )
    child_cat = Category(
        id=uuid.uuid4(),
        user_id=user.id,
        parent_id=parent_cat.id,
        name="咖啡饮品",
        flow_type="expense",
        icon="fork-spoon",
        sort_order=1,
    )
    budget = Budget(
        id=uuid.uuid4(),
        user_id=user.id,
        category_id=parent_cat.id,
        year_month="2026-12",
        amount_limit=Decimal("500.00"),
        currency="CNY",
    )
    db = _FakeBudgetDb([budget], [parent_cat, child_cat])

    async def _fake_fx(_db: Any, src: str, dst: str, _as_of: Any) -> Decimal:
        if src == "USD" and dst == "CNY":
            return Decimal("7.00")
        return Decimal("1")

    monkeypatch.setattr(budgets_api, "get_fx_rate_as_of", _fake_fx)

    items = await budgets_api.list_budgets(
        month="2026-12",
        current_user=user,
        db=db,  # type: ignore[arg-type]
    )
    assert db.saw_exclude_investment_link is True
    assert len(items) == 1
    # 100.00 CNY + 10.00 USD * 7 = 170.00
    assert format(items[0].spent_amount, "f") == "170.00"
    assert format(items[0].remaining_amount, "f") == "330.00"

    await budgets_api.delete_budget(
        budget_id=budget.id,
        current_user=user,
        db=db,  # type: ignore[arg-type]
    )
    assert db.deleted == [budget.id]
    assert db.committed is True

    with pytest.raises(HTTPException) as exc_info:
        await budgets_api.delete_budget(
            budget_id=uuid.uuid4(),
            current_user=user,
            db=db,  # type: ignore[arg-type]
        )
    assert exc_info.value.status_code == 404
