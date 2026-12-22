import uuid
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any
from zoneinfo import ZoneInfo

import pytest
from fastapi import HTTPException

from app.api.v1 import dashboard as dashboard_api
from app.db.models.market import NetWorthSnapshot
from app.db.models.user import User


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


class _FakeTrendsDb:
    def __init__(self, snaps: list[NetWorthSnapshot]) -> None:
        self._snaps = snaps

    async def execute(self, stmt: Any) -> _FakeResult:
        sql = str(stmt)
        if "FROM net_worth_snapshots" in sql:
            params = stmt.compile().params
            lower: date | None = None
            upper: date | None = None
            for k, v in params.items():
                if isinstance(v, date) and not isinstance(v, datetime):
                    if k.endswith("_1"):
                        upper = v
                    else:
                        lower = v
            # Fallback by value ordering if param suffixes differ
            date_vals = sorted(
                v for v in params.values() if isinstance(v, date) and not isinstance(v, datetime)
            )
            if len(date_vals) == 2:
                lower, upper = date_vals[0], date_vals[1]
            elif len(date_vals) == 1:
                upper = date_vals[0]
            rows = [
                s
                for s in self._snaps
                if (upper is None or s.snapshot_date <= upper)
                and (lower is None or s.snapshot_date >= lower)
            ]
            rows.sort(key=lambda s: s.snapshot_date)
            return _FakeResult(rows)
        return _FakeResult([])


def _make_snap(user_id: uuid.UUID, d: date, pnl: str) -> NetWorthSnapshot:
    return NetWorthSnapshot(
        id=uuid.uuid4(),
        user_id=user_id,
        snapshot_date=d,
        granularity="daily",
        net_worth=Decimal("80000.00"),
        cash_total=Decimal("30000.00"),
        invest_total=Decimal("50000.00"),
        liability_total=Decimal("0.00"),
        daily_pnl=Decimal(pnl),
        daily_expense=Decimal("0.00"),
        has_estimated=False,
        breakdown={"settlement_status": "settled", "has_full_net_worth": True, "items": []},
    )


@pytest.mark.asyncio
async def test_investment_stats_custom_date_range_and_future_clamp() -> None:
    user = User(
        id=uuid.uuid4(),
        email="range@oneledger.local",
        password_hash="h",
        base_currency="CNY",
        timezone="Asia/Shanghai",
    )
    today_local = datetime.now(UTC).astimezone(ZoneInfo("Asia/Shanghai")).date()
    d_minus_5 = today_local - timedelta(days=5)
    d_minus_3 = today_local - timedelta(days=3)
    d_minus_1 = today_local - timedelta(days=1)
    d_plus_2 = today_local + timedelta(days=2)

    snaps = [
        _make_snap(user.id, d_minus_5, "10.00"),
        _make_snap(user.id, d_minus_3, "20.00"),
        _make_snap(user.id, d_minus_1, "30.00"),
        _make_snap(user.id, today_local, "40.00"),
        _make_snap(user.id, d_plus_2, "999.00"),
    ]
    db = _FakeTrendsDb(snaps)

    res_window = await dashboard_api.get_investment_stats(
        range_key="all",
        start_date=d_minus_3,
        end_date=d_minus_1,
        current_user=user,
        db=db,  # type: ignore[arg-type]
    )
    assert [p.date for p in res_window.points] == [d_minus_3, d_minus_1]
    assert format(res_window.total_pnl_in_range, "f") == "50.00"

    # Future end_date must clamp to today_local
    res_clamp = await dashboard_api.get_investment_stats(
        range_key="all",
        start_date=d_minus_3,
        end_date=d_plus_2,
        current_user=user,
        db=db,  # type: ignore[arg-type]
    )
    assert [p.date for p in res_clamp.points] == [d_minus_3, d_minus_1, today_local]

    # Invalid range (end < start) raises 400
    with pytest.raises(HTTPException) as exc_info:
        await dashboard_api.get_investment_stats(
            range_key="all",
            start_date=today_local,
            end_date=d_minus_3,
            current_user=user,
            db=db,  # type: ignore[arg-type]
        )
    assert exc_info.value.status_code == 400
