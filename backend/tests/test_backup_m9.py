import gzip
import os
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from cryptography.exceptions import InvalidTag

from app.main import app
from app.services.backup import (
    build_s3_sigv4_headers,
    decrypt_backup_bytes,
    encrypt_backup_bytes,
    parse_pg_connection_env,
    prune_old_backups,
)
from scripts.restore_backup import restore_backup


def test_backup_aes_gcm_roundtrip_and_wrong_passphrase() -> None:
    raw_dump = b"PGDMP_TEST_BINARY_PAYLOAD_1234567890" * 50
    gz_payload = gzip.compress(raw_dump)
    encrypted = encrypt_backup_bytes(gz_payload, "super-secret-passphrase")

    assert encrypted.startswith(b"OLBK1")
    decrypted = decrypt_backup_bytes(encrypted, "super-secret-passphrase")
    assert gzip.decompress(decrypted) == raw_dump

    with pytest.raises(InvalidTag):
        decrypt_backup_bytes(encrypted, "wrong-passphrase")


def test_restore_script_dry_run_verifies_encrypted_and_plain(tmp_path: Path) -> None:
    raw_dump = b"PGDMP_RESTORE_CHECK_OK"
    gz_payload = gzip.compress(raw_dump)

    plain_file = tmp_path / "oneledger_20261216_033000.dump.gz"
    plain_file.write_bytes(gz_payload)
    assert restore_backup(plain_file, dry_run=True) == len(raw_dump)

    enc_file = tmp_path / "oneledger_20261216_033000.dump.gz.enc"
    enc_file.write_bytes(encrypt_backup_bytes(gz_payload, "my-pass"))
    assert restore_backup(enc_file, passphrase="my-pass", dry_run=True) == len(raw_dump)


def test_prune_old_backups_respects_retention_and_ignores_unrelated(tmp_path: Path) -> None:
    now = datetime(2026, 12, 16, 3, 30, tzinfo=UTC)
    old_file = tmp_path / "oneledger_20261101_033000.dump.gz.enc"
    recent_file = tmp_path / "oneledger_20261210_033000.dump.gz.enc"
    unrelated_file = tmp_path / "notes.txt"

    old_file.write_bytes(b"old")
    recent_file.write_bytes(b"recent")
    unrelated_file.write_bytes(b"keep")

    old_ts = (now - timedelta(days=45)).timestamp()
    recent_ts = (now - timedelta(days=6)).timestamp()
    os.utime(old_file, (old_ts, old_ts))
    os.utime(recent_file, (recent_ts, recent_ts))
    os.utime(unrelated_file, (old_ts, old_ts))

    pruned = prune_old_backups(tmp_path, retention_days=30, now_utc=now)
    assert pruned == 1
    assert not old_file.exists()
    assert recent_file.exists()
    assert unrelated_file.exists()


def test_parse_pg_connection_env_and_sigv4_headers() -> None:
    env = parse_pg_connection_env("postgresql+asyncpg://ol_user:ol_pass@db.local:5433/oneledger")
    assert env == {
        "PGHOST": "db.local",
        "PGPORT": "5433",
        "PGUSER": "ol_user",
        "PGPASSWORD": "ol_pass",
        "PGDATABASE": "oneledger",
    }

    headers = build_s3_sigv4_headers(
        method="PUT",
        url="https://account.r2.cloudflarestorage.com/my-bucket/oneledger/test.dump.gz.enc",
        payload=b"encrypted-bytes",
        access_key="AKIAEXAMPLE",
        secret_key="SECRETEXAMPLE",
        region="auto",
        amz_dt=datetime(2026, 12, 16, 3, 30, 0, tzinfo=UTC),
    )
    assert headers["x-amz-date"] == "20261216T033000Z"
    assert headers["Authorization"].startswith(
        "AWS4-HMAC-SHA256 Credential=AKIAEXAMPLE/20261216/auto/s3/aws4_request"
    )
    assert "Signature=" in headers["Authorization"]


def test_admin_backup_routes_registered() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/admin/backup/now" in paths
    assert "/api/v1/admin/backups" in paths
