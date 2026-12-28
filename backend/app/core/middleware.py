"""HTTP 全链路追踪与访问日志 ASGI 中间件。

负责：
1. 生成或透传短 `X-Request-Id`（12 位 hex），通过 `contextvars` 贯穿本次请求的全部日志；
2. 每次请求响应头附带 `X-Request-Id`；
3. 记录精简结构化访问日志到 stdout/JSONL（静默过滤正常 200 `/api/v1/health` 探针）；
4. 耗时超过 `LOG_SLOW_REQUEST_MS` 时记录慢请求告警入库；未捕获异常兜底留痕。
"""

from __future__ import annotations

import logging
import re
import time
import traceback as tb_module
import uuid
from typing import Any

from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.core.config import get_settings
from app.core.logging import (
    client_type_var,
    redact_text,
    refresh_debug_mode_expiry,
    request_id_var,
)
from app.services.system_logs import schedule_system_log_write

logger = logging.getLogger("app.http")

_SAFE_REQUEST_ID_RE = re.compile(r"^[A-Za-z0-9._-]{4,64}$")
_HEALTH_PATH = "/api/v1/health"


def _extract_header(scope: Scope, target_name: bytes) -> str | None:
    """从 ASGI headers 字节对中大小写不敏感地提取请求头。"""
    for raw_k, raw_v in scope.get("headers") or ():
        if raw_k.lower() == target_name:
            try:
                return raw_v.decode("latin-1").strip()
            except Exception:
                return None
    return None


def _resolve_request_id(scope: Scope) -> str:
    """优先复用合法的客户端 `X-Request-Id`，否则生成 12 位随机短 ID。"""
    incoming = _extract_header(scope, b"x-request-id")
    if incoming and _SAFE_REQUEST_ID_RE.match(incoming):
        return incoming
    return uuid.uuid4().hex[:12]


class RequestLoggingMiddleware:
    """纯 ASGI 追踪与访问日志中间件，避免 BaseHTTPMiddleware 流式响应开销。"""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        # 惰性检查在线临时 DEBUG 过期，避免无人看管时长期滞留 DEBUG 级别。
        refresh_debug_mode_expiry()

        request_id = _resolve_request_id(scope)
        raw_client = (_extract_header(scope, b"x-client-type") or "web").lower()
        client_type = "mobile" if raw_client == "mobile" else "web"

        rid_token = request_id_var.set(request_id)
        client_token = client_type_var.set(client_type)

        method = str(scope.get("method") or "GET").upper()
        path = str(scope.get("path") or "/")
        started = time.perf_counter()
        status_code = 500
        unhandled_exc: BaseException | None = None

        async def send_wrapper(message: Message) -> None:
            nonlocal status_code
            if message["type"] == "http.response.start":
                status_code = int(message.get("status", 500))
                headers = list(message.get("headers") or ())
                has_rid = any(k.lower() == b"x-request-id" for k, _ in headers)
                if not has_rid:
                    headers.append((b"x-request-id", request_id.encode("ascii")))
                message["headers"] = headers
            await send(message)

        try:
            await self.app(scope, receive, send_wrapper)
        except BaseException as exc:
            unhandled_exc = exc
            raise
        finally:
            duration_ms = round((time.perf_counter() - started) * 1000, 1)
            settings = get_settings()
            slow_threshold = max(100, int(settings.log_slow_request_ms))
            is_slow = duration_ms >= slow_threshold
            is_health_ok = path == _HEALTH_PATH and status_code < 400 and not is_slow

            ctx: dict[str, Any] = {
                "method": method,
                "path": path,
                "status_code": status_code,
                "duration_ms": duration_ms,
                "client_type": client_type,
            }

            if unhandled_exc is not None:
                tb_text = redact_text(
                    "".join(
                        tb_module.format_exception(
                            type(unhandled_exc),
                            unhandled_exc,
                            unhandled_exc.__traceback__,
                        )
                    )
                )
                msg = f"Unhandled exception on {method} {path} ({duration_ms}ms): {unhandled_exc}"
                logger.error(msg, extra={"skip_db": True, "log_context": ctx})
                schedule_system_log_write(
                    {
                        "level": "ERROR",
                        "source": "backend",
                        "category": "exception",
                        "logger_name": "app.http",
                        "request_id": request_id,
                        "message": msg,
                        "context": ctx,
                        "traceback": tb_text,
                    }
                )
            elif not is_health_ok:
                summary_msg = f"{method} {path} -> {status_code} ({duration_ms}ms) [{client_type}]"
                if status_code >= 500:
                    logger.error(summary_msg, extra={"skip_db": True, "log_context": ctx})
                elif is_slow:
                    slow_msg = f"Slow request: {summary_msg}"
                    logger.warning(slow_msg, extra={"skip_db": True, "log_context": ctx})
                    schedule_system_log_write(
                        {
                            "level": "WARNING",
                            "source": "backend",
                            "category": "http",
                            "logger_name": "app.http",
                            "request_id": request_id,
                            "message": slow_msg,
                            "context": ctx,
                        }
                    )
                elif status_code >= 400:
                    logger.info(summary_msg, extra={"skip_db": True, "log_context": ctx})
                else:
                    logger.info(summary_msg, extra={"skip_db": True, "log_context": ctx})

            request_id_var.reset(rid_token)
            client_type_var.reset(client_token)
