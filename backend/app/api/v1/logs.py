"""系统日志与诊断管理接口：提供多维检索、未读摘要、已读确认、客户端上报、临时 DEBUG 与下载。"""

from datetime import datetime
from typing import Any, Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.core.logging import set_temporary_debug_mode
from app.db.models.user import User
from app.db.session import get_db
from app.services.system_logs import record_audit_event, resolve_safe_log_file
from app.services.system_logs_files import query_file_system_logs
from app.services.system_logs_queries import (
    acknowledge_system_logs,
    get_system_logs_summary,
    ingest_client_log_batch,
    query_system_logs,
)

router = APIRouter(prefix="/admin/logs", tags=["admin"])


def _require_web_client(
    x_client_type: str | None = Header(default=None, alias="X-Client-Type"),
) -> None:
    """拦截移动端访问服务端日志读取与管理接口（仅 Web 端可查服务端日志）。"""
    if (x_client_type or "").strip().lower() == "mobile":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={
                "code": "WEB_ONLY_LOG_ACCESS",
                "message": "服务端日志仅支持在 Web 端查看与管理，手机端仅可查看本机日志",
                "details": {},
            },
        )

LogLevelLiteral = Literal["DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"]
LogSourceLiteral = Literal["backend", "scheduler", "web", "mobile"]
LogCategoryLiteral = Literal[
    "http", "exception", "job", "security", "market", "exchange", "ai", "backup", "client"
]


class SystemLogItem(BaseModel):
    """单条持久化系统日志响应项。"""

    id: str
    created_at: datetime
    level: str
    source: str
    category: str
    logger_name: str
    request_id: str | None = None
    message: str
    context: dict[str, Any] = Field(default_factory=dict)
    traceback: str | None = None


class SystemLogListResponse(BaseModel):
    """系统日志分页列表响应。"""

    items: list[SystemLogItem]
    total: int
    page: int
    page_size: int


class RecentJobStatusItem(BaseModel):
    """最近定时任务执行状态摘要项。"""

    job_id: str
    status: str
    level: str
    duration_ms: float | int | None = None
    message: str
    ran_at: datetime


class DownloadableLogFileItem(BaseModel):
    """可下载的原始脱敏 JSONL 日志文件项。"""

    filename: str
    size_bytes: int
    modified_at: datetime


class SystemLogsSummaryResponse(BaseModel):
    """系统日志健康摘要（供顶栏红点、设置页与运维诊断看板消费）。"""

    unread_errors_24h: int
    errors_24h: int
    warnings_24h: int
    acknowledged_at: datetime | None = None
    base_level: str
    effective_level: str
    debug_enabled: bool
    debug_expires_at: datetime | None = None
    debug_remaining_seconds: int
    recent_jobs: list[RecentJobStatusItem]
    log_files: list[DownloadableLogFileItem]


class AcknowledgeLogsResponse(BaseModel):
    """错误日志已读游标更新响应。"""

    acknowledged_at: datetime


class ClientLogEntryIn(BaseModel):
    """客户端（Web/移动端）单条诊断或请求日志上报体。"""

    level: LogLevelLiteral = "ERROR"
    source: Literal["web", "mobile"] = "mobile"
    category: LogCategoryLiteral = "client"
    logger_name: str = Field(default="", max_length=128)
    request_id: str | None = Field(default=None, max_length=64)
    message: str = Field(..., min_length=1, max_length=4000)
    context: dict[str, Any] = Field(default_factory=dict)
    traceback: str | None = Field(default=None, max_length=16000)
    occurred_at: datetime | None = None
    persist_db: bool | None = None


class ClientLogBatchRequest(BaseModel):
    """客户端批量日志上报请求体（单批上限 200 条）。"""

    items: list[ClientLogEntryIn] = Field(..., min_length=1, max_length=200)


class ClientLogBatchResponse(BaseModel):
    """客户端批量日志上报响应。"""

    accepted: int


class DebugModeRequest(BaseModel):
    """在线临时开启/关闭后端 DEBUG 模式请求体。"""

    enabled: bool
    duration_minutes: int = Field(default=30, ge=1, le=120)


