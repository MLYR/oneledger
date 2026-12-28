"""请求级 SQL 执行追踪器：基于 SQLAlchemy 引擎事件与 contextvars 采集单次请求全部 SQL。"""

from __future__ import annotations

import re
import time
from contextvars import ContextVar, Token
from typing import Any

from sqlalchemy import event
from sqlalchemy.engine import Engine

from app.core.log_redaction import redact_text, redact_value

# 当前 HTTP 请求内已采集的 SQL 记录列表；非 HTTP 请求上下文时为 None（零开销）。
_request_sql_var: ContextVar[list[dict[str, Any]] | None] = ContextVar(
    "oneledger_request_sql_queries",
    default=None,
)

_MAX_SQL_PER_REQUEST = 100
_MAX_SQL_CHARS = 2000
_WHITESPACE_RE = re.compile(r"\s+")
_installed_engines: set[int] = set()


def begin_sql_trace() -> Token[list[dict[str, Any]] | None]:
    """在 HTTP 请求入口开启本请求的 SQL 采集缓冲。"""
    return _request_sql_var.set([])


def end_sql_trace(token: Token[list[dict[str, Any]] | None]) -> list[dict[str, Any]]:
    """结束本请求 SQL 采集并返回收集到的脱敏 SQL 列表。"""
    collected = _request_sql_var.get() or []
    _request_sql_var.reset(token)
    return collected


def _compact_sql(statement: str) -> str:
    cleaned = _WHITESPACE_RE.sub(" ", (statement or "").strip())
    cleaned = redact_text(cleaned)
    if len(cleaned) > _MAX_SQL_CHARS:
        return cleaned[:_MAX_SQL_CHARS] + " ...[truncated]"
    return cleaned


_SENSITIVE_SQL_COLUMN_TOKENS: tuple[str, ...] = (
    "password",
    "totp_secret",
    "api_key",
    "api_secret",
    "token_hash",
    "shortcut_token",
    "ai_config_enc",
)


def _format_params(
    statement: str,
    parameters: Any,
    context: Any,
    executemany: bool,
) -> Any:
    """优先提取 SQLAlchemy 具名参数字典并按敏感键名脱敏；回退位置参数时对敏感语句整体打码。"""
    compiled = getattr(context, "compiled_parameters", None) if context is not None else None
    if isinstance(compiled, list) and compiled:
        if len(compiled) == 1 and isinstance(compiled[0], dict):
            return redact_value(compiled[0])
        sample = [redact_value(item) for item in compiled[:3]]
        return (
            {"batch_size": len(compiled), "sample": sample}
            if len(compiled) > 3
            else sample
        )

    if parameters is None:
        return None
    lowered_sql = (statement or "").lower()
    if any(tok in lowered_sql for tok in _SENSITIVE_SQL_COLUMN_TOKENS):
        return "[REDACTED_SENSITIVE_SQL_PARAMS]"
    if executemany and isinstance(parameters, (list, tuple)):
        sample = [redact_value(item) for item in parameters[:3]]
        if len(parameters) > 3:
            return {"batch_size": len(parameters), "sample": sample}
        return sample
    return redact_value(parameters)


def _should_skip_sql(statement: str) -> bool:
    """跳过对 `system_logs` 日志表自身的查询/写入，防止日志查看产生自指噪音。"""
    lowered = (statement or "").lower()
    return "from system_logs" in lowered or "into system_logs" in lowered


def install_sql_trace_listeners(sync_engine: Engine) -> None:
    """幂等挂载 SQLAlchemy 底层事件监听，采集单次 HTTP 请求执行的 SQL 与耗时。"""
    engine_key = id(sync_engine)
    if engine_key in _installed_engines:
        return
    _installed_engines.add(engine_key)

    @event.listens_for(sync_engine, "before_cursor_execute")
    def _before_cursor_execute(
        _conn: Any,
        _cursor: Any,
        _statement: str,
        _parameters: Any,
        context: Any,
        _executemany: bool,
    ) -> None:
        if _request_sql_var.get() is None:
            return
        try:
            if context is not None:
                context._ol_sql_start = time.perf_counter()
        except Exception:
            pass

    @event.listens_for(sync_engine, "after_cursor_execute")
    def _after_cursor_execute(
        _conn: Any,
        cursor: Any,
        statement: str,
        parameters: Any,
        context: Any,
        executemany: bool,
    ) -> None:
        bucket = _request_sql_var.get()
        if bucket is None or len(bucket) >= _MAX_SQL_PER_REQUEST:
            return
        try:
            if _should_skip_sql(statement):
                return
            start = getattr(context, "_ol_sql_start", None) if context is not None else None
            duration_ms = round((time.perf_counter() - start) * 1000, 2) if start else 0.0
            rowcount = getattr(cursor, "rowcount", None)
            entry: dict[str, Any] = {
                "index": len(bucket) + 1,
                "sql": _compact_sql(statement),
                "duration_ms": duration_ms,
            }
            formatted_params = _format_params(statement, parameters, context, executemany)
            if formatted_params is not None and formatted_params != () and formatted_params != {}:
                entry["params"] = formatted_params
            if isinstance(rowcount, int) and rowcount >= 0:
                entry["rowcount"] = rowcount
            if executemany:
                entry["executemany"] = True
            bucket.append(entry)
        except Exception:
            # 绝不因追踪逻辑影响正常 SQL 执行与事务提交。
            pass

    @event.listens_for(sync_engine, "handle_error")
    def _handle_sql_error(exception_context: Any) -> None:
        bucket = _request_sql_var.get()
        if bucket is None or len(bucket) >= _MAX_SQL_PER_REQUEST:
            return
        try:
            statement = getattr(exception_context, "statement", "") or ""
            if not statement or _should_skip_sql(statement):
                return
            exec_ctx = getattr(exception_context, "execution_context", None)
            start = getattr(exec_ctx, "_ol_sql_start", None) if exec_ctx is not None else None
            duration_ms = round((time.perf_counter() - start) * 1000, 2) if start else 0.0
            orig_exc = getattr(exception_context, "original_exception", None)
            bucket.append(
                {
                    "index": len(bucket) + 1,
                    "sql": _compact_sql(statement),
                    "params": _format_params(
                        statement,
                        getattr(exception_context, "parameters", None),
                        exec_ctx,
                        bool(getattr(exception_context, "executemany", False)),
                    ),
                    "duration_ms": duration_ms,
                    "error": (
                        redact_text(str(orig_exc))[:500]
                        if orig_exc
                        else "SQL execution error"
                    ),
                }
            )
        except Exception:
            pass
