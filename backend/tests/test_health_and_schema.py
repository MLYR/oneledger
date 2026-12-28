"""健康检查接口、ORM 核心表清单与 `0005`/`0006`/`0007` 中文备注迁移一致性测试。"""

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
_VERSIONS_DIR = Path(__file__).resolve().parent.parent / "alembic" / "versions"
_MIGRATION_0005_PATH = _VERSIONS_DIR / "0005_chinese_table_and_column_comments.py"
_MIGRATION_0006_PATH = _VERSIONS_DIR / "0006_system_logs.py"
_MIGRATION_0007_PATH = _VERSIONS_DIR / "0007_account_calibrations.py"


def _load_migration(name: str, path: Path):
    """通过文件路径动态加载指定 Alembic 迁移模块，校验备注字典与 revision 限长。"""
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_orm_metadata_contains_all_22_core_tables() -> None:
    """确认 ORM 元数据完整注册全部 22 张核心业务表。"""
    expected = {
        "users",
        "refresh_tokens",
        "accounts",
        "account_calibrations",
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
        "system_logs",
    }
    assert expected == set(Base.metadata.tables.keys())


def test_orm_and_migration_chinese_comments_complete() -> None:
    """确认全部 22 张表及全部字段均具 ORM 中文备注，且同 `0005`/`0006`/`0007` 迁移一致。"""
    tables = Base.metadata.tables
    assert len(tables) == 22

    m0005 = _load_migration("migration_0005", _MIGRATION_0005_PATH)
    m0006 = _load_migration("migration_0006", _MIGRATION_0006_PATH)
    m0007 = _load_migration("migration_0007", _MIGRATION_0007_PATH)
    assert m0005.revision == "0005_chinese_comments"
    assert len(m0005.revision) <= 32
    assert m0005.down_revision == "0004_exchange_futures_history"
    assert m0005._quote_sql_literal("it's") == "it''s"

    assert m0006.revision == "0006_system_logs"
    assert len(m0006.revision) <= 32
    assert m0006.down_revision == "0005_chinese_comments"

    assert m0007.revision == "0007_account_calibrations"
    assert len(m0007.revision) <= 32
    assert m0007.down_revision == "0006_system_logs"

    # 合并 0005（前 20 表）、0006（system_logs）与 0007（account_calibrations）备注映射。
    table_comments: dict[str, str] = {
        **m0005.TABLE_COMMENTS,
        "system_logs": m0006.SYSTEM_LOGS_TABLE_COMMENT,
        "account_calibrations": m0007.TABLE_COMMENT,
    }
    column_comments: dict[str, dict[str, str]] = {
        k: dict(v) for k, v in m0005.COLUMN_COMMENTS.items()
    }
    column_comments["users"]["logs_acknowledged_at"] = m0006.USERS_ACK_COLUMN_COMMENT
    column_comments["system_logs"] = dict(m0006.SYSTEM_LOGS_COLUMN_COMMENTS)
    column_comments["account_calibrations"] = dict(m0007.COLUMN_COMMENTS)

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
