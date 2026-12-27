"""数据库备份与远程归档服务：pg_dump + gzip + 可选 AES-256-GCM 加密与 S3/WebDAV 上传。"""

import asyncio
import gzip
import hashlib
import hmac
import logging
import os
import secrets
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from urllib.parse import quote, urlparse

import httpx
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

from app.core.config import Settings, get_settings

logger = logging.getLogger(__name__)

# 加密文件头结构：5B 魔数 "OLBK1" + 16B 随机盐 + 12B GCM Nonce + 密文与认证标签
BACKUP_MAGIC = b"OLBK1"
SALT_LEN = 16
NONCE_LEN = 12
PBKDF2_ITERATIONS = 200_000
BACKUP_PREFIX = "oneledger_"


@dataclass(slots=True)
class BackupResult:
    filename: str
    file_path: str
    size_bytes: int
    encrypted: bool
    pruned_count: int
    remote_synced: bool
    remote_target: str | None
    remote_error: str | None
    created_at: datetime


def _derive_aes_key(passphrase: str, salt: bytes) -> bytes:
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA256(),
        length=32,
        salt=salt,
        iterations=PBKDF2_ITERATIONS,
    )
    return kdf.derive(passphrase.encode("utf-8"))


def encrypt_backup_bytes(plaintext: bytes, passphrase: str) -> bytes:
    """使用 PBKDF2-HMAC-SHA256 派生密钥并以 AES-256-GCM 加密 gzip 备份字节流。"""
    salt = secrets.token_bytes(SALT_LEN)
    nonce = secrets.token_bytes(NONCE_LEN)
    key = _derive_aes_key(passphrase, salt)
    ciphertext = AESGCM(key).encrypt(nonce, plaintext, BACKUP_MAGIC)
    return BACKUP_MAGIC + salt + nonce + ciphertext


def decrypt_backup_bytes(blob: bytes, passphrase: str) -> bytes:
    """解密由 `encrypt_backup_bytes` 生成的密文载荷（校验魔数与 GCM 认证标签）。"""
    header_len = len(BACKUP_MAGIC) + SALT_LEN + NONCE_LEN
    if len(blob) <= header_len or not blob.startswith(BACKUP_MAGIC):
        raise ValueError("Invalid OneLedger encrypted backup format")
    salt = blob[len(BACKUP_MAGIC) : len(BACKUP_MAGIC) + SALT_LEN]
    nonce = blob[len(BACKUP_MAGIC) + SALT_LEN : header_len]
    ciphertext = blob[header_len:]
    key = _derive_aes_key(passphrase, salt)
    return AESGCM(key).decrypt(nonce, ciphertext, BACKUP_MAGIC)


def parse_pg_connection_env(database_url: str) -> dict[str, str]:
    """将 SQLAlchemy asyncpg 连接串转换为 pg_dump/pg_restore 可识别的 PG* 环境变量。"""
    cleaned = database_url.replace("postgresql+asyncpg://", "postgresql://", 1)
    parsed = urlparse(cleaned)
    env: dict[str, str] = {}
    if parsed.hostname:
        env["PGHOST"] = parsed.hostname
    if parsed.port:
        env["PGPORT"] = str(parsed.port)
    if parsed.username:
        env["PGUSER"] = parsed.username
    if parsed.password:
        env["PGPASSWORD"] = parsed.password
    db_name = parsed.path.lstrip("/")
    if db_name:
        env["PGDATABASE"] = db_name
    return env


def prune_old_backups(
    backup_dir: Path, retention_days: int, now_utc: datetime | None = None
) -> int:
    """清理本地 `oneledger_*.dump.gz*` 中超过 `retention_days` 保留期的历史备份文件。"""
    if retention_days <= 0 or not backup_dir.exists():
        return 0
    cutoff = (now_utc or datetime.now(UTC)) - timedelta(days=retention_days)
    cutoff_ts = cutoff.timestamp()
    removed = 0
    for entry in backup_dir.iterdir():
        if not entry.is_file():
            continue
        if not entry.name.startswith(BACKUP_PREFIX):
            continue
        if not (entry.name.endswith(".dump.gz") or entry.name.endswith(".dump.gz.enc")):
            continue
        if entry.stat().st_mtime < cutoff_ts:
            entry.unlink(missing_ok=True)
            removed += 1
    return removed


