"""将 OneLedger 备份文件（.dump.gz 或 .dump.gz.enc）解密校验并恢复至 PostgreSQL。

用法：
  PYTHONPATH=. uv run python scripts/restore_backup.py --file ../backups/oneledger_xxx.dump.gz.enc
  PYTHONPATH=. uv run python scripts/restore_backup.py --file <path> --dry-run
"""

import argparse
import gzip
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from app.core.config import get_settings
from app.services.backup import decrypt_backup_bytes, parse_pg_connection_env


def restore_backup(
    backup_file: Path,
    *,
    passphrase: str | None = None,
    database_url: str | None = None,
    dry_run: bool = False,
) -> int:
    if not backup_file.exists():
        raise FileNotFoundError(f"Backup file not found: {backup_file}")

    raw = backup_file.read_bytes()
    # 加密备份（.enc）需提供 --passphrase 或环境变量 BACKUP_ENCRYPTION_PASSPHRASE。
    if backup_file.name.endswith(".enc"):
        secret = (passphrase or get_settings().backup_encryption_passphrase or "").strip()
        if not secret:
            raise ValueError(
                "Encrypted backup requires --passphrase or BACKUP_ENCRYPTION_PASSPHRASE"
            )
        gz_data = decrypt_backup_bytes(raw, secret)
    else:
        gz_data = raw

    # dry-run 模式仅完成解密与 gzip 解压校验，不连接或写入目标数据库。
    dump_bytes = gzip.decompress(gz_data)
    if dry_run:
        print(f"[DRY-RUN OK] Verified backup integrity: {len(dump_bytes)} raw dump bytes")
        return len(dump_bytes)

    db_url = database_url or get_settings().database_url
    pg_env = os.environ.copy()
    pg_env.update(parse_pg_connection_env(db_url))

    # 写入自动清理的临时文件，调用 pg_restore --clean --if-exists 覆盖恢复目标库。
    with tempfile.NamedTemporaryFile(suffix=".dump", delete=True) as tmp:
        tmp.write(dump_bytes)
        tmp.flush()
        proc = subprocess.run(
            [
                "pg_restore",
                "--clean",
                "--if-exists",
                "--no-owner",
                "--no-privileges",
                "--dbname",
                pg_env.get("PGDATABASE", "oneledger"),
                tmp.name,
            ],
            env=pg_env,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"pg_restore failed (exit={proc.returncode}): {proc.stderr.strip()}")
    print(f"[RESTORED] Successfully restored {backup_file.name} ({len(dump_bytes)} bytes)")
    return len(dump_bytes)


def main() -> int:
    parser = argparse.ArgumentParser(description="Restore OneLedger PostgreSQL backup")
    parser.add_argument("--file", required=True, help="Path to .dump.gz or .dump.gz.enc file")
    parser.add_argument("--passphrase", default=None, help="Decryption passphrase for .enc backup")
    parser.add_argument("--database-url", default=None, help="Target DATABASE_URL override")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Only decrypt and decompress to verify backup integrity without touching DB",
    )
    args = parser.parse_args()
    restore_backup(
        Path(args.file),
        passphrase=args.passphrase,
        database_url=args.database_url,
        dry_run=args.dry_run,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
