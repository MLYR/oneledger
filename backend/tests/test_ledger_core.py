import uuid
from datetime import UTC, datetime
from decimal import Decimal

import pytest
from fastapi import HTTPException

from app.api.v1.budgets import _month_bounds
from app.schemas.ledger import AccountOut, BudgetOut, TransactionOut
from app.services.ledger import DEFAULT_CATEGORIES, compute_balance_deltas
from app.services.recurring import compute_next_run_at


def test_compute_balance_deltas_exact_decimal() -> None:
    src, dst = compute_balance_deltas("expense", Decimal("123.45"))
    assert src == Decimal("-123.45")
    assert dst == Decimal("0.00")

    src, dst = compute_balance_deltas("income", Decimal("5000.10"))
    assert src == Decimal("5000.10")
    assert dst == Decimal("0.00")

    src, dst = compute_balance_deltas("transfer", Decimal("1000.00"))
    assert src == Decimal("-1000.00")
    assert dst == Decimal("1000.00")

    src, dst = compute_balance_deltas("transfer", Decimal("725.00"), Decimal("100.00"))
    assert src == Decimal("-725.00")
    assert dst == Decimal("100.00")

    with pytest.raises(ValueError, match="Unsupported tx_type"):
        compute_balance_deltas("unknown", Decimal("10.00"))


def test_compute_next_run_at_valid_and_invalid_cron() -> None:
    ref = datetime(2026, 3, 1, 0, 0, 0, tzinfo=UTC)
    nxt = compute_next_run_at("0 9 15 * *", tz_name="Asia/Shanghai", after=ref)
    assert nxt.tzinfo == UTC
    # 2026-03-15 09:00 Asia/Shanghai == 2026-03-15 01:00 UTC
    assert nxt == datetime(2026, 3, 15, 1, 0, 0, tzinfo=UTC)

    with pytest.raises(HTTPException) as exc_info:
        compute_next_run_at("not a cron expr")
    assert exc_info.value.status_code == 400


def test_compute_next_run_at_posix_day_of_week() -> None:
    # 2026-12-21 14:44 Asia/Shanghai (Monday) == 2026-12-21 06:44 UTC
    monday_before_15 = datetime(2026, 12, 21, 6, 44, 0, tzinfo=UTC)

    # POSIX 1 = Monday -> same day 15:00 Asia/Shanghai (07:00 UTC), NOT Tuesday
    nxt_mon = compute_next_run_at("0 15 * * 1", tz_name="Asia/Shanghai", after=monday_before_15)
    assert nxt_mon == datetime(2026, 12, 21, 7, 0, 0, tzinfo=UTC)

    # POSIX 0 and 7 both mean Sunday -> 2026-12-27 15:00 Asia/Shanghai (07:00 UTC)
    nxt_sun_0 = compute_next_run_at("0 15 * * 0", tz_name="Asia/Shanghai", after=monday_before_15)
    nxt_sun_7 = compute_next_run_at("0 15 * * 7", tz_name="Asia/Shanghai", after=monday_before_15)
    nxt_sun_name = compute_next_run_at(
        "0 15 * * sun", tz_name="Asia/Shanghai", after=monday_before_15
    )
    assert nxt_sun_0 == datetime(2026, 12, 27, 7, 0, 0, tzinfo=UTC)
    assert nxt_sun_7 == nxt_sun_0
    assert nxt_sun_name == nxt_sun_0

    # Range crossing Sunday (0-5 = Sun..Fri) on Saturday 2026-12-26 10:00 CST -> Sun 12-27 09:00 CST
    saturday = datetime(2026, 12, 26, 2, 0, 0, tzinfo=UTC)
    nxt_sun_fri = compute_next_run_at("0 9 * * 0-5", tz_name="Asia/Shanghai", after=saturday)
    assert nxt_sun_fri == datetime(2026, 12, 27, 1, 0, 0, tzinfo=UTC)

    # fri-sun and 5-7 on Saturday -> Sunday 09:00 CST
    nxt_fri_sun = compute_next_run_at("0 9 * * fri-sun", tz_name="Asia/Shanghai", after=saturday)
    nxt_5_7 = compute_next_run_at("0 9 * * 5-7", tz_name="Asia/Shanghai", after=saturday)
    assert nxt_fri_sun == datetime(2026, 12, 27, 1, 0, 0, tzinfo=UTC)
    assert nxt_5_7 == nxt_fri_sun

    # Invalid weekday numbers / ranges return 400
    for bad in ("0 9 * * 8", "0 9 * * 5-2", "0 9 * * foo"):
        with pytest.raises(HTTPException) as exc_info:
            compute_next_run_at(bad, tz_name="Asia/Shanghai", after=monday_before_15)
        assert exc_info.value.status_code == 400


def test_month_bounds_timezone_and_year_rollover() -> None:
    start_utc, end_utc = _month_bounds("2026-12", "Asia/Shanghai")
    # 2026-12-01 00:00+08:00 == 2026-11-30 16:00 UTC
    assert start_utc == datetime(2026, 11, 30, 16, 0, 0, tzinfo=UTC)
    # 2027-01-01 00:00+08:00 == 2026-12-31 16:00 UTC
    assert end_utc == datetime(2026, 12, 31, 16, 0, 0, tzinfo=UTC)

    start_utc2, end_utc2 = _month_bounds("2026-02", "UTC")
    assert start_utc2 == datetime(2026, 2, 1, 0, 0, 0, tzinfo=UTC)
    assert end_utc2 == datetime(2026, 3, 1, 0, 0, 0, tzinfo=UTC)


def test_decimal_string_serialization_no_float_leakage() -> None:
    now = datetime.now(UTC)
    acc = AccountOut(
        id=uuid.uuid4(),
        name="招商银行",
        account_type="bank",
        currency="CNY",
        initial_balance=Decimal("10000.00"),
        current_balance=Decimal("9876.54"),
        credit_limit=None,
        is_archived=False,
        sort_order=0,
        created_at=now,
    )
    acc_dump = acc.model_dump(mode="json")
    assert acc_dump["initial_balance"] == "10000.00"
    assert acc_dump["current_balance"] == "9876.54"
    assert isinstance(acc_dump["current_balance"], str)

    tx = TransactionOut(
        id=uuid.uuid4(),
        tx_type="transfer",
        account_id=uuid.uuid4(),
        to_account_id=uuid.uuid4(),
        category_id=None,
        amount=Decimal("725.00"),
        currency="CNY",
        to_amount=Decimal("100.00"),
        fx_rate_used=Decimal("0.13793103"),
        occurred_at=now,
        note="换汇",
        tags=["fx"],
        source="manual",
        created_at=now,
    )
    tx_dump = tx.model_dump(mode="json")
    assert tx_dump["amount"] == "725.00"
    assert tx_dump["to_amount"] == "100.00"
    assert tx_dump["fx_rate_used"] == "0.13793103"

    budget = BudgetOut(
        id=uuid.uuid4(),
        category_id=None,
        category_name=None,
        year_month="2026-12",
        amount_limit=Decimal("5000.00"),
        spent_amount=Decimal("1250.00"),
        remaining_amount=Decimal("3750.00"),
        usage_ratio=Decimal("0.2500"),
        currency="CNY",
    )
    b_dump = budget.model_dump(mode="json")
    assert b_dump["usage_ratio"] == "0.2500"
    assert isinstance(b_dump["remaining_amount"], str)


def test_default_categories_structure() -> None:
    flow_types = {item[0] for item in DEFAULT_CATEGORIES}
    assert flow_types == {"expense", "income"}
    assert all(len(children) > 0 for _, _, _, children in DEFAULT_CATEGORIES)
