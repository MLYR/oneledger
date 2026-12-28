"""后端统一日志配置：结构化脱敏、stdout 与 JSONL 轮转落盘、在线临时 DEBUG 及 DB 转发。"""

from __future__ import annotations

import json
import logging
import os
import sys
import traceback as tb_module
from collections.abc import Callable
from contextvars import ContextVar
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from logging.handlers import RotatingFileHandler
from pathlib import Path
from typing import Any

from app.core.config import get_settings
from app.core.log_redaction import redact_text, redact_value

# 请求链路上下文变量，由 HTTP 中间件设置并在同一协程内透传至全部日志记录。
request_id_var: ContextVar[str | None] = ContextVar("oneledger_request_id", default=None)
client_type_var: ContextVar[str | None] = ContextVar("oneledger_client_type", default=None)

LOG_FILE_BASENAME = "api.jsonl"
# 四个独立应用物理日志分仓映射：API 端 / Web 端 / 移动端 / 后台定时任务。
APP_LOG_FILES: dict[str, str] = {
    "backend": "api.jsonl",
    "web": "web.jsonl",
    "mobile": "mobile.jsonl",
    "scheduler": "scheduler.jsonl",
}
ALL_LOG_BASENAMES: tuple[str, ...] = tuple(APP_LOG_FILES.values())
_MAX_MESSAGE_LEN = 4000
_MAX_TRACEBACK_LEN = 16000


def infer_source_and_category(logger_name: str) -> tuple[str, str]:
    """根据 Python logger 名称自动推断 `source` 与 `category` 分类。"""
    name = logger_name.lower()
    if name.startswith("app.jobs") or name.startswith("apscheduler"):
        return "scheduler", "job"
    if "market" in name or "qdii" in name:
        return "backend", "market"
    if "exchange" in name or "binance" in name:
        return "backend", "exchange"
    if ".ai" in name or name.endswith("ai"):
        return "backend", "ai"
    if "backup" in name:
        return "backend", "backup"
    if "auth" in name or "security" in name:
        return "backend", "security"
    if "middleware" in name or "uvicorn" in name:
        return "backend", "http"
    return "backend", "exception"


class RedactingFilter(logging.Filter):
    """全局脱敏与上下文注入过滤器：自动注入 `request_id` 并清洗消息文本。"""

    def filter(self, record: logging.LogRecord) -> bool:
        if not getattr(record, "request_id", None):
            record.request_id = request_id_var.get()
        if not getattr(record, "client_type", None):
            record.client_type = client_type_var.get()
        # 仅在有参数或原始消息为字符串时统一格式化并脱敏，避免后续 Formatter 暴露敏感明文。
        try:
            rendered = record.getMessage()
        except Exception:
            rendered = str(record.msg)
        record.msg = redact_text(rendered)
        record.args = ()
        return True


class JsonLineFormatter(logging.Formatter):
    """JSONL 行格式化器：每条日志输出完整单行 UTF-8 JSON，供前端全量日志流直查与下载。"""

    def format(self, record: logging.LogRecord) -> str:
        ts = datetime.fromtimestamp(record.created, tz=UTC).isoformat()
        inferred_src, inferred_cat = infer_source_and_category(record.name)
        source = getattr(record, "log_source", None) or inferred_src
        category = getattr(record, "log_category", None) or inferred_cat
        extra_ctx = getattr(record, "log_context", None)
        context: dict[str, Any] = redact_value(extra_ctx) if isinstance(extra_ctx, dict) else {}
        client_type = getattr(record, "client_type", None)
        if client_type and "client_type" not in context:
            context["client_type"] = client_type
        payload: dict[str, Any] = {
            "ts": ts,
            "level": record.levelname,
            "source": source,
            "category": category,
            "logger": record.name,
            "request_id": getattr(record, "request_id", None),
            "message": redact_text(record.getMessage())[:_MAX_MESSAGE_LEN],
            "context": context,
        }
        if record.exc_info:
            raw_tb = "".join(tb_module.format_exception(*record.exc_info))
            payload["traceback"] = redact_text(raw_tb)[:_MAX_TRACEBACK_LEN]
        return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))


class ReadableConsoleFormatter(logging.Formatter):
    """控制台可读格式化器：供 `docker logs` 与本地终端快速排查问题。"""

    def format(self, record: logging.LogRecord) -> str:
        ts = datetime.fromtimestamp(record.created, tz=UTC).strftime("%Y-%m-%d %H:%M:%S")
        rid = getattr(record, "request_id", None) or "-"
        msg = redact_text(record.getMessage())
        line = f"{ts}Z [{record.levelname:<7}] [{rid}] {record.name}: {msg}"
        if record.exc_info:
            raw_tb = "".join(tb_module.format_exception(*record.exc_info))
            line = f"{line}\n{redact_text(raw_tb)[:_MAX_TRACEBACK_LEN]}"
        return line


DbLogSink = Callable[[dict[str, Any]], None]


