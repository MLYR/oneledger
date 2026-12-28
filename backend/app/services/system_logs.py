"""系统日志写入、异步调度、审计埋点、安全文件下载与留存清理服务。"""

from __future__ import annotations

import asyncio
import logging
import re
import time
import traceback as tb_module
import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

from sqlalchemy import delete
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.core.logging import (
    LOG_FILE_BASENAME,
    prune_old_log_files,
    redact_text,
    redact_value,
    request_id_var,
)
from app.db.models.system_log import SystemLog
from app.db.session import AsyncSessionLocal

logger = logging.getLogger(__name__)

VALID_LEVELS = frozenset({"DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"})
VALID_SOURCES = frozenset({"backend", "scheduler", "web", "mobile"})
VALID_CATEGORIES = frozenset(
    {"http", "exception", "job", "security", "market", "exchange", "ai", "backup", "client"}
)
ERROR_LEVELS = ("ERROR", "CRITICAL")

_MAX_BACKGROUND_LOG_TASKS = 128
MAX_MESSAGE_LEN = 4000
MAX_TRACEBACK_LEN = 16000
_SAFE_LOG_FILENAME_RE = re.compile(
    r"^(?:api|web|mobile|scheduler)\.jsonl(?:\.\d{1,3})?$"
)

# 持有正在执行的异步写库 Task 引用，避免被垃圾回收，并在退出时取消。
_pending_log_tasks: set[asyncio.Task[None]] = set()


def normalize_level(level: str) -> str:
    upper = (level or "INFO").strip().upper()
    return upper if upper in VALID_LEVELS else "INFO"


def normalize_source(source: str) -> str:
    lower = (source or "backend").strip().lower()
    return lower if lower in VALID_SOURCES else "backend"


def normalize_category(category: str) -> str:
    lower = (category or "exception").strip().lower()
    return lower if lower in VALID_CATEGORIES else "exception"


def truncate_text(text: str | None, limit: int) -> str | None:
    if text is None:
        return None
    if len(text) <= limit:
        return text
    return text[:limit] + "...[truncated]"


async def write_system_log_entry(
    *,
    level: str,
    source: str,
    category: str,
    message: str,
    logger_name: str = "",
    request_id: str | None = None,
    user_id: uuid.UUID | None = None,
    context: dict[str, Any] | None = None,
    traceback_text: str | None = None,
    created_at: datetime | None = None,
) -> None:
    """使用独立数据库会话持久化单条脱敏日志；DB 不可用时静默降级至文件日志。"""
    clean_msg = truncate_text(redact_text(message), MAX_MESSAGE_LEN) or ""
    clean_tb = truncate_text(redact_text(traceback_text), MAX_TRACEBACK_LEN)
    clean_ctx = redact_value(context) if isinstance(context, dict) else {}
    rid = (request_id or request_id_var.get() or "").strip()[:64] or None

    try:
        async with AsyncSessionLocal() as session:
            entry = SystemLog(
                created_at=created_at or datetime.now(UTC),
                level=normalize_level(level),
                source=normalize_source(source),
                category=normalize_category(category),
                logger_name=(logger_name or "")[:128],
                request_id=rid,
                user_id=user_id,
                message=clean_msg,
                context=clean_ctx if isinstance(clean_ctx, dict) else {},
                traceback=clean_tb,
            )
            session.add(entry)
            await session.commit()
    except Exception as exc:
        # 仅打到 stdout/文件并设 skip_db=True，绝对禁止递归回写 DB。
        logger.debug(
            "Failed to persist system_log entry: %s",
            exc,
            extra={"skip_db": True},
        )


def schedule_system_log_write(payload: dict[str, Any]) -> None:
    """在运行中的事件循环中非阻塞投递写库任务；异常风暴时限流丢弃防打爆连接池。"""
    if len(_pending_log_tasks) >= _MAX_BACKGROUND_LOG_TASKS:
        return
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        return
    if loop.is_closed():
        return

    task = loop.create_task(
        write_system_log_entry(
            level=str(payload.get("level") or "INFO"),
            source=str(payload.get("source") or "backend"),
            category=str(payload.get("category") or "exception"),
            message=str(payload.get("message") or ""),
            logger_name=str(payload.get("logger_name") or ""),
            request_id=payload.get("request_id"),
            user_id=payload.get("user_id"),
            context=payload.get("context"),
            traceback_text=payload.get("traceback"),
            created_at=payload.get("created_at"),
        )
    )
    _pending_log_tasks.add(task)
    task.add_done_callback(_pending_log_tasks.discard)


def record_audit_event(
    *,
    category: str,
    message: str,
    level: str = "INFO",
    source: str = "backend",
    logger_name: str = "app.audit",
    user_id: uuid.UUID | None = None,
    context: dict[str, Any] | None = None,
    traceback_text: str | None = None,
) -> None:
    """记录安全或运维审计事件：同步落结构化文件日志并异步持久化至 `system_logs`。"""
    norm_level = normalize_level(level)
    py_level = getattr(logging, norm_level, logging.INFO)
    audit_logger = logging.getLogger(logger_name)
    audit_logger.log(
        py_level,
        message,
        extra={
            "skip_db": True,
            "log_context": context or {},
            "log_source": source,
            "log_category": category,
        },
    )
    schedule_system_log_write(
        {
            "level": norm_level,
            "source": source,
            "category": category,
            "logger_name": logger_name,
            "request_id": request_id_var.get(),
            "user_id": user_id,
            "message": message,
            "context": context or {},
            "traceback": traceback_text,
        }
    )


