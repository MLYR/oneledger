import uuid
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

import pytest
from fastapi import HTTPException

from app.db.models.investment import Asset, InvestmentTransaction
from app.db.models.ledger import Account, Transaction
from app.db.models.user import User
from app.services.account_history import build_account_daily_history


class _FakeResult:
    def __init__(self, rows: list) -> None:
        self._rows = rows

    def scalars(self) -> "_FakeResult":
        return self

    def all(self) -> list:
        return list(self._rows)


class _FakeHistoryDB:
    def __init__(
        self,
        *,
        transactions: list[Transaction] | None = None,
        inv_rows: list[tuple[InvestmentTransaction, Asset]] | None = None,
        price_rows: list[tuple[uuid.UUID, date, Decimal]] | None = None,
        fx_rows: list[tuple[str, date, Decimal]] | None = None,
        conns: list | None = None,
        pnl_rows: list | None = None,
    ) -> None:
        self.transactions = transactions or []
        self.inv_rows = inv_rows or []
        self.price_rows = price_rows or []
        self.fx_rows = fx_rows or []
        self.conns = conns or []
        self.pnl_rows = pnl_rows or []

    async def execute(self, stmt) -> _FakeResult:  # type: ignore[no-untyped-def]
        sql = str(stmt).lower()
        if "from transactions" in sql:
            return _FakeResult(self.transactions)
        if "from investment_transactions" in sql:
            return _FakeResult(self.inv_rows)
        if "from asset_prices_daily" in sql:
            return _FakeResult(self.price_rows)
        if "from fx_rates_daily" in sql:
            return _FakeResult(self.fx_rows)
        if "from exchange_connections" in sql:
            return _FakeResult(self.conns)
        if "from exchange_daily_pnl" in sql:
            return _FakeResult(self.pnl_rows)
        return _FakeResult([])


def _make_user() -> User:
    return User(
        id=uuid.uuid4(),
        email="owner@oneledger.test",
        password_hash="x",
        base_currency="CNY",
        timezone="Asia/Shanghai",
        ui_preferences={},
    )


@pytest.mark.asyncio
async def test_cash_account_daily_history_back_calculates_with_future_tail() -> None:
    user = _make_user()
    tz = ZoneInfo("Asia/Shanghai")
    today = datetime.now(UTC).astimezone(tz).date()
    d1 = today - timedelta(days=3)
    d2 = today - timedelta(days=2)
    d3 = today - timedelta(days=1)

    acc = Account(
        id=uuid.uuid4(),
        user_id=user.id,
        name="招商储蓄卡",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("1000.00"),
        current_balance=Decimal("1550.00"),
        is_archived=False,
        sort_order=0,
    )
    other_id = uuid.uuid4()
    txs = [
        Transaction(
            id=uuid.uuid4(),
            user_id=user.id,
            tx_type="expense",
            account_id=acc.id,
            amount=Decimal("200.00"),
            currency="CNY",
            occurred_at=datetime(d1.year, d1.month, d1.day, 10, 0, tzinfo=tz).astimezone(UTC),
            tags=[],
            source="manual",
        ),
        Transaction(
            id=uuid.uuid4(),
            user_id=user.id,
            tx_type="income",
            account_id=acc.id,
            amount=Decimal("1000.00"),
            currency="CNY",
            occurred_at=datetime(d2.year, d2.month, d2.day, 9, 0, tzinfo=tz).astimezone(UTC),
            tags=[],
            source="manual",
        ),
        Transaction(
            id=uuid.uuid4(),
            user_id=user.id,
            tx_type="transfer",
            account_id=acc.id,
            to_account_id=other_id,
            amount=Decimal("300.00"),
            to_amount=Decimal("300.00"),
            currency="CNY",
            occurred_at=datetime(d3.year, d3.month, d3.day, 18, 0, tzinfo=tz).astimezone(UTC),
            tags=[],
            source="manual",
        ),
        Transaction(
            id=uuid.uuid4(),
            user_id=user.id,
            tx_type="income",
            account_id=acc.id,
            amount=Decimal("50.00"),
            currency="CNY",
            occurred_at=datetime(today.year, today.month, today.day, 8, 0, tzinfo=tz).astimezone(
                UTC
            ),
            tags=[],
            source="manual",
        ),
    ]

    # Query historical range [d1 .. d3] (excluding today's +50 tail)
    res = await build_account_daily_history(
        _FakeHistoryDB(transactions=txs),  # type: ignore[arg-type]
        current_user=user,
        account=acc,
        start_date=d1,
        end_date=d3,
    )
    assert res.group == "cash"
    assert len(res.points) == 3
    assert res.total_inflow == Decimal("1000.00")
    assert res.total_outflow == Decimal("500.00")
    assert res.net_change == Decimal("500.00")
    # d3 closing = 1550 - 50(today) = 1500
    assert res.points[2].closing_balance == Decimal("1500.00")
    assert res.points[1].closing_balance == Decimal("1800.00")
    assert res.points[0].closing_balance == Decimal("800.00")
    assert res.points[0].total_asset_delta_base == Decimal("-200.00")