class DbForwardingHandler(logging.Handler):
    """自动将业务 WARNING 及以上日志异步转发至 PostgreSQL `system_logs` 表。"""

    def __init__(self) -> None:
        super().__init__(level=logging.WARNING)
        self._sink: DbLogSink | None = None

    def set_sink(self, sink: DbLogSink | None) -> None:
        self._sink = sink

    def emit(self, record: logging.LogRecord) -> None:
        if self._sink is None:
            return
        # 跳过已由上层显式入库或来自日志服务自身的记录，杜绝重复与递归死循环。
        if getattr(record, "skip_db", False):
            return
        if record.name.startswith("app.services.system_logs") or record.name.startswith(
            "app.core.logging"
        ):
            return

        source, inferred_cat = infer_source_and_category(record.name)
        source = getattr(record, "log_source", None) or source
        category = getattr(record, "log_category", None) or inferred_cat
        raw_tb: str | None = None
        if record.exc_info:
            raw_tb = redact_text("".join(tb_module.format_exception(*record.exc_info)))[
                :_MAX_TRACEBACK_LEN
            ]

        extra_ctx = getattr(record, "log_context", None)
        context: dict[str, Any] = redact_value(extra_ctx) if isinstance(extra_ctx, dict) else {}
        client_type = getattr(record, "client_type", None)
        if client_type and "client_type" not in context:
            context["client_type"] = client_type

        payload = {
            "level": record.levelname,
            "source": source,
            "category": category,
            "logger_name": record.name[:128],
            "request_id": getattr(record, "request_id", None),
            "message": redact_text(record.getMessage())[:_MAX_MESSAGE_LEN],
            "context": context,
            "traceback": raw_tb,
        }
        try:
            self._sink(payload)
        except Exception:
            # 数据库转发失败时静默放弃，stdout 与文件日志已保留完整现场。
            pass


@dataclass(slots=True)
class DebugModeState:
    """后端在线临时 DEBUG 模式运行态快照。"""

    base_level: str
    effective_level: str
    debug_enabled: bool
    expires_at: datetime | None
    remaining_seconds: int


_base_log_level_name: str = "INFO"
_debug_expires_at: datetime | None = None
_db_forwarding_handler: DbForwardingHandler | None = None
_configured: bool = False


def _normalize_level(level_name: str) -> str:
    upper = (level_name or "INFO").strip().upper()
    return upper if upper in {"DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"} else "INFO"


def _apply_app_logger_level(level_name: str) -> None:
    norm = _normalize_level(level_name)
    level = getattr(logging, norm, logging.INFO)
    logging.getLogger("app").setLevel(level)
    logging.getLogger().setLevel(level)
    # 临时开启 DEBUG 时同步放开 httpx 外网请求日志，关闭后自动回落 WARNING 防止日常刷屏。
    logging.getLogger("httpx").setLevel(logging.INFO if norm == "DEBUG" else logging.WARNING)


def refresh_debug_mode_expiry(*, now_utc: datetime | None = None) -> DebugModeState:
    """检查临时 DEBUG 是否已到期，到期则自动回落至基础日志级别并返回最新状态。"""
    global _debug_expires_at
    now = now_utc or datetime.now(UTC)
    if _debug_expires_at is not None and now >= _debug_expires_at:
        _debug_expires_at = None
        _apply_app_logger_level(_base_log_level_name)
    if _debug_expires_at is not None:
        remaining = max(0, int((_debug_expires_at - now).total_seconds()))
        return DebugModeState(
            base_level=_base_log_level_name,
            effective_level="DEBUG",
            debug_enabled=True,
            expires_at=_debug_expires_at,
            remaining_seconds=remaining,
        )
    return DebugModeState(
        base_level=_base_log_level_name,
        effective_level=_base_log_level_name,
        debug_enabled=_base_log_level_name == "DEBUG",
        expires_at=None,
        remaining_seconds=0,
    )


def set_temporary_debug_mode(
    *,
    enabled: bool,
    duration_minutes: int = 30,
    now_utc: datetime | None = None,
) -> DebugModeState:
    """在线临时开启或关闭后端 DEBUG 级别（免重启容器，支持自动到期回落）。"""
    global _debug_expires_at
    now = now_utc or datetime.now(UTC)
    if enabled:
        clamped = max(1, min(120, int(duration_minutes)))
        _debug_expires_at = now + timedelta(minutes=clamped)
        _apply_app_logger_level("DEBUG")
    else:
        _debug_expires_at = None
        _apply_app_logger_level(_base_log_level_name)
    return refresh_debug_mode_expiry(now_utc=now)


def set_db_log_sink(sink: DbLogSink | None) -> None:
    """注册或解除日志系统的数据库异步写入回调。"""
    global _db_forwarding_handler
    if _db_forwarding_handler is not None:
        _db_forwarding_handler.set_sink(sink)