def cancel_pending_log_tasks() -> None:
    """应用关闭时取消尚未完成的后台写库任务。"""
    for task in list(_pending_log_tasks):
        if not task.done():
            task.cancel()
    _pending_log_tasks.clear()


@dataclass(slots=True)
class LogFileEntry:
    """宿主机日志目录中可供安全下载的 JSONL 文件描述。"""

    filename: str
    size_bytes: int
    modified_at: datetime


def list_downloadable_log_files(log_dir: Path | None = None) -> list[LogFileEntry]:
    """按修改时间倒序列出可下载的 `api.jsonl` 及轮转日志文件。"""
    directory = log_dir or Path(get_settings().log_dir)
    if not directory.exists() or not directory.is_dir():
        return []
    entries: list[LogFileEntry] = []
    for item in sorted(directory.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
        if not item.is_file() or item.is_symlink():
            continue
        if not _SAFE_LOG_FILENAME_RE.match(item.name):
            continue
        stat = item.stat()
        entries.append(
            LogFileEntry(
                filename=item.name,
                size_bytes=stat.st_size,
                modified_at=datetime.fromtimestamp(stat.st_mtime, tz=UTC),
            )
        )
    return entries


def resolve_safe_log_file(filename: str | None, log_dir: Path | None = None) -> Path | None:
    """严格校验文件名并解析宿主机日志文件路径，彻底阻断路径穿越与符号链接逃逸。"""
    target_name = (filename or LOG_FILE_BASENAME).strip()
    if not _SAFE_LOG_FILENAME_RE.match(target_name):
        return None
    directory = (log_dir or Path(get_settings().log_dir)).resolve()
    candidate = directory / target_name
    if not candidate.exists() or not candidate.is_file() or candidate.is_symlink():
        return None
    resolved = candidate.resolve()
    if resolved.parent != directory:
        return None
    return resolved


async def prune_old_system_logs(
    db: AsyncSession,
    *,
    db_retention_days: int | None = None,
    file_retention_days: int | None = None,
    log_dir: Path | None = None,
    now_utc: datetime | None = None,
) -> tuple[int, int]:
    """清理超期 PostgreSQL 系统日志与宿主机轮转日志文件，返回 `(db_deleted, files_deleted)`。"""
    settings = get_settings()
    now = now_utc or datetime.now(UTC)
    raw_db_days = (
        db_retention_days if db_retention_days is not None else settings.log_db_retention_days
    )
    raw_file_days = (
        file_retention_days
        if file_retention_days is not None
        else settings.log_file_retention_days
    )
    cutoff = now - timedelta(days=max(1, raw_db_days))
    result = await db.execute(delete(SystemLog).where(SystemLog.created_at < cutoff))
    await db.commit()
    db_deleted = int(result.rowcount or 0)
    files_deleted = prune_old_log_files(
        log_dir or Path(settings.log_dir),
        retention_days=max(1, raw_file_days),
        now_utc=now,
    )
    return db_deleted, files_deleted


async def run_tracked_scheduler_job(
    job_id: str,
    runner: Callable[[], Awaitable[tuple[str, str, dict[str, Any]]]],
    *,
    persist_on_skipped: bool = False,
    persist_on_success: bool = True,
) -> None:
    """统一包装后台定时任务：统计耗时、记录结构化台账并在失败时捕获堆栈入库。"""
    started = time.perf_counter()
    try:
        status_label, message, extra_ctx = await runner()
        duration_ms = round((time.perf_counter() - started) * 1000, 1)
        ctx = {"job_id": job_id, "status": status_label, "duration_ms": duration_ms, **extra_ctx}
        should_persist = (
            status_label == "partial"
            or (status_label == "success" and persist_on_success)
            or (status_label == "skipped" and persist_on_skipped)
        )
        level = "WARNING" if status_label == "partial" else "INFO"
        logger.log(
            logging.WARNING if status_label == "partial" else logging.INFO,
            "[job:%s] %s (%sms)",
            job_id,
            message,
            duration_ms,
            extra={
                "skip_db": True,
                "log_source": "scheduler",
                "log_category": "job",
                "log_context": ctx,
            },
        )
        if should_persist:
            await write_system_log_entry(
                level=level,
                source="scheduler",
                category="job",
                logger_name="app.jobs.scheduler",
                message=message,
                context=ctx,
            )
    except Exception as exc:
        duration_ms = round((time.perf_counter() - started) * 1000, 1)
        tb_text = redact_text(
            "".join(tb_module.format_exception(type(exc), exc, exc.__traceback__))
        )
        err_msg = f"定时任务 {job_id} 执行失败：{exc}"
        ctx = {
            "job_id": job_id,
            "status": "failed",
            "duration_ms": duration_ms,
            "exception_type": type(exc).__name__,
        }
        logger.error(
            err_msg,
            exc_info=exc,
            extra={
                "skip_db": True,
                "log_source": "scheduler",
                "log_category": "job",
                "log_context": ctx,
            },
        )
        await write_system_log_entry(
            level="ERROR",
            source="scheduler",
            category="job",
            logger_name="app.jobs.scheduler",
            message=err_msg,
            context=ctx,
            traceback_text=tb_text,
        )
