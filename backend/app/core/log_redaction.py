"""日志敏感信息脱敏工具：统一打码密码、API Key、JWT、Cookie 与加密密钥。"""

from __future__ import annotations

import json
import re
from typing import Any
from urllib.parse import parse_qs

MAX_REDACT_STR_LEN = 4000

# 严禁输出到任何日志通道的敏感字段名片段（大小写不敏感）。
_SENSITIVE_KEY_TOKENS: tuple[str, ...] = (
    "password",
    "passwd",
    "passphrase",
    "api_key",
    "apikey",
    "api_secret",
    "apisecret",
    "totp_secret",
    "shortcut_token",
    "encryption_key",
    "jwt_secret",
    "refresh_token",
    "access_token",
    "authorization",
    "x-refresh-token",
    "cookie",
    "set-cookie",
    "secret_access_key",
    "private_key",
    "token_hash",
    "ai_config_enc",
)

# 匹配日志文本中的敏感凭据模式：Bearer/JWT、常见密钥参数及明文 key=value。
_BEARER_RE = re.compile(r"(?i)(Bearer\s+)[A-Za-z0-9\-._~+/]+=*")
_JWT_RE = re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b")
_KV_SECRET_RE = re.compile(
    r"(?i)(['\"]?(?:password|passwd|passphrase|api_key|api_secret|totp_secret|"
    r"shortcut_token|app_encryption_key|jwt_secret_key|refresh_token|access_token|"
    r"authorization|x-refresh-token|cookie)['\"]?\s*[:=]\s*['\"]?)([^'\",\s}\]]+)"
)
_OPENAI_KEY_RE = re.compile(r"\bsk-[A-Za-z0-9_-]{12,}\b")


def is_sensitive_key(key: str) -> bool:
    """判断字段名是否命中敏感凭据关键字。"""
    lowered = key.lower().strip()
    return any(token in lowered for token in _SENSITIVE_KEY_TOKENS)


def redact_text(raw: str | None) -> str:
    """对任意日志文本与堆栈执行敏感凭据脱敏。"""
    if not raw:
        return ""
    masked = _BEARER_RE.sub(r"\1***", raw)
    masked = _JWT_RE.sub("[REDACTED_JWT]", masked)
    masked = _OPENAI_KEY_RE.sub("sk-***", masked)
    masked = _KV_SECRET_RE.sub(r"\1***", masked)
    return masked


def redact_value(value: Any, *, depth: int = 0) -> Any:
    """递归清洗字典/列表/标量中的敏感字段值，保证可安全 JSON 序列化。"""
    if depth > 6:
        return "[TRUNCATED]"
    if value is None or isinstance(value, (bool, int, float)):
        return value
    if isinstance(value, str):
        cleaned = redact_text(value)
        return (
            cleaned
            if len(cleaned) <= MAX_REDACT_STR_LEN
            else cleaned[:MAX_REDACT_STR_LEN] + "..."
        )
    if isinstance(value, dict):
        result: dict[str, Any] = {}
        for k, v in list(value.items())[:80]:
            key_str = str(k)
            if is_sensitive_key(key_str):
                result[key_str] = "***"
            else:
                result[key_str] = redact_value(v, depth=depth + 1)
        return result
    if isinstance(value, (list, tuple, set)):
        return [redact_value(item, depth=depth + 1) for item in list(value)[:50]]
    return redact_text(str(value))


def parse_redacted_query_params(raw_qs: bytes) -> tuple[str, dict[str, Any]]:
    """解析并脱敏 URL 查询字符串为原始脱敏串与结构化键值字典。"""
    decoded = raw_qs.decode("latin-1", errors="ignore")
    if not decoded:
        return "", {}
    parsed_raw = parse_qs(decoded, keep_blank_values=True)
    flat: dict[str, Any] = {
        k: (v[0] if len(v) == 1 else v) for k, v in parsed_raw.items()
    }
    redacted_map = redact_value(flat)
    return redact_text(decoded)[:500], redacted_map if isinstance(redacted_map, dict) else {}


def is_text_like_content_type(content_type: str | None) -> bool:
    if not content_type:
        return False
    lowered = content_type.lower()
    return (
        "application/json" in lowered
        or "+json" in lowered
        or "application/x-www-form-urlencoded" in lowered
        or lowered.startswith("text/")
    )


def decode_redacted_body(
    raw: bytes,
    *,
    content_type: str | None,
    total_bytes: int,
    max_bytes: int,
) -> Any:
    """将捕获到的请求/响应字节安全解码并递归脱敏为可序列化对象。"""
    if not raw:
        return None
    ct = (content_type or "").lower()
    if "multipart/form-data" in ct:
        return {"_omitted": "multipart upload", "size_bytes": total_bytes}
    if not is_text_like_content_type(ct):
        return {"_omitted": f"binary payload ({ct or 'unknown'})", "size_bytes": total_bytes}

    text = raw.decode("utf-8", errors="replace")
    truncated = total_bytes > max_bytes
    if not truncated and ("json" in ct or text.lstrip().startswith(("{", "["))):
        try:
            return redact_value(json.loads(text))
        except Exception:
            pass
    if not truncated and "x-www-form-urlencoded" in ct:
        _, parsed_form = parse_redacted_query_params(raw)
        if parsed_form:
            return parsed_form

    cleaned = redact_text(text)
    if truncated:
        return f"{cleaned}\n... [truncated, total {total_bytes} bytes]"
    return cleaned
