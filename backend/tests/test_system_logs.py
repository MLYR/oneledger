"""系统日志与诊断模块测试：覆盖脱敏过滤、Request ID、临时 DEBUG、安全下载与客户端上报。"""

import logging
import uuid
from datetime import UTC, datetime, timedelta
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

import pytest
from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.core.logging import (
    LOG_FILE_BASENAME,
    RedactingFilter,
    prune_old_log_files,
    redact_text,
    redact_value,
    refresh_debug_mode_expiry,
    set_temporary_debug_mode,
)
from app.db.session import get_db
from app.main import app
from app.services.system_logs import list_downloadable_log_files, resolve_safe_log_file

_DUMMY_USER = SimpleNamespace(
    id=uuid.UUID("00000000-0000-0000-0000-000000000001"),
    email="admin@example.com",
    logs_acknowledged_at=None,
)


def test_redaction_masks_all_sensitive_secrets() -> None:
    """确认日志文本与嵌套字典脱敏覆盖密码、JWT、Bearer、API Key 与币安密钥。"""
    raw_text = (
        "Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.signature123 "
        "password=mySecret123 api_key=sk-1234567890abcdef123456 totp_secret=JBSWY3DPEHPK3PXP"
    )
    cleaned = redact_text(raw_text)
    assert "mySecret123" not in cleaned
    assert "sk-1234567890abcdef123456" not in cleaned
    assert "JBSWY3DPEHPK3PXP" not in cleaned
    assert "eyJhbGciOiJIUzI1NiJ9" not in cleaned

    nested = redact_value(
        {
            "password": "plain",
            "api_secret": "binance-secret",
            "nested": {
                "refresh_token": "tok-123",
                "safe": "Bearer secret_bearer_token_abc",
            },
            "path": "/api/v1/accounts",
        }
    )
    assert nested["password"] == "***"
    assert nested["api_secret"] == "***"
    assert nested["nested"]["refresh_token"] == "***"
    assert "secret_bearer_token_abc" not in nested["nested"]["safe"]
    assert nested["path"] == "/api/v1/accounts"

    filt = RedactingFilter()
    record = logging.LogRecord(
        name="app.test",
        level=logging.WARNING,
        pathname=__file__,
        lineno=1,
        msg="failed with api_key=%s",
        args=("sk-abcdef1234567890",),
        exc_info=None,
    )
    assert filt.filter(record) is True
    assert "sk-abcdef1234567890" not in record.getMessage()


def test_temporary_debug_mode_enable_expire_and_disable() -> None:
    """验证在线临时开启 DEBUG 模式、自动到期回落与手动关闭状态流转。"""
    t0 = datetime(2026, 12, 28, 10, 0, tzinfo=UTC)
    enabled = set_temporary_debug_mode(enabled=True, duration_minutes=30, now_utc=t0)
    assert enabled.debug_enabled is True
    assert enabled.effective_level == "DEBUG"
    assert enabled.remaining_seconds == 1800

    # 31 分钟后自动回落为基础级别。
    expired = refresh_debug_mode_expiry(now_utc=t0 + timedelta(minutes=31))
    assert expired.debug_enabled is False
    assert expired.effective_level == expired.base_level
    assert expired.remaining_seconds == 0

    set_temporary_debug_mode(enabled=True, duration_minutes=15, now_utc=t0)
    closed = set_temporary_debug_mode(enabled=False, now_utc=t0)
    assert closed.debug_enabled is False
    assert closed.expires_at is None