class AppRoutingFileHandler(logging.Handler):
    """按应用来源分流写入独立轮转 JSONL 文件（api / web / mobile / scheduler）。"""

    def __init__(
        self,
        log_dir: Path,
        *,
        max_bytes: int,
        backup_count: int,
        redacting_filter: logging.Filter,
        formatter: logging.Formatter,
    ) -> None:
        super().__init__(level=logging.DEBUG)
        self._handlers: dict[str, RotatingFileHandler] = {}
        for source_key, filename in APP_LOG_FILES.items():
            h = RotatingFileHandler(
                filename=log_dir / filename,
                maxBytes=max_bytes,
                backupCount=backup_count,
                encoding="utf-8",
            )
            h.setLevel(logging.DEBUG)
            h.addFilter(redacting_filter)
            h.setFormatter(formatter)
            self._handlers[source_key] = h

    def emit(self, record: logging.LogRecord) -> None:
        inferred_src, _ = infer_source_and_category(record.name)
        src = str(getattr(record, "log_source", None) or inferred_src).lower()
        target = self._handlers.get(src) or self._handlers["backend"]
        target.emit(record)

    def close(self) -> None:
        for h in self._handlers.values():
            h.close()
        super().close()


def prune_old_log_files(
    log_dir: Path,
    *,
    retention_days: int = 14,
    now_utc: datetime | None = None,
) -> int:
    """按保留天数清理四应用超期轮转日志文件（保留活跃 `*.jsonl` 与无关文件）。"""
    if not log_dir.exists() or not log_dir.is_dir():
        return 0
    now = now_utc or datetime.now(UTC)
    cutoff_ts = (now - timedelta(days=max(1, retention_days))).timestamp()
    removed = 0
    for entry in log_dir.iterdir():
        if not entry.is_file():
            continue
        if entry.name in ALL_LOG_BASENAMES:
            continue
        if not any(entry.name.startswith(f"{base}.") for base in ALL_LOG_BASENAMES):
            continue
        try:
            if entry.stat().st_mtime < cutoff_ts:
                entry.unlink()
                removed += 1
        except OSError:
            continue
    return removed


def configure_logging(*, force: bool = False) -> None:
    """初始化全应用统一日志管线（stdout + 四应用独立 JSONL 轮转 + 脱敏 + DB 转发）。"""
    global _base_log_level_name, _db_forwarding_handler, _configured
    if _configured and not force:
        return

    settings = get_settings()
    _base_log_level_name = _normalize_level(settings.log_level)
    base_level = getattr(logging, _base_log_level_name, logging.INFO)

    redacting_filter = RedactingFilter()
    json_formatter = JsonLineFormatter()
    handlers: list[logging.Handler] = []

    # 1. stdout 处理器：供 docker logs 与本地开发查看。
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(logging.DEBUG)
    console_handler.addFilter(redacting_filter)
    console_handler.setFormatter(
        json_formatter
        if settings.app_env.lower() == "production"
        else ReadableConsoleFormatter()
    )
    handlers.append(console_handler)

    # 2. 四应用独立轮转文件处理器：目录不可写（如测试只读环境）时优雅降级仅输出 stdout。
    log_dir = Path(settings.log_dir)
    try:
        log_dir.mkdir(parents=True, exist_ok=True)
        if os.access(log_dir, os.W_OK):
            routing_handler = AppRoutingFileHandler(
                log_dir,
                max_bytes=max(1024 * 1024, int(settings.log_file_max_bytes)),
                backup_count=max(1, int(settings.log_file_retention_days)),
                redacting_filter=redacting_filter,
                formatter=json_formatter,
            )
            routing_handler.addFilter(redacting_filter)
            handlers.append(routing_handler)
    except OSError:
        pass

    # 3. DB 转发处理器：自动捕获所有模块 WARNING/ERROR/CRITICAL 入库。
    if _db_forwarding_handler is None:
        _db_forwarding_handler = DbForwardingHandler()
    _db_forwarding_handler.filters.clear()
    _db_forwarding_handler.addFilter(redacting_filter)
    handlers.append(_db_forwarding_handler)

    root_logger = logging.getLogger()
    root_logger.handlers.clear()
    root_logger.setLevel(base_level)
    for h in handlers:
        root_logger.addHandler(h)

    # 统一接管业务模块与框架日志器，避免 uvicorn 吞掉 app.* INFO 日志。
    app_logger = logging.getLogger("app")
    app_logger.handlers.clear()
    app_logger.setLevel(base_level)
    app_logger.propagate = True

    for noisy_name, noisy_level in (
        ("httpx", logging.WARNING),
        ("httpcore", logging.WARNING),
        ("sqlalchemy.engine", logging.WARNING),
        ("apscheduler.executors.default", logging.WARNING),
    ):
        logging.getLogger(noisy_name).setLevel(noisy_level)

    # 关闭 uvicorn 默认访问日志避免与 RequestLoggingMiddleware 重复打印。
    for uvicorn_name, lv in (
        ("uvicorn", logging.INFO),
        ("uvicorn.error", logging.INFO),
        ("uvicorn.access", logging.WARNING),
    ):
        ul = logging.getLogger(uvicorn_name)
        ul.handlers.clear()
        ul.setLevel(lv)
        ul.propagate = True

    _configured = True
