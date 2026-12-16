import uuid
from datetime import UTC, datetime
from decimal import Decimal

import pytest

from app.db.models.ledger import Account
from app.main import app
from app.schemas.investments import InvestmentTxCreate, InvestmentTxUpdate
from app.schemas.ledger import AccountSummaryItem
from app.services.portfolio import (
    compute_linked_cash_spec,
    create_investment_tx_atomic,
    update_investment_tx_atomic,
)
from tests.test_portfolio_m6 import _InMemoryPortfolioDB


def test_cross_currency_linked_cash_spec() -> None:
    # 1. Same currency (USD -> USD): 1:1
    spec_same = compute_linked_cash_spec(
        event_type="BUY",
        quantity_delta=Decimal("10"),
        unit_price=Decimal("200"),
        fee=Decimal("5"),
        tx_currency="USD",
        cash_currency="USD",
        fx_rate_to_base=Decimal("7.20"),
        base_currency="CNY",
    )
    assert spec_same == ("expense", Decimal("2005.00"), Decimal("1.00000000"))

    # 2. Cross currency (USD stock bought from CNY card): multiplied by fx_rate_to_base
    spec_cross = compute_linked_cash_spec(
        event_type="BUY",
        quantity_delta=Decimal("10"),
        unit_price=Decimal("100"),
        fee=Decimal("5"),
        tx_currency="USD",
        cash_currency="CNY",
        fx_rate_to_base=Decimal("7.20"),
        base_currency="CNY",
    )
    assert spec_cross == ("expense", Decimal("7236.00"), Decimal("7.20000000"))

    # 3. Cross currency HKD dividend into CNY bank
    spec_div = compute_linked_cash_spec(
        event_type="DIVIDEND_CASH",
        quantity_delta=Decimal("100"),
        unit_price=Decimal("2.50"),
        fee=Decimal("0"),
        tx_currency="HKD",
        cash_currency="CNY",
        fx_rate_to_base=Decimal("0.92"),
        base_currency="CNY",
    )
    assert spec_div == ("income", Decimal("230.00"), Decimal("0.92000000"))

    # 4. INITIAL / SPLIT never produce linked cash tx
    assert (
        compute_linked_cash_spec(
            event_type="INITIAL",
            quantity_delta=Decimal("10"),
            unit_price=Decimal("100"),
            fee=Decimal("0"),
            tx_currency="CNY",
            cash_currency="CNY",
            fx_rate_to_base=Decimal("1"),
        )
        is None
    )


@pytest.mark.asyncio
async def test_cross_currency_buy_negative_balance_and_patch_sync() -> None:
    user_id = uuid.uuid4()
    # CNY brokerage account with initial balance 1000.00 (smaller than purchase -> goes negative)
    cny_acc = Account(
        id=uuid.uuid4(),
        user_id=user_id,
        name="招商投资账户",
        account_type="brokerage_cash",
        currency="CNY",
        initial_balance=Decimal("1000.00"),
        current_balance=Decimal("1000.00"),
        is_archived=False,
        sort_order=0,
    )
    fake_db = _InMemoryPortfolioDB(cny_acc)

    # Buy 10 USD shares @ 100 + fee 5 = $1005 * 7.20 = 7236.00 CNY -> balance = -6236.00 CNY
    tx1, _asset, _acc = await create_investment_tx_atomic(
        fake_db,  # type: ignore[arg-type]
        user_id=user_id,
        payload=InvestmentTxCreate(
            account_id=cny_acc.id,
            asset_class="US_STOCK",
            symbol="NVDA",
            asset_name="NVIDIA",
            event_type="BUY",
            quantity_delta=Decimal("10"),
            unit_price=Decimal("100.00"),
            fee=Decimal("5.00"),
            currency="USD",
            fx_rate_used=Decimal("7.20"),
            occurred_at=datetime(2026, 12, 15, 10, 0, tzinfo=UTC),
            link_cash_account=True,
        ),
        fx_rate_resolved=Decimal("7.20"),
        base_currency="CNY",
    )
    assert tx1.linked_tx_id is not None
    assert cny_acc.current_balance == Decimal("-6236.00")

    # Patch unit_price from 100.00 -> 50.00 -> new cost = $505 * 7.20 = 3636.00 CNY
    # Balance should atomically adjust to 1000.00 - 3636.00 = -2636.00 CNY
    await update_investment_tx_atomic(
        fake_db,  # type: ignore[arg-type]
        user_id=user_id,
        tx_id=tx1.id,
        payload=InvestmentTxUpdate(unit_price=Decimal("50.00")),
        base_currency="CNY",
    )
    assert cny_acc.current_balance == Decimal("-2636.00")
    linked = fake_db.ledger_txs[tx1.linked_tx_id]
    assert linked.amount == Decimal("3636.00")
    assert linked.currency == "CNY"


def test_accounts_summary_route_and_decimal_serialization() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/accounts/summary" in paths

    item = AccountSummaryItem(
        id=uuid.uuid4(),
        name="招商投资账户",
        account_type="brokerage_cash",
        group="investment",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("2500.00"),
        credit_limit=None,
        is_archived=False,
        sort_order=1,
        created_at=datetime.now(UTC),
        fx_rate_to_base=Decimal("1.00000000"),
        cash_balance_base=Decimal("2500.00"),
        invest_market_value_base=Decimal("45000.00"),
        total_asset_base=Decimal("47500.00"),
        today_pnl_base=Decimal("680.50"),
        unrealized_pnl_base=Decimal("3200.00"),
        position_count=3,
        has_estimated=True,
        is_negative_cash=False,
    )
    dumped = item.model_dump(mode="json")
    assert dumped["total_asset_base"] == "47500.00"
    assert isinstance(dumped["invest_market_value_base"], str)
