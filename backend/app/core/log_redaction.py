"""日志敏感信息脱敏工具：统一打码密码、API Key、JWT、Cookie 与加密密钥。"""

from __future__ import annotations

import re
from typing import Any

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
