"""系统日志查询、健康摘要统计、已读游标更新与客户端日志批量入库服务。"""

from __future__ import annotations

import logging
from datetime import UTC, datetime, timedelta
from typing import Any

from sqlalchemy import and_, desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.logging import (
    redact_text,
    redact_value,
    refresh_debug_mode_expiry,
    request_id_var,
)
from app.db.models.system_log import SystemLog
from app.db.models.user import User
from app.services.system_logs import (
    ERROR_LEVELS,
    MAX_MESSAGE_LEN,
    MAX_TRACEBACK_LEN,
    VALID_CATEGORIES,
    VALID_LEVELS,
    VALID_SOURCES,
    list_downloadable_log_files,
    normalize_category,
    normalize_level,
    truncate_text,
)


async def query_system_logs(
    db: AsyncSession,
    *,
    level: str | None = None,
    source: str | None = None,
    category: str | None = None,
    request_id: str | None = None,
    q: str | None = None,
    start_at: datetime | None = None,
    end_at: datetime | None = None,
    page: int = 1,
    page_size: int = 50,
) -> tuple[list[SystemLog], int]:
    """按级别、来源、分类、链路 ID、关键词与时间区间分页检索系统日志。"""
    conditions = []
    if level:
        levels = [lv.strip().upper() for lv in level.split(",") if lv.strip()]
        valid = [lv for lv in levels if lv in VALID_LEVELS]
        if valid:
            conditions.append(SystemLog.level.in_(valid))
    if source:
        norm_source = source.strip().lower()
        if norm_source in VALID_SOURCES:
            conditions.append(SystemLog.source == norm_source)
    if category:
        norm_cat = category.strip().lower()
        if norm_cat in VALID_CATEGORIES:
            conditions.append(SystemLog.category == norm_cat)
    if request_id and request_id.strip():
        rid = request_id.strip()
        conditions.append(SystemLog.request_id.ilike(f"%{rid}%"))
    if q and q.strip():
        keyword = f"%{q.strip()}%"
        conditions.append(
            or_(
                SystemLog.message.ilike(keyword),
                SystemLog.logger_name.ilike(keyword),
                SystemLog.request_id.ilike(keyword),
                SystemLog.traceback.ilike(keyword),
            )
        )
    if start_at is not None:
        conditions.append(SystemLog.created_at >= start_at)
    if end_at is not None:
        conditions.append(SystemLog.created_at <= end_at)

    where_clause = and_(*conditions) if conditions else True
    total = int(
        await db.scalar(select(func.count(SystemLog.id)).where(where_clause)) or 0
    )
    offset = max(0, (page - 1) * page_size)
    rows = list(
        (
            await db.execute(
                select(SystemLog)
                .where(where_clause)
                .order_by(desc(SystemLog.created_at), desc(SystemLog.id))
                .offset(offset)
                .limit(page_size)
            )
        )
        .scalars()
        .all()
    )
    return rows, total


async def get_system_logs_summary(
    db: AsyncSession,
    *,
    user: User,
    now_utc: datetime | None = None,
) -> dict[str, Any]:
    """汇总近 24h 未读错误数、错误/告警计数、最近定时任务状态与运行态日志级别。"""
    now = now_utc or datetime.now(UTC)
    since_24h = now - timedelta(hours=24)
    unread_since = since_24h
    if user.logs_acknowledged_at is not None and user.logs_acknowledged_at > since_24h:
        unread_since = user.logs_acknowledged_at

    unread_errors_24h = int(
        await db.scalar(
            select(func.count(SystemLog.id)).where(
                SystemLog.level.in_(ERROR_LEVELS),
                SystemLog.created_at > unread_since,
            )
        )
        or 0
    )
    errors_24h = int(
        await db.scalar(
            select(func.count(SystemLog.id)).where(
                SystemLog.level.in_(ERROR_LEVELS),
                SystemLog.created_at >= since_24h,
            )
        )
        or 0
    )
    warnings_24h = int(
        await db.scalar(
            select(func.count(SystemLog.id)).where(
                SystemLog.level == "WARNING",
                SystemLog.created_at >= since_24h,
            )
        )
        or 0
    )

    # 读取最近 80 条定时任务记录并在内存按 job_id 去重保留最新一次执行结果。
    job_rows = list(
        (
            await db.execute(
                select(SystemLog)
                .where(SystemLog.category == "job")
                .order_by(desc(SystemLog.created_at))
                .limit(80)
            )
        )
        .scalars()
        .all()
    )
    recent_jobs: list[dict[str, Any]] = []
    seen_job_ids: set[str] = set()
    for row in job_rows:
        ctx = row.context if isinstance(row.context, dict) else {}
        job_id = str(ctx.get("job_id") or row.logger_name or "unknown_job")
        if job_id in seen_job_ids:
            continue
        seen_job_ids.add(job_id)
        recent_jobs.append(
            {
                "job_id": job_id,
                "status": str(
                    ctx.get("status")
                    or ("failed" if row.level in ERROR_LEVELS else "success")
                ),
                "level": row.level,
                "duration_ms": ctx.get("duration_ms"),
                "message": row.message,
                "ran_at": row.created_at,
            }
        )
        if len(recent_jobs) >= 12:
            break

    debug_state = refresh_debug_mode_expiry(now_utc=now)
    return {
        "unread_errors_24h": unread_errors_24h,
        "errors_24h": errors_24h,
        "warnings_24h": warnings_24h,
        "acknowledged_at": user.logs_acknowledged_at,
        "base_level": debug_state.base_level,
        "effective_level": debug_state.effective_level,
        "debug_enabled": debug_state.debug_enabled,
        "debug_expires_at": debug_state.expires_at,
        "debug_remaining_seconds": debug_state.remaining_seconds,
        "recent_jobs": recent_jobs,
        "log_files": list_downloadable_log_files(),
    }