@pytest.mark.asyncio
async def test_investment_account_daily_history_includes_holdings_and_fx() -> None:
    user = _make_user()
    tz = ZoneInfo("Asia/Shanghai")
    today = datetime.now(UTC).astimezone(tz).date()
    d1 = today - timedelta(days=2)
    d2 = today - timedelta(days=1)

    acc = Account(
        id=uuid.uuid4(),
        user_id=user.id,
        name="富途证券",
        account_type="brokerage_cash",
        currency="USD",
        initial_balance=Decimal("100.00"),
        current_balance=Decimal("100.00"),
        is_archived=False,
        sort_order=0,
    )
    asset = Asset(
        id=uuid.uuid4(),
        asset_class="US_STOCK",
        symbol="AAPL",
        name="Apple",
        currency="USD",
        metadata_={},
    )
    inv_tx = InvestmentTransaction(
        id=uuid.uuid4(),
        user_id=user.id,
        account_id=acc.id,
        asset_id=asset.id,
        event_type="BUY",
        quantity_delta=Decimal("2"),
        unit_price=Decimal("200"),
        fee=Decimal("0"),
        currency="USD",
        fx_rate_used=Decimal("7.00000000"),
        occurred_at=datetime(d1.year, d1.month, d1.day, 22, 0, tzinfo=tz).astimezone(UTC),
    )
    fx_rows = [("USD", d1 - timedelta(days=1), Decimal("7.00000000"))]
    price_rows = [
        (asset.id, d1, Decimal("210.00")),
        (asset.id, d2, Decimal("220.00")),
    ]

    res = await build_account_daily_history(
        _FakeHistoryDB(
            inv_rows=[(inv_tx, asset)],
            price_rows=price_rows,
            fx_rows=fx_rows,
        ),  # type: ignore[arg-type]
        current_user=user,
        account=acc,
        start_date=d1,
        end_date=d2,
    )
    assert res.group == "investment"
    # d1: cash 100*7=700 + mv 2*210*7=2940 => total 3640
    assert res.points[0].invest_market_value_base == Decimal("2940.00")
    assert res.points[0].total_asset_base == Decimal("3640.00")
    # d2: cash 700 + mv 2*220*7=3080 => total 3780, delta = +140
    assert res.points[1].invest_market_value_base == Decimal("3080.00")
    assert res.points[1].total_asset_base == Decimal("3780.00")
    assert res.points[1].total_asset_delta_base == Decimal("140.00")


@pytest.mark.asyncio
async def test_daily_history_truncates_future_and_validates_range() -> None:
    user = _make_user()
    tz = ZoneInfo("Asia/Shanghai")
    today = datetime.now(UTC).astimezone(tz).date()
    acc = Account(
        id=uuid.uuid4(),
        user_id=user.id,
        name="信用卡",
        account_type="credit_card",
        currency="CNY",
        initial_balance=Decimal("0.00"),
        current_balance=Decimal("-500.00"),
        is_archived=False,
        sort_order=0,
    )
    res = await build_account_daily_history(
        _FakeHistoryDB(),  # type: ignore[arg-type]
        current_user=user,
        account=acc,
        start_date=today - timedelta(days=1),
        end_date=today + timedelta(days=5),
    )
    assert res.end_date == today
    assert len(res.points) == 2

    with pytest.raises(HTTPException) as exc_invalid:
        await build_account_daily_history(
            _FakeHistoryDB(),  # type: ignore[arg-type]
            current_user=user,
            account=acc,
            start_date=today,
            end_date=today - timedelta(days=2),
        )
    assert exc_invalid.value.status_code == 400

    with pytest.raises(HTTPException) as exc_big:
        await build_account_daily_history(
            _FakeHistoryDB(),  # type: ignore[arg-type]
            current_user=user,
            account=acc,
            start_date=today - timedelta(days=400),
            end_date=today,
        )
    assert exc_big.value.status_code == 400


@pytest.mark.asyncio
async def test_cash_account_with_funds_daily_history_includes_holdings() -> None:
    """验证支付宝等日常资金账户挂有基金持仓时，日历史仍完整离线重放持仓市值。"""
    user = _make_user()
    tz = ZoneInfo("Asia/Shanghai")
    today = datetime.now(UTC).astimezone(tz).date()
    d1 = today - timedelta(days=2)
    d2 = today - timedelta(days=1)

    acc = Account(
        id=uuid.uuid4(),
        user_id=user.id,
        name="支付宝",
        account_type="alipay",
        currency="CNY",
        initial_balance=Decimal("4.83"),
        current_balance=Decimal("4.83"),
        is_archived=False,
        sort_order=0,
    )
    fund = Asset(
        id=uuid.uuid4(),
        asset_class="CN_QDII",
        symbol="012922",
        name="纳斯达克100QDII",
        currency="CNY",
        metadata_={},
    )
    inv_tx = InvestmentTransaction(
        id=uuid.uuid4(),
        user_id=user.id,
        account_id=acc.id,
        asset_id=fund.id,
        event_type="BUY",
        quantity_delta=Decimal("1000"),
        unit_price=Decimal("1.5000"),
        fee=Decimal("0"),
        currency="CNY",
        fx_rate_used=Decimal("1.00000000"),
        occurred_at=datetime(d1.year, d1.month, d1.day, 14, 0, tzinfo=tz).astimezone(UTC),
    )
    price_rows = [
        (fund.id, d1, Decimal("1.5200")),
        (fund.id, d2, Decimal("1.5500")),
    ]

    res = await build_account_daily_history(
        _FakeHistoryDB(inv_rows=[(inv_tx, fund)], price_rows=price_rows),  # type: ignore[arg-type]
        current_user=user,
        account=acc,
        start_date=d1,
        end_date=d2,
    )
    assert res.group == "cash"
    # d1: 余额 4.83 + 基金 1000*1.52 = 1524.83
    assert res.points[0].invest_market_value_base == Decimal("1520.00")
    assert res.points[0].total_asset_base == Decimal("1524.83")
    # d2: 余额 4.83 + 基金 1000*1.55 = 1554.83，当日净增 +30.00
    assert res.points[1].invest_market_value_base == Decimal("1550.00")
    assert res.points[1].total_asset_base == Decimal("1554.83")
    assert res.points[1].total_asset_delta_base == Decimal("30.00")