def test_log_file_listing_safe_resolve_and_retention_prune(tmp_path: Path) -> None:
    """验证安全日志文件解析拦截路径穿越，且按天清理仅删除超期轮转日志。"""
    now = datetime(2026, 12, 28, 4, 0, tzinfo=UTC)
    active = tmp_path / LOG_FILE_BASENAME
    recent_rot = tmp_path / f"{LOG_FILE_BASENAME}.1"
    old_rot = tmp_path / f"{LOG_FILE_BASENAME}.2"
    unrelated = tmp_path / "notes.txt"
    outside = tmp_path.parent / "secret.jsonl"

    active.write_text('{"msg":"ok"}\n', encoding="utf-8")
    recent_rot.write_text('{"msg":"recent"}\n', encoding="utf-8")
    old_rot.write_text('{"msg":"old"}\n', encoding="utf-8")
    unrelated.write_text("keep", encoding="utf-8")
    outside.write_text("secret", encoding="utf-8")

    try:
        files = list_downloadable_log_files(tmp_path)
        assert {f.filename for f in files} == {LOG_FILE_BASENAME, "api.jsonl.1", "api.jsonl.2"}
        assert resolve_safe_log_file("api.jsonl", tmp_path) == active.resolve()
        assert resolve_safe_log_file("api.jsonl.1", tmp_path) == recent_rot.resolve()
        assert resolve_safe_log_file("../secret.jsonl", tmp_path) is None
        assert resolve_safe_log_file("notes.txt", tmp_path) is None

        import os

        old_ts = (now - timedelta(days=20)).timestamp()
        recent_ts = (now - timedelta(days=2)).timestamp()
        os.utime(old_rot, (old_ts, old_ts))
        os.utime(active, (old_ts, old_ts))
        os.utime(recent_rot, (recent_ts, recent_ts))

        removed = prune_old_log_files(tmp_path, retention_days=14, now_utc=now)
        assert removed == 1
        assert not old_rot.exists()
        assert active.exists()
        assert recent_rot.exists()
        assert unrelated.exists()
    finally:
        if outside.exists():
            outside.unlink()


def test_admin_logs_routes_registered_and_require_auth() -> None:
    """确认全部 6 个系统日志接口已注册 OpenAPI 且强制鉴权。"""
    paths = set(app.openapi()["paths"].keys())
    for expected in (
        "/api/v1/admin/logs",
        "/api/v1/admin/logs/summary",
        "/api/v1/admin/logs/acknowledge",
        "/api/v1/admin/logs/client",
        "/api/v1/admin/logs/debug-mode",
        "/api/v1/admin/logs/download",
    ):
        assert expected in paths

    app.dependency_overrides.pop(get_current_user, None)
    client = TestClient(app)
    resp = client.get("/api/v1/admin/logs")
    assert resp.status_code == 401
    # 验证中间件自动附加 X-Request-Id 响应头与错误体 request_id。
    rid = resp.headers.get("x-request-id")
    assert rid and len(rid) >= 8
    assert resp.json()["error"]["request_id"] == rid


def test_request_id_propagation_and_debug_mode_endpoint(monkeypatch, tmp_path: Path) -> None:
    """验证自定义 X-Request-Id 透传、在线 DEBUG 切换、安全下载与客户端批量上报。"""
    log_file = tmp_path / LOG_FILE_BASENAME
    log_file.write_text('{"level":"INFO","message":"hello"}\n', encoding="utf-8")
    monkeypatch.setenv("LOG_DIR", str(tmp_path))
    get_settings.cache_clear()

    async def _fake_db():
        yield object()

    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    app.dependency_overrides[get_db] = _fake_db
    try:
        client = TestClient(app)

        # 1. 透传自定义合法 X-Request-Id 并测试安全下载。
        dl = client.get(
            "/api/v1/admin/logs/download?filename=api.jsonl",
            headers={"X-Request-Id": "req-trace-99"},
        )
        assert dl.status_code == 200
        assert dl.headers["x-request-id"] == "req-trace-99"
        assert "hello" in dl.text

        # 2. 拦截非法文件名路径穿越。
        bad_dl = client.get("/api/v1/admin/logs/download?filename=../../.env")
        assert bad_dl.status_code == 404
        assert bad_dl.json()["error"]["code"] == "LOG_FILE_NOT_FOUND"

        # 3. 切换在线 DEBUG 模式再关闭。
        with patch("app.api.v1.logs.record_audit_event"):
            on_resp = client.post(
                "/api/v1/admin/logs/debug-mode",
                json={"enabled": True, "duration_minutes": 15},
            )
            assert on_resp.status_code == 200
            assert on_resp.json()["debug_enabled"] is True
            assert on_resp.json()["effective_level"] == "DEBUG"

            off_resp = client.post(
                "/api/v1/admin/logs/debug-mode",
                json={"enabled": False, "duration_minutes": 15},
            )
            assert off_resp.status_code == 200
            assert off_resp.json()["debug_enabled"] is False

        # 4. 客户端日志批量上报接口校验与委托入库。
        with patch(
            "app.api.v1.logs.ingest_client_log_batch",
            new=AsyncMock(return_value=2),
        ) as mock_ingest:
            post_resp = client.post(
                "/api/v1/admin/logs/client",
                json={
                    "items": [
                        {
                            "level": "ERROR",
                            "source": "mobile",
                            "category": "client",
                            "message": "Flutter crash sample",
                        },
                        {
                            "level": "WARNING",
                            "source": "web",
                            "category": "client",
                            "message": "Web unhandled rejection",
                        },
                    ]
                },
            )
            assert post_resp.status_code == 201
            assert post_resp.json() == {"accepted": 2}
            assert mock_ingest.await_count == 1
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        app.dependency_overrides.pop(get_db, None)
        get_settings.cache_clear()
        set_temporary_debug_mode(enabled=False)