def build_s3_sigv4_headers(
    *,
    method: str,
    url: str,
    payload: bytes,
    access_key: str,
    secret_key: str,
    region: str = "auto",
    service: str = "s3",
    amz_dt: datetime | None = None,
) -> dict[str, str]:
    """构造用于 S3 / Cloudflare R2 PUT 上传的 AWS Signature Version 4 (SigV4) 签名头。"""
    now = (amz_dt or datetime.now(UTC)).astimezone(UTC)
    amz_date = now.strftime("%Y%m%dT%H%M%SZ")
    date_stamp = now.strftime("%Y%m%d")

    parsed = urlparse(url)
    host = parsed.netloc
    canonical_uri = quote(parsed.path or "/", safe="/-_.~")
    payload_hash = hashlib.sha256(payload).hexdigest()

    canonical_headers = (
        f"host:{host}\n"
        f"x-amz-content-sha256:{payload_hash}\n"
        f"x-amz-date:{amz_date}\n"
    )
    signed_headers = "host;x-amz-content-sha256;x-amz-date"
    canonical_request = "\n".join(
        [
            method.upper(),
            canonical_uri,
            parsed.query,
            canonical_headers,
            signed_headers,
            payload_hash,
        ]
    )

    credential_scope = f"{date_stamp}/{region}/{service}/aws4_request"
    string_to_sign = "\n".join(
        [
            "AWS4-HMAC-SHA256",
            amz_date,
            credential_scope,
            hashlib.sha256(canonical_request.encode("utf-8")).hexdigest(),
        ]
    )

    def _sign(key: bytes, msg: str) -> bytes:
        return hmac.new(key, msg.encode("utf-8"), hashlib.sha256).digest()

    k_date = _sign(f"AWS4{secret_key}".encode(), date_stamp)
    k_region = _sign(k_date, region)
    k_service = _sign(k_region, service)
    k_signing = _sign(k_service, "aws4_request")
    signature = hmac.new(k_signing, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()

    auth_header = (
        f"AWS4-HMAC-SHA256 Credential={access_key}/{credential_scope}, "
        f"SignedHeaders={signed_headers}, Signature={signature}"
    )
    return {
        "x-amz-date": amz_date,
        "x-amz-content-sha256": payload_hash,
        "Authorization": auth_header,
        "Content-Type": "application/octet-stream",
    }


async def upload_backup_remote(
    file_path: Path, payload: bytes, settings: Settings
) -> tuple[bool, str | None, str | None]:
    """将备份产物上传至配置的远程存储目标（S3 / Cloudflare R2 或 WebDAV）。"""
    if not settings.backup_remote_enabled:
        return False, None, None

    provider = (settings.backup_remote_provider or "s3").strip().lower()
    if provider == "webdav":
        if not settings.backup_webdav_url:
            return False, "webdav", "BACKUP_WEBDAV_URL 未配置"
        target_url = f"{settings.backup_webdav_url.rstrip('/')}/{file_path.name}"
        auth = (
            (settings.backup_webdav_username or "", settings.backup_webdav_password or "")
            if settings.backup_webdav_username
            else None
        )
        try:
            async with httpx.AsyncClient(timeout=60.0) as client:
                resp = await client.put(target_url, content=payload, auth=auth)
                resp.raise_for_status()
            return True, f"webdav:{file_path.name}", None
        except Exception as exc:
            logger.warning("WebDAV backup upload failed: %s", exc)
            return False, "webdav", str(exc)

    # 默认远程存储后端：S3 / Cloudflare R2
    if (
        not settings.backup_s3_bucket
        or not settings.backup_s3_access_key_id
        or not settings.backup_s3_secret_access_key
    ):
        return False, "s3", "S3/R2 备份参数未完整配置"

    prefix = (settings.backup_s3_prefix or "").strip("/")
    key = f"{prefix}/{file_path.name}" if prefix else file_path.name
    if settings.backup_s3_endpoint_url:
        base = settings.backup_s3_endpoint_url.rstrip("/")
        url = f"{base}/{settings.backup_s3_bucket}/{key}"
    else:
        region = settings.backup_s3_region or "us-east-1"
        url = f"https://{settings.backup_s3_bucket}.s3.{region}.amazonaws.com/{key}"

    headers = build_s3_sigv4_headers(
        method="PUT",
        url=url,
        payload=payload,
        access_key=settings.backup_s3_access_key_id,
        secret_key=settings.backup_s3_secret_access_key,
        region=settings.backup_s3_region or "auto",
    )
    try:
        async with httpx.AsyncClient(timeout=60.0) as client:
            resp = await client.put(url, content=payload, headers=headers)
            resp.raise_for_status()
        return True, f"s3://{settings.backup_s3_bucket}/{key}", None
    except Exception as exc:
        logger.warning("S3/R2 backup upload failed: %s", exc)
        return False, f"s3://{settings.backup_s3_bucket}/{key}", str(exc)


async def run_database_backup(settings: Settings | None = None) -> BackupResult:
    """执行 pg_dump --format=custom | gzip（可选 AES-256-GCM），滚动清理并同步远程存储。"""
    cfg = settings or get_settings()
    backup_dir = Path(cfg.backup_dir)
    backup_dir.mkdir(parents=True, exist_ok=True)

    now_utc = datetime.now(UTC)
    stamp = now_utc.strftime("%Y%m%d_%H%M%S")
    pg_env = os.environ.copy()
    pg_env.update(parse_pg_connection_env(cfg.database_url))

    proc = await asyncio.create_subprocess_exec(
        "pg_dump",
        "--format=custom",
        "--no-owner",
        "--no-privileges",
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
        env=pg_env,
    )
    stdout_bytes, stderr_bytes = await proc.communicate()
    if proc.returncode != 0:
        err_msg = stderr_bytes.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"pg_dump failed (exit={proc.returncode}): {err_msg}")

    gz_bytes = gzip.compress(stdout_bytes, compresslevel=6)
    passphrase = (cfg.backup_encryption_passphrase or "").strip()
    encrypted = bool(passphrase)
    if encrypted:
        final_bytes = encrypt_backup_bytes(gz_bytes, passphrase)
        filename = f"{BACKUP_PREFIX}{stamp}.dump.gz.enc"
    else:
        final_bytes = gz_bytes
        filename = f"{BACKUP_PREFIX}{stamp}.dump.gz"

    out_path = backup_dir / filename
    out_path.write_bytes(final_bytes)

    pruned = prune_old_backups(backup_dir, cfg.backup_retention_days, now_utc=now_utc)
    remote_synced, remote_target, remote_error = await upload_backup_remote(
        out_path, final_bytes, cfg
    )

    return BackupResult(
        filename=filename,
        file_path=str(out_path),
        size_bytes=len(final_bytes),
        encrypted=encrypted,
        pruned_count=pruned,
        remote_synced=remote_synced,
        remote_target=remote_target,
        remote_error=remote_error,
        created_at=now_utc,
    )
