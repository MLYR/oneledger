"""HTTP 全链路追踪与详尽访问日志 ASGI 中间件。

负责：
1. 生成或透传短 `X-Request-Id`（12 位 hex），通过 `contextvars` 贯穿本次请求的全部日志；
2. 每次请求响应头附带 `X-Request-Id`；
3. 将每一次 HTTP 请求的完整上下文（方法、路径、脱敏查询串、状态码、耗时、客户端、IP、UA、
   响应字节数与错误摘要）写入全量 JSONL 日志流；
4. 耗时超过 `LOG_SLOW_REQUEST_MS` 时记录慢请求告警入库；未捕获异常兜底留痕。
"""

from __future__ import annotations

import json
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
_LOG_VIEWER_PREFIX = "/api/v1/admin/logs"
_MAX_ERR_SNIPPET_BYTES = 2048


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


def _resolve_client_ip(scope: Scope) -> str | None:
    """优先从反向代理头提取真实客户端 IP，缺失时回退 ASGI client 地址。"""
    xff = _extract_header(scope, b"x-forwarded-for")
    if xff:
        first = xff.split(",")[0].strip()
        if first:
            return first[:64]
    real_ip = _extract_header(scope, b"x-real-ip")
    if real_ip:
        return real_ip[:64]
    client = scope.get("client")
    if isinstance(client, (tuple, list)) and client:
        return str(client[0])[:64]
    return None


def _extract_error_meta(raw_bytes: bytes) -> tuple[str | None, str | None]:
    """从 4xx/5xx JSON 响应体中提取标准业务错误码与脱敏错误说明。"""
    if not raw_bytes:
        return None, None
    try:
        parsed = json.loads(raw_bytes.decode("utf-8", errors="ignore"))
    except Exception:
        return None, None
    if isinstance(parsed, dict):
        err = parsed.get("error")
        if isinstance(err, dict):
            code = str(err.get("code") or "") or None
            msg = redact_text(str(err.get("message") or ""))[:240] or None
            return code, msg
    return None, None


class RequestLoggingMiddleware:
    """纯 ASGI 追踪与详尽访问日志中间件，避免 BaseHTTPMiddleware 流式响应开销。"""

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
        client_ip = _resolve_client_ip(scope)
        user_agent = (_extract_header(scope, b"user-agent") or "")[:160] or None

        rid_token = request_id_var.set(request_id)
        client_token = client_type_var.set(client_type)

        method = str(scope.get("method") or "GET").upper()
        path = str(scope.get("path") or "/")
        raw_qs = scope.get("query_string") or b""
        query_str = redact_text(raw_qs.decode("latin-1", errors="ignore"))[:500]
        started = time.perf_counter()
        status_code = 500
        response_bytes = 0
        err_chunks = bytearray()
        unhandled_exc: BaseException | None = None

        async def send_wrapper(message: Message) -> None:
            nonlocal status_code, response_bytes
            if message["type"] == "http.response.start":
                status_code = int(message.get("status", 500))
                headers = list(message.get("headers") or ())
                has_rid = any(k.lower() == b"x-request-id" for k, _ in headers)
                if not has_rid:
                    headers.append((b"x-request-id", request_id.encode("ascii")))
                message["headers"] = headers
            elif message["type"] == "http.response.body":
                body = message.get("body") or b""
                response_bytes += len(body)
                if status_code >= 400 and len(err_chunks) < _MAX_ERR_SNIPPET_BYTES and body:
                    remaining = _MAX_ERR_SNIPPET_BYTES - len(err_chunks)
                    err_chunks.extend(body[:remaining])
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
            is_health = path == _HEALTH_PATH
            is_log_viewer = (
                method == "GET"
                and (path == _LOG_VIEWER_PREFIX or path == f"{_LOG_VIEWER_PREFIX}/summary")
            )

            ctx: dict[str, Any] = {
                "method": method,
                "path": path,
                "status_code": status_code,
                "duration_ms": duration_ms,
                "response_bytes": response_bytes,
                "client_type": client_type,
            }
            if query_str:
                ctx["query"] = query_str
            if client_ip:
                ctx["client_ip"] = client_ip
            if user_agent:
                ctx["user_agent"] = user_agent
            if is_health:
                ctx["is_health"] = True
            if is_log_viewer:
                ctx["is_log_viewer"] = True

            err_code, err_msg = _extract_error_meta(bytes(err_chunks))
            if err_code:
                ctx["error_code"] = err_code
            if err_msg:
                ctx["error_message"] = err_msg

            full_target = f"{path}?{query_str}" if query_str else path
            extra_base = {
                "skip_db": True,
                "log_source": "backend",
                "log_category": "http",
                "log_context": ctx,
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
                msg = (
                    f"Unhandled exception on {method} {full_target} "
                    f"({duration_ms}ms): {unhandled_exc}"
                )
                logger.error(
                    msg,
                    extra={**extra_base, "log_category": "exception"},
                )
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
            else:
                err_suffix = f" · {err_code}: {err_msg}" if err_code and err_msg else ""
                summary_msg = (
                    f"{method} {full_target} -> {status_code} "
                    f"({duration_ms}ms, {response_bytes}B) [{client_type}]{err_suffix}"
                )
                if status_code >= 500:
                    logger.error(summary_msg, extra=extra_base)
                elif is_slow:
                    slow_msg = f"慢请求 {summary_msg}"
                    logger.warning(slow_msg, extra=extra_base)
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
                    logger.warning(summary_msg, extra=extra_base)
                else:
                    # 全部常规请求（含健康探针与所有 2xx/3xx）统一记录进全量 JSONL 日志流。
                    logger.info(summary_msg, extra=extra_base)

            request_id_var.reset(rid_token)
            client_type_var.reset(client_token)
