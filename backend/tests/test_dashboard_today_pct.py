import uuid
from datetime import UTC, date, datetime
from decimal import Decimal
from unittest.mock import AsyncMock, patch

import pytest

from app.api.v1.dashboard import get_dashboard_today
from app.db.models.ledger import Transaction
from app.db.models.user import User
from app.schemas.investments import (
    PositionItemOut,
    PositionsResponse,
    PositionsSummaryOut,
)
from app.services.exchange.aggregation import FuturesAggregate


class _FakeResult:
    def __init__(self, rows: list) -> None:
        self._rows = rows

    def scalars(self) -> "_FakeResult":
        return self

    def all(self) -> list:
        return list(self._rows)


class _FakeDB:
    def __init__(self, txs: list[Transaction]) -> None:
        self.txs = txs

    async def execute(self, stmt) -> _FakeResult:  # type: ignore[no-untyped-def]
        sql = str(stmt).lower()
        if "from transactions" in sql:
            return _FakeResult(self.txs)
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
async def test_today_pnl_pct_includes_futures_equity_and_exposes_ids() -> None:
    user = _make_user()
    acc_id = uuid.uuid4()
    cat_id = uuid.uuid4()
    asset_id = uuid.uuid4()
    pos_id = uuid.uuid4()
    tx = Transaction(
        id=uuid.uuid4(),
        user_id=user.id,
        tx_type="expense",
        account_id=acc_id,
        category_id=cat_id,
        amount=Decimal("28.50"),
        currency="CNY",
        occurred_at=datetime.now(UTC),
        source="manual",
        note="午餐",
    )
    pos_item = PositionItemOut(
        position_id=pos_id,
        account_id=acc_id,
        account_name="证券户",
        asset_id=asset_id,
        asset_class="CRYPTO",
        symbol="BTC",
        name="Bitcoin",
        currency="USD",
        quantity=Decimal("0"),
        avg_cost=Decimal("0"),
        avg_cost_fx=Decimal("1"),
        realized_pnl=Decimal("0"),
        dividend_total=Decimal("0"),
        latest_price=Decimal("90000"),
        is_estimated=False,
        base_currency="CNY",
        current_fx_rate=Decimal("7.2"),
        cost_basis_base=Decimal("0"),
        market_value_native=Decimal("0"),
        market_value_base=Decimal("0"),
        unrealized_pnl_base=Decimal("0"),
        asset_pnl_base=Decimal("0"),
        fx_pnl_base=Decimal("0"),
        today_pnl_base=Decimal("0"),
        live_pnl_base=None,
        realized_pnl_base=Decimal("0"),
        dividend_total_base=Decimal("0"),
        live_status="closed",
        weight_pct=Decimal("0"),
    )
    mock_pos = PositionsResponse(
        summary=PositionsSummaryOut(
            base_currency="CNY",
            total_market_value=Decimal("5000.00"),
            settled_market_value=Decimal("5000.00"),
            total_cost_basis=Decimal("5000.00"),
            total_unrealized_pnl=Decimal("0.00"),
            total_asset_pnl=Decimal("0.00"),
            total_fx_pnl=Decimal("0.00"),
            total_today_pnl=Decimal("-53.74"),
            today_live_pnl=Decimal("-53.74"),
            today_live_count=1,
            total_realized_pnl=Decimal("0.00"),
            total_dividend=Decimal("0.00"),
            futures_equity_base=Decimal("5000.00"),
            futures_today_pnl_base=Decimal("-53.74"),
            futures_position_count=1,
            latest_settled_date=date.today(),
        ),
        items=[pos_item],
        fetched_at=datetime.now(UTC),
    )

    with (
        patch("app.api.v1.dashboard.list_positions", new=AsyncMock(return_value=mock_pos)),
        patch(
            "app.api.v1.dashboard.get_user_futures_aggregate",
            new=AsyncMock(return_value=FuturesAggregate()),
        ),
        patch(
            "app.api.v1.dashboard.get_fx_rate_as_of",
            new=AsyncMock(return_value=Decimal("1")),
        ),
    ):
        resp = await get_dashboard_today(
            force_refresh=False,
            current_user=user,
            db=_FakeDB([tx]),  # type: ignore[arg-type]
        )

    assert resp.today_pnl_pct == Decimal("-1.06")
    assert resp.top_movers[0].position_id == pos_id
    assert resp.recent_transactions[0].account_id == acc_id
    assert resp.recent_transactions[0].category_id == cat_id
