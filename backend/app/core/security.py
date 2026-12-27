"""安全原语：Argon2id 密码哈希、AES-GCM 加密、JWT 签发校验及 TOTP 动态码工具。"""

import base64
import hashlib
import os
import secrets
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
import pyotp
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from app.core.config import get_settings

# 使用 argon2-cffi 默认配置（Argon2id）哈希与校验用户登录密码。
_password_hasher = PasswordHasher()


def hash_password(password: str) -> str:
    return _password_hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return _password_hasher.verify(password_hash, password)
    except VerifyMismatchError:
        return False


def sha256_hex(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


# 生成带前缀的不可预测不透明令牌（用于 refresh_token 与 shortcut_token）。
def generate_opaque_token(prefix: str = "ol_") -> str:
    return f"{prefix}{secrets.token_urlsafe(32)}"


# 将 APP_ENCRYPTION_KEY 经 SHA-256 派生为固定 32 字节 AES-256-GCM 密钥。
def _get_aes_key() -> bytes:
    raw = get_settings().app_encryption_key.encode("utf-8")
    return hashlib.sha256(raw).digest()


# 随机生成 12 字节 nonce，将 nonce 与 AES-GCM 密文拼接后做 URL-safe Base64 编码。
def encrypt_secret(plaintext: str) -> str:
    aesgcm = AESGCM(_get_aes_key())
    nonce = os.urandom(12)
    ciphertext = aesgcm.encrypt(nonce, plaintext.encode("utf-8"), None)
    return base64.urlsafe_b64encode(nonce + ciphertext).decode("ascii")


def decrypt_secret(token: str) -> str:
    data = base64.urlsafe_b64decode(token.encode("ascii"))
    nonce, ciphertext = data[:12], data[12:]
    aesgcm = AESGCM(_get_aes_key())
    return aesgcm.decrypt(nonce, ciphertext, None).decode("utf-8")


# 脱敏展示密钥：过短全部掩码，否则仅保留前 3 位与后 4 位。
def mask_secret(plaintext: str | None) -> str | None:
    if not plaintext:
        return None
    if len(plaintext) <= 8:
        return "****"
    return f"{plaintext[:3]}****{plaintext[-4:]}"


# 签发短期 HS256 访问令牌（type=access），返回 (token, 有效秒数)。
def create_access_token(user_id: str) -> tuple[str, int]:
    settings = get_settings()
    expires_seconds = settings.jwt_access_token_expire_minutes * 60
    now = datetime.now(UTC)
    payload: dict[str, Any] = {
        "sub": user_id,
        "type": "access",
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=expires_seconds)).timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm="HS256")
    return token, expires_seconds


# 签发 5 分钟有效的二次验证待完成令牌（type=totp_pending），不可当作访问令牌使用。
def create_totp_pending_token(user_id: str) -> str:
    settings = get_settings()
    now = datetime.now(UTC)
    payload: dict[str, Any] = {
        "sub": user_id,
        "type": "totp_pending",
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=5)).timestamp()),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm="HS256")


# 签发空闲免验证信任 Cookie 令牌（type=totp_trust），有效期由用户设置决定。
def create_totp_trust_token(user_id: str, expire_minutes: int) -> str:
    settings = get_settings()
    now = datetime.now(UTC)
    payload: dict[str, Any] = {
        "sub": user_id,
        "type": "totp_trust",
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=expire_minutes)).timestamp()),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm="HS256")


# 校验 HS256 签名并严格匹配 payload.type，防止不同用途的 JWT 互相混用。
def decode_token(token: str, expected_type: str) -> str | None:
    settings = get_settings()
    try:
        payload = jwt.decode(token, settings.jwt_secret_key, algorithms=["HS256"])
    except jwt.PyJWTError:
        return None
    if payload.get("type") != expected_type:
        return None
    sub = payload.get("sub")
    return str(sub) if sub else None


def generate_totp_secret() -> str:
    return pyotp.random_base32()


def build_totp_uri(secret: str, email: str) -> str:
    return pyotp.TOTP(secret).provisioning_uri(name=email, issuer_name="OneLedger")


# 校验 6 位数字动态码，valid_window=1 容忍前后各 30 秒的客户端时钟偏差。
def verify_totp_code(secret: str, code: str) -> bool:
    cleaned = code.strip().replace(" ", "")
    if not cleaned.isdigit() or len(cleaned) != 6:
        return False
    return pyotp.TOTP(secret).verify(cleaned, valid_window=1)
