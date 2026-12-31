"""移动端自托管发版与更新接口回归测试。"""

import hashlib
import json
from datetime import UTC, datetime
from pathlib import Path
from types import SimpleNamespace

from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.main import app

_DUMMY_USER = SimpleNamespace(id="00000000-0000-0000-0000-000000000001", email="u@example.com")


def _write_manifest(
    releases_dir: Path,
    *,
    file_name: str,
    sha256: str,
    file_size: int = 0,
    version_name: str = "0.2.0",
    version_code: int = 3,
) -> None:
    payload = {
        "platform": "android",
        "version_name": version_name,
        "version_code": version_code,
        "file_name": file_name,
        "file_size": file_size,
        "sha256": sha256,
        "changelog": "新增应用内检查更新",
        "force_update": False,
        "published_at": datetime(2026, 12, 27, 16, 0, tzinfo=UTC).isoformat(),
    }
    (releases_dir / "latest.json").write_text(json.dumps(payload), encoding="utf-8")


def test_app_release_routes_registered() -> None:
    paths = set(app.openapi()["paths"].keys())
    assert "/api/v1/app/releases/latest" in paths
    assert "/api/v1/app/releases/download" in paths


def test_app_release_requires_auth() -> None:
    app.dependency_overrides.pop(get_current_user, None)
    client = TestClient(app)
    assert client.get("/api/v1/app/releases/latest").status_code == 401
    assert client.get("/api/v1/app/releases/download").status_code == 401


def test_app_release_empty_dir_returns_404(monkeypatch, tmp_path: Path) -> None:
    monkeypatch.setenv("MOBILE_RELEASES_DIR", str(tmp_path))
    get_settings.cache_clear()
    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    try:
        client = TestClient(app)
        resp = client.get("/api/v1/app/releases/latest?platform=android")
        assert resp.status_code == 404
        assert resp.json()["error"]["code"] == "RELEASE_NOT_FOUND"
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        get_settings.cache_clear()


def test_app_release_manifest_and_download_stream(monkeypatch, tmp_path: Path) -> None:
    apk_bytes = b"PK\x03\x04dummy-oneledger-apk-payload" * 10
    digest = hashlib.sha256(apk_bytes).hexdigest()
    apk_name = "oneledger-android-0.2.0+3.apk"
    (tmp_path / apk_name).write_bytes(apk_bytes)
    _write_manifest(tmp_path, file_name=apk_name, sha256=digest.upper(), file_size=1)

    monkeypatch.setenv("MOBILE_RELEASES_DIR", str(tmp_path))
    get_settings.cache_clear()
    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    try:
        client = TestClient(app)
        latest = client.get("/api/v1/app/releases/latest?platform=android")
        assert latest.status_code == 200
        body = latest.json()
        assert body["version_name"] == "0.2.0"
        assert body["version_code"] == 3
        assert body["file_size"] == len(apk_bytes)
        assert body["sha256"] == digest
        assert body["download_path"] == "/app/releases/download"

        dl = client.get("/api/v1/app/releases/download?platform=android")
        assert dl.status_code == 200
        assert dl.headers["content-type"] == "application/vnd.android.package-archive"
        assert dl.headers["x-release-sha256"] == digest
        assert dl.headers["accept-ranges"] == "bytes"
        assert dl.headers["etag"] == f'"{digest}"'
        assert dl.headers["content-length"] == str(len(apk_bytes))
        assert f'filename="{apk_name}"' in dl.headers["content-disposition"]
        assert dl.content == apk_bytes

        head = client.head("/api/v1/app/releases/download?platform=android")
        assert head.status_code == 200
        assert head.content == b""
        assert head.headers["content-length"] == str(len(apk_bytes))
        assert head.headers["etag"] == f'"{digest}"'
        assert head.headers["accept-ranges"] == "bytes"
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        get_settings.cache_clear()


