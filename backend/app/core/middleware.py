"""HTTP 全链路追踪与详尽访问日志 ASGI 中间件。

负责：
1. 生成或透传 12 位 `X-Request-Id` 贯穿整条请求链路并回传响应头；
2. 旁路采集脱敏后的 Query 参数、安全请求头、Request Body（<=8KB）与 Response Body（<=16KB）；
3. 联动 `sql_trace` 收集本次请求内执行的全部 SQL 语句、脱敏绑定参数与逐条耗时；
4. 全量落盘 `/logs/api.jsonl`，慢请求（>=LOG_SLOW_REQUEST_MS）与未捕获 500 额外入库 `system_logs`。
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
from app.core.log_redaction import (
    decode_redacted_body,
    is_text_like_content_type,
    parse_redacted_query_params,
    redact_text,
)
from app.core.logging import (
    client_type_var,
    refresh_debug_mode_expiry,
    request_id_var,
)
from app.core.sql_trace import begin_sql_trace, end_sql_trace
from app.services.system_logs import schedule_system_log_write

logger = logging.getLogger("app.http")

_SAFE_REQUEST_ID_RE = re.compile(r"^[A-Za-z0-9._-]{4,64}$")
_HEALTH_PATH = "/api/v1/health"
_LOG_VIEWER_PREFIX = "/api/v1/admin/logs"

_MAX_CAPTURE_REQ_BYTES = 8 * 1024
_MAX_CAPTURE_RESP_BYTES = 16 * 1024
_SAFE_HEADER_ALLOWLIST = frozenset(
    {
        "content-type",
        "accept",
        "origin",
        "referer",
        "user-agent",
        "x-client-type",
        "idempotency-key",
        "x-request-id",
    }
)


def _extract_header(scope: Scope, target_name: bytes) -> str | None:
    """从 ASGI headers 字节对中大小写不敏感地提取请求头。"""
    for raw_k, raw_v in scope.get("headers") or ():
        if raw_k.lower() == target_name:
            try:
                return raw_v.decode("latin-1").strip()
            except Exception:
                return None
    return None


def _collect_safe_headers(scope: Scope) -> dict[str, str]:
    """仅提取安全白名单请求头，绝不采集 Authorization / Cookie / Refresh Token。"""
    result: dict[str, str] = {}
    for raw_k, raw_v in scope.get("headers") or ():
        try:
            key = raw_k.decode("latin-1").lower()
            if key not in _SAFE_HEADER_ALLOWLIST:
                continue
            val = redact_text(raw_v.decode("latin-1").strip())[:240]
            if val:
                result[key] = val
        except Exception:
            continue
    return result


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


def _extract_error_meta(parsed_resp: Any) -> tuple[str | None, str | None]:
    if isinstance(parsed_resp, dict):
        err = parsed_resp.get("error")
        if isinstance(err, dict):
            code = str(err.get("code") or "") or None
            msg = str(err.get("message") or "")[:240] or None
            return code, msg
    return None, None


def _should_omit_response_body(path: str) -> bool:
    """跳过日志查询、下载与 APK 流式下载响应体，避免日志套娃与大体积二进制占用。"""
    return (
        path == _LOG_VIEWER_PREFIX
        or path == f"{_LOG_VIEWER_PREFIX}/summary"
        or path == f"{_LOG_VIEWER_PREFIX}/download"
        or path == "/api/v1/app/releases/download"
    )


class RequestLoggingMiddleware:
    """纯 ASGI 追踪与详尽请求/响应/SQL 采集中间件。"""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        refresh_debug_mode_expiry()

        request_id = _resolve_request_id(scope)
        raw_client = (_extract_header(scope, b"x-client-type") or "web").lower()
        client_type = "mobile" if raw_client == "mobile" else "web"
        client_ip = _resolve_client_ip(scope)
        req_content_type = _extract_header(scope, b"content-type")
        safe_headers = _collect_safe_headers(scope)
        user_agent = safe_headers.get("user-agent")

        rid_token = request_id_var.set(request_id)
        client_token = client_type_var.set(client_type)
        sql_token = begin_sql_trace()

        method = str(scope.get("method") or "GET").upper()
        path = str(scope.get("path") or "/")
        query_str, query_params = parse_redacted_query_params(scope.get("query_string") or b"")
        started = time.perf_counter()

        status_code = 500
        resp_content_type: str | None = None
        req_bytes = 0
        resp_bytes = 0
        req_chunks = bytearray()
        resp_chunks = bytearray()
        omit_resp_body = _should_omit_response_body(path)
        capture_req = is_text_like_content_type(req_content_type)
        unhandled_exc: BaseException | None = None

        async def receive_wrapper() -> Message:
            nonlocal req_bytes
            message = await receive()
            if message["type"] == "http.request":
                body = message.get("body") or b""
                if body:
                    req_bytes += len(body)
                    if capture_req and len(req_chunks) < _MAX_CAPTURE_REQ_BYTES:
                        remain = _MAX_CAPTURE_REQ_BYTES - len(req_chunks)
                        req_chunks.extend(body[:remain])
            return message

        async def send_wrapper(message: Message) -> None:
            nonlocal status_code, resp_bytes, resp_content_type
            if message["type"] == "http.response.start":
                status_code = int(message.get("status", 500))
                headers = list(message.get("headers") or ())
                has_rid = False
                for raw_k, raw_v in headers:
                    lk = raw_k.lower()
                    if lk == b"x-request-id":
                        has_rid = True
                    elif lk == b"content-type":
                        resp_content_type = raw_v.decode("latin-1", errors="ignore")
                if not has_rid:
                    headers.append((b"x-request-id", request_id.encode("ascii")))
                message["headers"] = headers
            elif message["type"] == "http.response.body":
                body = message.get("body") or b""
                if body:
                    resp_bytes += len(body)
                    if (
                        not omit_resp_body
                        and is_text_like_content_type(resp_content_type)
                        and len(resp_chunks) < _MAX_CAPTURE_RESP_BYTES
                    ):
                        remain = _MAX_CAPTURE_RESP_BYTES - len(resp_chunks)
                        resp_chunks.extend(body[:remain])
            await send(message)

        try:
            await self.app(scope, receive_wrapper, send_wrapper)
        except BaseException as exc:
            unhandled_exc = exc
            raise
        finally:
            duration_ms = round((time.perf_counter() - started) * 1000, 1)
            sql_queries = end_sql_trace(sql_token)
            sql_count = len(sql_queries)
            sql_total_ms = round(
                sum(float(q.get("duration_ms") or 0.0) for q in sql_queries), 2
            )

            settings = get_settings()
            slow_threshold = max(100, int(settings.log_slow_request_ms))
            is_slow = duration_ms >= slow_threshold
            is_health = path == _HEALTH_PATH
            is_log_viewer = method == "GET" and (
                path == _LOG_VIEWER_PREFIX or path == f"{_LOG_VIEWER_PREFIX}/summary"
            )

            req_payload = (
                decode_redacted_body(
                    bytes(req_chunks),
                    content_type=req_content_type,
                    total_bytes=req_bytes,
                    max_bytes=_MAX_CAPTURE_REQ_BYTES,
                )
                if req_bytes > 0
                else None
            )
            resp_payload = (
                "[日志或文件下载响应体已省略]"
                if omit_resp_body
                else decode_redacted_body(
                    bytes(resp_chunks),
                    content_type=resp_content_type,
                    total_bytes=resp_bytes,
                    max_bytes=_MAX_CAPTURE_RESP_BYTES,
                )
                if resp_bytes > 0
                else None
            )

            ctx: dict[str, Any] = {
                "method": method,
                "path": path,
                "status_code": status_code,
                "duration_ms": duration_ms,
                "request_bytes": req_bytes,
                "response_bytes": resp_bytes,
                "client_type": client_type,
                "sql_count": sql_count,
                "sql_total_ms": sql_total_ms,
            }
            if query_str:
                ctx["query"] = query_str
            if query_params:
                ctx["query_params"] = query_params
            if safe_headers:
                ctx["request_headers"] = safe_headers
            if req_payload is not None:
                ctx["request_body"] = req_payload
            if resp_payload is not None:
                ctx["response_body"] = resp_payload
            if sql_queries:
                ctx["sql_queries"] = sql_queries
            if client_ip:
                ctx["client_ip"] = client_ip
            if user_agent:
                ctx["user_agent"] = user_agent
            if is_health:
                ctx["is_health"] = True
            if is_log_viewer:
                ctx["is_log_viewer"] = True

            err_code, err_msg = _extract_error_meta(resp_payload)
            if err_code:
                ctx["error_code"] = err_code
            if err_msg:
                ctx["error_message"] = err_msg

            full_target = f"{path}?{query_str}" if query_str else path
            sql_brief = f" · {sql_count} SQL {sql_total_ms}ms" if sql_count > 0 else ""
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
                    f"({duration_ms}ms{sql_brief}): {unhandled_exc}"
                )
                logger.error(msg, extra={**extra_base, "log_category": "exception"})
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
                    f"({duration_ms}ms{sql_brief}, {resp_bytes}B) [{client_type}]{err_suffix}"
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
                    logger.info(summary_msg, extra=extra_base)

            request_id_var.reset(rid_token)
            client_type_var.reset(client_token)