@pytest.mark.asyncio
async def test_client_ingest_clamps_future_timestamp_and_redacts() -> None:
    """确认客户端上报会强制脱敏并修正超前未来时间戳，防止污染倒序分页。"""
    from app.services.system_logs_queries import ingest_client_log_batch

    added: list = []

    class _DummySession:
        def add_all(self, objs):
            added.extend(objs)

        async def commit(self):
            return None

    future_ts = datetime.now(UTC) + timedelta(days=3)
    count = await ingest_client_log_batch(
        _DummySession(),  # type: ignore[arg-type]
        user=_DUMMY_USER,  # type: ignore[arg-type]
        items=[
            {
                "level": "error",
                "source": "mobile",
                "category": "client",
                "message": "login fail password=topsecret",
                "context": {"api_key": "sk-live-1234567890abcdef", "screen": "login"},
                "occurred_at": future_ts,
            }
        ],
    )
    assert count == 1
    assert len(added) == 1
    row = added[0]
    assert "topsecret" not in row.message
    assert row.context["api_key"] == "***"
    assert row.context["screen"] == "login"
    assert row.created_at <= datetime.now(UTC) + timedelta(minutes=1)


def test_file_log_stream_query_filters_and_noise_toggles(tmp_path: Path) -> None:
    """验证全量 JSONL 日志流按级别/分类/关键词及探针/日志自查开关精准筛选。"""
    import json

    from app.services.system_logs_files import query_file_system_logs

    lines = [
        {
            "ts": "2026-12-28T01:00:00+00:00",
            "level": "INFO",
            "source": "backend",
            "category": "http",
            "logger": "app.http",
            "request_id": "req-health01",
            "message": "GET /api/v1/health -> 200 (2.1ms)",
            "context": {"path": "/api/v1/health", "is_health": True},
        },
        {
            "ts": "2026-12-28T01:01:00+00:00",
            "level": "INFO",
            "source": "backend",
            "category": "http",
            "logger": "app.http",
            "request_id": "req-logs0001",
            "message": "GET /api/v1/admin/logs -> 200 (5.0ms)",
            "context": {"path": "/api/v1/admin/logs", "is_log_viewer": True},
        },
        {
            "ts": "2026-12-28T01:02:00+00:00",
            "level": "INFO",
            "source": "backend",
            "category": "http",
            "logger": "app.http",
            "request_id": "req-pos00001",
            "message": "GET /api/v1/positions?force_refresh=true -> 200 (48.2ms)",
            "context": {"method": "GET", "path": "/api/v1/positions", "status_code": 200},
        },
        {
            "ts": "2026-12-28T01:03:00+00:00",
            "level": "DEBUG",
            "source": "backend",
            "category": "market",
            "logger": "app.services.market.base",
            "request_id": "req-pos00001",
            "message": "Fetched quote batch from sina_cn",
            "context": {"provider": "sina_cn"},
        },
    ]
    (tmp_path / LOG_FILE_BASENAME).write_text(
        "\n".join(json.dumps(item) for item in lines) + "\n",
        encoding="utf-8",
    )

    # 默认隐藏 /health 与日志页自身轮询，返回最新 2 条全量业务日志。
    rows, total = query_file_system_logs(log_dir=tmp_path)
    assert total == 2
    assert rows[0].level == "DEBUG"
    assert rows[1].request_id == "req-pos00001"

    # 打开 include_health 与 include_log_queries 后全部 4 条可见。
    all_rows, all_total = query_file_system_logs(
        log_dir=tmp_path, include_health=True, include_log_queries=True
    )
    assert all_total == 4
    assert len(all_rows) == 4

    # 支持按关键词匹配 context 字段内容。
    q_rows, q_total = query_file_system_logs(log_dir=tmp_path, q="sina_cn")
    assert q_total == 1
    assert q_rows[0].category == "market"