def test_app_release_range_resume_and_if_range(monkeypatch, tmp_path: Path) -> None:
    apk_bytes = bytes(range(256)) + b"oneledger-range-tail"
    total = len(apk_bytes)
    digest = hashlib.sha256(apk_bytes).hexdigest()
    etag = f'"{digest}"'
    apk_name = "oneledger-android-0.2.1+4.apk"
    (tmp_path / apk_name).write_bytes(apk_bytes)
    _write_manifest(tmp_path, file_name=apk_name, sha256=digest, file_size=total)

    monkeypatch.setenv("MOBILE_RELEASES_DIR", str(tmp_path))
    get_settings.cache_clear()
    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    try:
        client = TestClient(app)

        # 首段切片 + 开放尾段切片拼接应严格等于完整 APK。
        p1 = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": "bytes=0-99"},
        )
        assert p1.status_code == 206
        assert p1.headers["content-range"] == f"bytes 0-99/{total}"
        assert p1.headers["content-length"] == "100"
        assert p1.headers["accept-ranges"] == "bytes"
        assert p1.headers["etag"] == etag
        assert p1.content == apk_bytes[:100]

        p2 = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": "bytes=100-", "If-Range": etag},
        )
        assert p2.status_code == 206
        assert p2.headers["content-range"] == f"bytes 100-{total - 1}/{total}"
        assert p2.content == apk_bytes[100:]
        assert p1.content + p2.content == apk_bytes

        # 后缀区间请求：bytes=-10
        tail = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": "bytes=-10"},
        )
        assert tail.status_code == 206
        assert tail.headers["content-range"] == f"bytes {total - 10}-{total - 1}/{total}"
        assert tail.content == apk_bytes[-10:]

        # If-Range 不匹配（服务端已发布新版本）须回退 200 全量下载，防止拼接损坏包。
        mismatch = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": "bytes=100-", "If-Range": f'"{"0" * 64}"'},
        )
        assert mismatch.status_code == 200
        assert "content-range" not in mismatch.headers
        assert mismatch.content == apk_bytes

        # 越界与倒置区间必须返回 416 并声明文件总长。
        oob = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": f"bytes={total + 10}-"},
        )
        assert oob.status_code == 416
        assert oob.headers["content-range"] == f"bytes */{total}"

        inverted = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Range": "bytes=50-10"},
        )
        assert inverted.status_code == 416
        assert inverted.headers["content-range"] == f"bytes */{total}"
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        get_settings.cache_clear()


def test_app_release_blocks_path_traversal_and_non_apk(monkeypatch, tmp_path: Path) -> None:
    secret_file = tmp_path.parent / "evil.apk"
    secret_file.write_bytes(b"should-not-leak")
    sub_dir = tmp_path / "sub"
    sub_dir.mkdir()
    (sub_dir / "nested.apk").write_bytes(b"nested")
    (tmp_path / "notes.txt").write_bytes(b"text")
    fake_sha = "a" * 64

    monkeypatch.setenv("MOBILE_RELEASES_DIR", str(tmp_path))
    get_settings.cache_clear()
    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    try:
        client = TestClient(app)
        for bad_name in ("../evil.apk", "sub/nested.apk", "notes.txt"):
            _write_manifest(tmp_path, file_name=bad_name, sha256=fake_sha)
            assert client.get("/api/v1/app/releases/latest").status_code == 404
            assert client.get("/api/v1/app/releases/download").status_code == 404
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        get_settings.cache_clear()
        if secret_file.exists():
            secret_file.unlink()


def test_safe_gzip_compresses_json_and_skips_apk_download(monkeypatch, tmp_path: Path) -> None:
    apk_bytes = b"PK\x03\x04" + (b"0123456789abcdef" * 128)
    apk_path = tmp_path / "oneledger-android-0.1.99+99.apk"
    apk_path.write_bytes(apk_bytes)
    sha256 = hashlib.sha256(apk_bytes).hexdigest()
    _write_manifest(tmp_path, file_name=apk_path.name, sha256=sha256, file_size=len(apk_bytes))

    monkeypatch.setenv("MOBILE_RELEASES_DIR", str(tmp_path))
    get_settings.cache_clear()
    app.dependency_overrides[get_current_user] = lambda: _DUMMY_USER
    try:
        client = TestClient(app)
        spec_resp = client.get(
            "/api/v1/openapi.json",
            headers={"Accept-Encoding": "gzip"},
        )
        assert spec_resp.status_code == 200
        assert spec_resp.headers.get("content-encoding") == "gzip"

        full_dl = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Accept-Encoding": "gzip"},
        )
        assert full_dl.status_code == 200
        assert "content-encoding" not in full_dl.headers
        assert full_dl.content == apk_bytes

        range_dl = client.get(
            "/api/v1/app/releases/download?platform=android",
            headers={"Accept-Encoding": "gzip", "Range": "bytes=0-63"},
        )
        assert range_dl.status_code == 206
        assert "content-encoding" not in range_dl.headers
        assert range_dl.content == apk_bytes[:64]
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        get_settings.cache_clear()
