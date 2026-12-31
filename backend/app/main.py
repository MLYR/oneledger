"""FastAPI 应用入口：装配统一日志、请求追踪、生命周期调度、CORS、统一异常处理与 /api/v1 路由。"""

import logging
import traceback as tb_module
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.middleware.gzip import GZipMiddleware
from starlette.types import Receive, Scope, Send

from app.api.v1.router import api_router
from app.core.config import get_settings
from app.core.logging import (
    configure_logging,
    redact_text,
    request_id_var,
    set_db_log_sink,
)
from app.core.middleware import RequestLoggingMiddleware
from app.jobs.scheduler import start_scheduler, stop_scheduler
from app.services.market.quote_scheduler import (
    cancel_background_tasks,
    schedule_background_sync,
)
from app.services.system_logs import (
    cancel_pending_log_tasks,
    schedule_system_log_write,
)

settings = get_settings()
# 在应用装载早期即初始化统一日志管线并绑定数据库异步转发钩子。
configure_logging()
set_db_log_sink(schedule_system_log_write)
logger = logging.getLogger("app.main")


# 启动时拉起定时调度器并触发一次非阻塞行情同步；退出时先取消后台任务再停调度器。
@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    logger.info(
        "OneLedger API starting (env=%s, version=%s)",
        settings.app_env,
        settings.app_version,
        extra={"skip_db": True},
    )
    start_scheduler()
    schedule_background_sync(startup=True)
    try:
        yield
    finally:
        cancel_background_tasks()
        stop_scheduler()
        cancel_pending_log_tasks()


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    openapi_url="/api/v1/openapi.json",
    docs_url="/api/v1/docs",
    lifespan=lifespan,
)

_GZIP_SKIP_PATHS = frozenset(
    {
        "/api/v1/app/releases/download",
        "/api/v1/admin/logs/download",
    }
)


class _SafeGZipMiddleware(GZipMiddleware):
    """安全 GZip 压缩中间件：压缩常规 JSON，绕过 APK/日志下载及带 Range 分片请求。"""

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http":
            path = str(scope.get("path") or "")
            headers = scope.get("headers") or ()
            has_range = any(k.lower() == b"range" for k, _ in headers)
            if path in _GZIP_SKIP_PATHS or has_range:
                await self.app(scope, receive, send)
                return
        await super().__call__(scope, receive, send)


# 中间件顺序（后注册在外层）：日志先采明文 JSON → 外层 GZip 压缩 → 最外层 CORS 响应头。
app.add_middleware(RequestLoggingMiddleware)
app.add_middleware(_SafeGZipMiddleware, minimum_size=500)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=[
        "X-Request-Id",
        "X-Release-Sha256",
        "Content-Disposition",
        "Accept-Ranges",
        "Content-Range",
        "ETag",
        "Content-Length",
    ],
)


def _current_request_id() -> str | None:
    return request_id_var.get()


def _error_headers(rid: str | None) -> dict[str, str]:
    return {"X-Request-Id": rid} if rid else {}


# 统一将 HTTPException 包装为 {"error": {code, message, details, request_id}} 结构；
# 若业务层已传入含 code 的字典则直接透传，避免重复嵌套。
@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException) -> JSONResponse:
    rid = _current_request_id()
    if isinstance(exc.detail, dict) and "code" in exc.detail:
        err_body = dict(exc.detail)
        err_body.setdefault("details", {})
        if rid:
            err_body["request_id"] = rid
        payload = {"error": err_body}
    else:
        payload = {
            "error": {
                "code": f"HTTP_{exc.status_code}",
                "message": str(exc.detail),
                "details": {},
                **({"request_id": rid} if rid else {}),
            }
        }
    if exc.status_code >= 500:
        err_msg = payload["error"]["message"]
        msg = f"HTTP {exc.status_code} on {request.method} {request.url.path}: {err_msg}"
        logger.error(msg, extra={"skip_db": True})
        schedule_system_log_write(
            {
                "level": "ERROR",
                "source": "backend",
                "category": "exception",
                "logger_name": "app.main",
                "request_id": rid,
                "message": msg,
                "context": {
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": exc.status_code,
                    "code": payload["error"].get("code"),
                },
            }
        )
    return JSONResponse(
        status_code=exc.status_code,
        content=payload,
        headers=_error_headers(rid),
    )


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(
    _request: Request, exc: RequestValidationError
) -> JSONResponse:
    """统一将 FastAPI 请求参数校验失败转换为标准错误格式并附带 `request_id`。"""
    rid = _current_request_id()
    errors = exc.errors()
    first_msg = errors[0].get("msg", "请求参数校验失败") if errors else "请求参数校验失败"
    payload = {
        "error": {
            "code": "VALIDATION_ERROR",
            "message": f"请求参数不合法：{first_msg}",
            "details": {"errors": errors[:10]},
            **({"request_id": rid} if rid else {}),
        }
    }
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        content=payload,
        headers=_error_headers(rid),
    )


@app.exception_handler(Exception)
async def unhandled_exception_handler(request: Request, exc: Exception) -> JSONResponse:
    """兜底捕获未处理 500 异常：完整脱敏堆栈落库并返回安全提示与 `request_id`。"""
    rid = _current_request_id()
    tb_text = redact_text(
        "".join(tb_module.format_exception(type(exc), exc, exc.__traceback__))
    )
    msg = f"Unhandled server error on {request.method} {request.url.path}: {exc}"
    logger.error(msg, exc_info=exc, extra={"skip_db": True})
    schedule_system_log_write(
        {
            "level": "ERROR",
            "source": "backend",
            "category": "exception",
            "logger_name": "app.main",
            "request_id": rid,
            "message": msg,
            "context": {
                "method": request.method,
                "path": request.url.path,
                "exception_type": type(exc).__name__,
            },
            "traceback": tb_text,
        }
    )
    payload = {
        "error": {
            "code": "INTERNAL_SERVER_ERROR",
            "message": "服务内部处理异常，请在系统日志中按请求编号排查详情",
            "details": {},
            **({"request_id": rid} if rid else {}),
        }
    }
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content=payload,
        headers=_error_headers(rid),
    )


app.include_router(api_router, prefix="/api/v1")