def test_four_app_log_files_isolation_and_sql_http_filters(tmp_path: Path) -> None:
    """验证 API/Web/移动端/任务四分仓物理隔离，以及 method/status_group/has_sql 筛选。"""
    import json

    from app.services.system_logs_files import query_file_system_logs

    (tmp_path / "api.jsonl").write_text(
        json.dumps(
            {
                "ts": "2026-12-28T03:00:00+00:00",
                "level": "INFO",
                "source": "backend",
                "category": "http",
                "logger": "app.http",
                "request_id": "req-sql-001",
                "message": "POST /api/v1/transactions -> 201 (22.0ms · 2 SQL 5.1ms)",
                "context": {
                    "method": "POST",
                    "path": "/api/v1/transactions",
                    "status_code": 201,
                    "duration_ms": 22.0,
                    "sql_count": 2,
                    "sql_total_ms": 5.1,
                    "sql_queries": [
                        {"index": 1, "sql": "SELECT 1", "duration_ms": 1.1},
                        {"index": 2, "sql": "INSERT INTO transactions ...", "duration_ms": 4.0},
                    ],
                },
            }
        )
        + "\n",
        encoding="utf-8",
    )
    (tmp_path / "web.jsonl").write_text(
        json.dumps(
            {
                "ts": "2026-12-28T03:01:00+00:00",
                "level": "INFO",
                "source": "web",
                "category": "http",
                "logger": "web.api",
                "request_id": "req-sql-001",
                "message": "POST /transactions -> 201 (35ms)",
                "context": {"method": "POST", "status_code": 201},
            }
        )
        + "\n",
        encoding="utf-8",
    )
    (tmp_path / "mobile.jsonl").write_text(
        json.dumps(
            {
                "ts": "2026-12-28T03:02:00+00:00",
                "level": "ERROR",
                "source": "mobile",
                "category": "client",
                "logger": "mobile.crash",
                "message": "Sample mobile error",
                "context": {},
            }
        )
        + "\n",
        encoding="utf-8",
    )

    api_rows, api_total = query_file_system_logs(
        log_dir=tmp_path,
        source="backend",
        method="POST",
        status_group="2xx",
        has_sql=True,
    )
    assert api_total == 1
    assert api_rows[0].context["sql_count"] == 2

    # 支持按调用方 client_type 过滤 API 请求。
    (tmp_path / "api.jsonl").write_text(
        (tmp_path / "api.jsonl").read_text(encoding="utf-8")
        + json.dumps(
            {
                "ts": "2026-12-28T03:00:30+00:00",
                "level": "INFO",
                "source": "backend",
                "category": "http",
                "logger": "app.http",
                "request_id": "req-mob-001",
                "message": "GET /api/v1/positions -> 200 [mobile]",
                "context": {
                    "method": "GET",
                    "path": "/api/v1/positions",
                    "status_code": 200,
                    "client_type": "mobile",
                },
            }
        )
        + "\n",
        encoding="utf-8",
    )
    mob_api_rows, mob_api_total = query_file_system_logs(
        log_dir=tmp_path, source="backend", client_type="mobile"
    )
    assert mob_api_total == 1
    assert mob_api_rows[0].request_id == "req-mob-001"

    web_rows, web_total = query_file_system_logs(log_dir=tmp_path, source="web")
    assert web_total == 1
    assert web_rows[0].source == "web"

    mob_rows, mob_total = query_file_system_logs(log_dir=tmp_path, source="mobile")
    assert mob_total == 1
    assert mob_rows[0].source == "mobile"

    # 允许下载 4 应用分仓日志文件。
    assert resolve_safe_log_file("web.jsonl", tmp_path) is not None
    assert resolve_safe_log_file("mobile.jsonl", tmp_path) is not None
    assert resolve_safe_log_file("scheduler.jsonl", tmp_path) is None  # 不存在返回 None


