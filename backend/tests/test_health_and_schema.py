from unittest.mock import AsyncMock, patch

import pytest
from httpx import ASGITransport, AsyncClient

from app.db.base import Base
from app.db.models import *  # noqa: F401, F403
from app.main import app


def test_orm_metadata_contains_all_20_core_tables() -> None:
    expected = {
        "users",
        "refresh_tokens",
        "accounts",
        "categories",
        "transactions",
        "budgets",
        "recurring_rules",
        "assets",
        "qdii_valuation_config",
        "positions",
        "investment_transactions",
        "market_quote_cache",
        "asset_prices_daily",
        "fx_rates_daily",
        "net_worth_snapshots",
        "exchange_connections",
        "exchange_futures_positions",
        "exchange_futures_trades",
        "exchange_futures_incomes",
        "exchange_daily_pnl",
    }
    assert expected == set(Base.metadata.tables.keys())


@pytest.mark.asyncio
async def test_health_endpoint_ok_and_degraded() -> None:
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        with (
            patch("app.api.v1.health.check_db_connection", new=AsyncMock(return_value=True)),
            patch("app.api.v1.health.is_scheduler_running", return_value=True),
        ):
            res = await client.get("/api/v1/health")
            assert res.status_code == 200
            body = res.json()
            assert body["status"] == "ok"
            assert body["database"] == "up"
            assert body["scheduler"] == "running"

        with (
            patch("app.api.v1.health.check_db_connection", new=AsyncMock(return_value=False)),
            patch("app.api.v1.health.is_scheduler_running", return_value=False),
        ):
            res = await client.get("/api/v1/health")
            assert res.status_code == 200
            assert res.json()["status"] == "degraded"