class DebugModeResponse(BaseModel):
    """在线临时 DEBUG 模式状态响应。"""

    base_level: str
    effective_level: str
    debug_enabled: bool
    expires_at: datetime | None = None
    remaining_seconds: int


@router.get(
    "",
    response_model=SystemLogListResponse,
    operation_id="listSystemLogs",
    dependencies=[Depends(_require_web_client)],
)
async def list_system_logs(
    scope: Literal["all", "events"] = Query(
        default="all",
        description="all=全量实时日志流（含每次请求与全部级别）；events=数据库30天关键告警与台账",
    ),
    level: str | None = Query(
        default=None, description="按级别过滤，支持逗号分隔如 ERROR,CRITICAL"
    ),
    source: str | None = Query(default=None, description="来源端：backend|scheduler|web|mobile"),
    category: str | None = Query(default=None, description="分类：http|exception|job|security|..."),
    method: str | None = Query(default=None, description="按 HTTP 方法过滤：GET|POST|PATCH|DELETE"),
    status_group: str | None = Query(
        default=None, description="按状态或耗时过滤：2xx|4xx|5xx|slow"
    ),
    client_type: Literal["web", "mobile"] | None = Query(
        default=None, description="按 API 调用方客户端过滤：web|mobile"
    ),
    has_sql: bool | None = Query(default=None, description="仅看包含 SQL 执行记录的请求"),
    request_id: str | None = Query(default=None, description="按全链路追踪 ID 过滤"),
    q: str | None = Query(default=None, description="按正文/模块/堆栈/上下文关键词搜索"),
    start_at: datetime | None = Query(default=None, description="起始 UTC 时间"),
    end_at: datetime | None = Query(default=None, description="截止 UTC 时间"),
    include_health: bool = Query(default=False, description="全量模式下是否包含 /health 探针"),
    include_log_queries: bool = Query(
        default=False, description="全量模式下是否包含日志页自身查询请求"
    ),
    page: int = Query(default=1, ge=1, le=500),
    page_size: int = Query(default=50, ge=1, le=200),
    _current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SystemLogListResponse:
    """分页筛选查询全量实时日志流（`scope=all`）或持久化关键事件表（`scope=events`）。"""
    if scope == "all":
        file_rows, total = query_file_system_logs(
            level=level,
            source=source,
            category=category,
            method=method,
            status_group=status_group,
            client_type=client_type,
            has_sql=has_sql,
            request_id=request_id,
            q=q,
            start_at=start_at,
            end_at=end_at,
            include_health=include_health,
            include_log_queries=include_log_queries,
            page=page,
            page_size=page_size,
        )
        return SystemLogListResponse(
            items=[
                SystemLogItem(
                    id=row.id,
                    created_at=row.created_at,
                    level=row.level,
                    source=row.source,
                    category=row.category,
                    logger_name=row.logger_name,
                    request_id=row.request_id,
                    message=row.message,
                    context=row.context,
                    traceback=row.traceback,
                )
                for row in file_rows
            ],
            total=total,
            page=page,
            page_size=page_size,
        )

    rows, total = await query_system_logs(
        db,
        level=level,
        source=source,
        category=category,
        request_id=request_id,
        q=q,
        start_at=start_at,
        end_at=end_at,
        page=page,
        page_size=page_size,
    )
    return SystemLogListResponse(
        items=[
            SystemLogItem(
                id=str(row.id),
                created_at=row.created_at,
                level=row.level,
                source=row.source,
                category=row.category,
                logger_name=row.logger_name,
                request_id=row.request_id,
                message=row.message,
                context=row.context if isinstance(row.context, dict) else {},
                traceback=row.traceback,
            )
            for row in rows
        ],
        total=total,
        page=page,
        page_size=page_size,
    )


@router.get(
    "/summary",
    response_model=SystemLogsSummaryResponse,
    operation_id="getSystemLogsSummary",
    dependencies=[Depends(_require_web_client)],
)
async def get_logs_summary(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SystemLogsSummaryResponse:
    """返回近 24h 未读错误数、最近定时任务状态、当前 DEBUG 状态与可下载日志文件。"""
    raw = await get_system_logs_summary(db, user=current_user)
    return SystemLogsSummaryResponse(
        unread_errors_24h=raw["unread_errors_24h"],
        errors_24h=raw["errors_24h"],
        warnings_24h=raw["warnings_24h"],
        acknowledged_at=raw["acknowledged_at"],
        base_level=raw["base_level"],
        effective_level=raw["effective_level"],
        debug_enabled=raw["debug_enabled"],
        debug_expires_at=raw["debug_expires_at"],
        debug_remaining_seconds=raw["debug_remaining_seconds"],
        recent_jobs=[RecentJobStatusItem(**job) for job in raw["recent_jobs"]],
        log_files=[
            DownloadableLogFileItem(
                filename=f.filename, size_bytes=f.size_bytes, modified_at=f.modified_at
            )
            for f in raw["log_files"]
        ],
    )


@router.post(
    "/acknowledge",
    response_model=AcknowledgeLogsResponse,
    operation_id="acknowledgeSystemLogs",
    dependencies=[Depends(_require_web_client)],
)
async def acknowledge_logs(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> AcknowledgeLogsResponse:
    """标记当前用户已查阅系统错误日志（清空未读红点）。"""
    ack_at = await acknowledge_system_logs(db, user=current_user)
    return AcknowledgeLogsResponse(acknowledged_at=ack_at)


@router.post(
    "/client",
    response_model=ClientLogBatchResponse,
    status_code=status.HTTP_201_CREATED,
    operation_id="ingestClientLogs",
)
async def post_client_logs(
    body: ClientLogBatchRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ClientLogBatchResponse:
    """接收来自 Web 端或移动端的单条/批量诊断日志并脱敏落库。"""
    accepted = await ingest_client_log_batch(
        db,
        user=current_user,
        items=[item.model_dump() for item in body.items],
    )
    return ClientLogBatchResponse(accepted=accepted)


@router.post(
    "/debug-mode",
    response_model=DebugModeResponse,
    operation_id="setSystemLogDebugMode",
    dependencies=[Depends(_require_web_client)],
)
async def toggle_debug_mode(
    body: DebugModeRequest,
    current_user: User = Depends(get_current_user),
) -> DebugModeResponse:
    """免重启容器临时切换后端 DEBUG 日志级别（到期自动回落）。"""
    state = set_temporary_debug_mode(
        enabled=body.enabled,
        duration_minutes=body.duration_minutes,
    )
    record_audit_event(
        category="security",
        level="INFO",
        user_id=current_user.id,
        logger_name="app.api.v1.logs",
        message=(
            f"已临时开启后端 DEBUG 日志（持续 {body.duration_minutes} 分钟）"
            if body.enabled
            else "已手动关闭后端临时 DEBUG 日志"
        ),
        context={
            "debug_enabled": state.debug_enabled,
            "effective_level": state.effective_level,
            "duration_minutes": body.duration_minutes if body.enabled else 0,
        },
    )
    return DebugModeResponse(
        base_level=state.base_level,
        effective_level=state.effective_level,
        debug_enabled=state.debug_enabled,
        expires_at=state.expires_at,
        remaining_seconds=state.remaining_seconds,
    )


@router.get(
    "/download",
    operation_id="downloadSystemLogFile",
    dependencies=[Depends(_require_web_client)],
)
async def download_log_file(
    filename: str | None = Query(default=None, description="可选日志文件名，默认 api.jsonl"),
    _current_user: User = Depends(get_current_user),
) -> FileResponse:
    """安全下载宿主机 `/logs` 目录下的脱敏 JSONL 原始日志文件（防路径穿越）。"""
    resolved = resolve_safe_log_file(filename)
    if resolved is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "code": "LOG_FILE_NOT_FOUND",
                "message": "指定的日志文件不存在或文件名不合法",
                "details": {},
            },
        )
    return FileResponse(
        path=resolved,
        media_type="application/x-ndjson",
        filename=resolved.name,
    )
