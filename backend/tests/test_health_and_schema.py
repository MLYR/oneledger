"""健康检查接口、ORM 核心表清单与 `0005` 中文备注迁移一致性测试。"""

import importlib.util
import re
from pathlib import Path
from unittest.mock import AsyncMock, patch

import pytest
from httpx import ASGITransport, AsyncClient

from app.db.base import Base
from app.db.models import *  # noqa: F401, F403
from app.main import app

_CHINESE_RE = re.compile(r"[\u4e00-\u9fff]")
_MIGRATION_0005_PATH = (
    Path(__file__).resolve().parent.parent
    / "alembic"
    / "versions"
    / "0005_chinese_table_and_column_comments.py"
)


def _load_migration_0005():
    """通过文件路径动态加载 `0005` 迁移模块，校验备注字典与执行辅助函数。"""
    spec = importlib.util.spec_from_file_location("migration_0005", _MIGRATION_0005_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_orm_metadata_contains_all_20_core_tables() -> None:
    """确认 ORM 元数据完整注册全部 20 张核心业务表。"""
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


def test_orm_and_migration_0005_chinese_comments_complete() -> None:
    """确认全部 20 张表与 262 个字段的 ORM 中文备注同 `0005` 迁移脚本 100% 一致。"""
    tables = Base.metadata.tables
    assert len(tables) == 20

    migration = _load_migration_0005()
    assert migration.revision == "0005_chinese_comments"
    assert len(migration.revision) <= 32
    assert migration.down_revision == "0004_exchange_futures_history"
    assert migration._quote_sql_literal("it's") == "it''s"

    table_comments: dict[str, str] = migration.TABLE_COMMENTS
    column_comments: dict[str, dict[str, str]] = migration.COLUMN_COMMENTS

    assert set(table_comments.keys()) == set(tables.keys())
    assert set(column_comments.keys()) == set(tables.keys())

    for table_name, table in tables.items():
        assert table.comment, f"表 {table_name} 缺少 ORM 中文 comment"
        assert _CHINESE_RE.search(table.comment), f"表 {table_name} 备注不含中文"
        assert table_comments[table_name] == table.comment, f"表 {table_name} 备注与迁移不一致"

        expected_cols = {col.name: col.comment for col in table.columns}
        assert set(column_comments[table_name].keys()) == set(expected_cols.keys()), (
            f"表 {table_name} 列集合与迁移不一致"
        )
        for col_name, col_comment in expected_cols.items():
            assert col_comment, f"列 {table_name}.{col_name} 缺少 ORM 中文 comment"
            assert _CHINESE_RE.search(col_comment), f"列 {table_name}.{col_name} 备注不含中文"
            assert column_comments[table_name][col_name] == col_comment, (
                f"列 {table_name}.{col_name} 备注与迁移不一致"
            )


@pytest.mark.asyncio
async def test_health_endpoint_ok_and_degraded() -> None:
    """验证健康检查接口在正常与依赖降级两种状态下的返回结构。"""
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        # 场景一：数据库连通且调度器运行中，应返回 ok。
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

        # 场景二：数据库不可用且调度器未启动，应返回 degraded。
        with (
            patch("app.api.v1.health.check_db_connection", new=AsyncMock(return_value=False)),
            patch("app.api.v1.health.is_scheduler_running", return_value=False),
        ):
            res = await client.get("/api/v1/health")
            assert res.status_code == 200
            assert res.json()["status"] == "degraded"