def test_sql_trace_context_captures_and_redacts() -> None:
    """验证 SQLAlchemy 事件监听器能捕获请求内执行的 SQL 并对敏感参数脱敏。"""
    from sqlalchemy import create_engine, text

    from app.core.sql_trace import begin_sql_trace, end_sql_trace, install_sql_trace_listeners

    mem_engine = create_engine("sqlite:///:memory:")
    install_sql_trace_listeners(mem_engine)

    token = begin_sql_trace()
    try:
        with mem_engine.connect() as conn:
            conn.execute(text("SELECT :password AS secret_val, :name AS ok"), {
                "password": "plain_password_123",
                "name": "oneledger",
            })
    finally:
        queries = end_sql_trace(token)

    assert len(queries) == 1
    assert "SELECT" in queries[0]["sql"]
    assert queries[0]["params"]["password"] == "***"
    assert queries[0]["params"]["name"] == "oneledger"
    assert queries[0]["duration_ms"] >= 0


def test_mobile_client_blocked_from_server_logs_but_allowed_to_ingest() -> None:
    """确认移动端禁止查看/管理服务端日志（返回 403），但仍可上报本机诊断日志。"""

    async def _fake_db():
        yield object()

    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    app.dependency_overrides[get_db] = _fake_db
    try:
        client = TestClient(app)
        mobile_headers = {"X-Client-Type": "mobile"}

        for method, url, payload in (
            ("GET", "/api/v1/admin/logs", None),
            ("GET", "/api/v1/admin/logs/summary", None),
            ("POST", "/api/v1/admin/logs/acknowledge", None),
            ("POST", "/api/v1/admin/logs/debug-mode", {"enabled": True, "duration_minutes": 10}),
            ("GET", "/api/v1/admin/logs/download?filename=api.jsonl", None),
        ):
            resp = client.request(method, url, json=payload, headers=mobile_headers)
            assert resp.status_code == 403, f"{method} {url} should reject mobile client"
            assert resp.json()["error"]["code"] == "WEB_ONLY_LOG_ACCESS"

        # 移动端上报本机诊断日志仍允许通过（供 Web 端 /logs 查看）。
        with patch(
            "app.api.v1.logs.ingest_client_log_batch",
            new=AsyncMock(return_value=1),
        ) as mock_ingest:
            ingest_resp = client.post(
                "/api/v1/admin/logs/client",
                headers=mobile_headers,
                json={
                    "items": [
                        {
                            "level": "INFO",
                            "source": "mobile",
                            "category": "client",
                            "message": "mobile heartbeat",
                        }
                    ]
                },
            )
            assert ingest_resp.status_code == 201
            assert ingest_resp.json() == {"accepted": 1}
            assert mock_ingest.await_count == 1
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        app.dependency_overrides.pop(get_db, None)