async def acknowledge_system_logs(db: AsyncSession, *, user: User) -> datetime:
    """将当前用户的错误日志已读游标推进到当前 UTC 时间。"""
    now = datetime.now(UTC)
    user.logs_acknowledged_at = now
    db.add(user)
    await db.commit()
    return now


async def ingest_client_log_batch(
    db: AsyncSession,
    *,
    user: User,
    items: list[dict[str, Any]],
) -> int:
    """批量校验、二次脱敏并写入对应应用 JSONL 分仓；WARNING+ 或显式请求同步落库 DB。"""
    if not items:
        return 0
    now = datetime.now(UTC)
    db_models: list[SystemLog] = []
    client_logger = logging.getLogger("app.client")
    accepted = 0

    for raw in items[:200]:
        src = str(raw.get("source") or "mobile").strip().lower()
        if src not in {"web", "mobile"}:
            src = "mobile"
        lv = normalize_level(str(raw.get("level") or "ERROR"))
        cat = normalize_category(str(raw.get("category") or "client"))
        raw_msg = redact_text(str(raw.get("message") or ""))
        msg = truncate_text(raw_msg, MAX_MESSAGE_LEN) or "(empty)"
        tb_raw = raw.get("traceback")
        tb = (
            truncate_text(redact_text(str(tb_raw)), MAX_TRACEBACK_LEN)
            if tb_raw is not None and str(tb_raw).strip()
            else None
        )
        ctx_raw = raw.get("context")
        ctx = redact_value(ctx_raw) if isinstance(ctx_raw, dict) else {}
        if not isinstance(ctx, dict):
            ctx = {}
        rid_raw = raw.get("request_id") or request_id_var.get()
        rid = str(rid_raw).strip()[:64] if rid_raw else None
        ts = raw.get("occurred_at")
        if isinstance(ts, datetime):
            entry_ts = ts.astimezone(UTC) if ts.tzinfo else ts.replace(tzinfo=UTC)
            # 防止客户端时钟漂移写入未来时间戳干扰倒序分页与 24h 统计。
            if entry_ts > now + timedelta(minutes=5):
                entry_ts = now
        else:
            entry_ts = now

        logger_name = str(raw.get("logger_name") or f"client.{src}")[:128]
        accepted += 1

        # 1. 全量路由写入宿主机对应应用分仓文件（web.jsonl / mobile.jsonl），零 DB 写放大。
        py_level = getattr(logging, lv, logging.INFO)
        ctx_for_file = dict(ctx)
        if tb:
            ctx_for_file["traceback"] = tb
        client_logger.log(
            py_level,
            msg,
            extra={
                "skip_db": True,
                "request_id": rid,
                "log_source": src,
                "log_category": cat,
                "log_context": ctx_for_file,
            },
        )

        # 2. 仅 WARNING 及以上级别或调用方显式要求 persist_db=True 时才入库 PostgreSQL。
        persist_flag = raw.get("persist_db")
        should_persist = (
            bool(persist_flag)
            if persist_flag is not None
            else lv in {"WARNING", "ERROR", "CRITICAL"}
        )
        if should_persist:
            db_models.append(
                SystemLog(
                    created_at=entry_ts,
                    level=lv,
                    source=src,
                    category=cat,
                    logger_name=logger_name,
                    request_id=rid,
                    user_id=user.id,
                    message=msg,
                    context=ctx,
                    traceback=tb,
                )
            )

    if db_models:
        db.add_all(db_models)
        await db.commit()
    return accepted
