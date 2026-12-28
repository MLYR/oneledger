"""移动端安装包发布与自托管应用内更新接口（支持 HTTP Range 断点续传与 ETag 校验）。"""

import json
import re
from collections.abc import AsyncIterator
from datetime import datetime
from pathlib import Path

import anyio
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import Response, StreamingResponse
from pydantic import BaseModel, Field

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.db.models.user import User

router = APIRouter(tags=["app_releases"])

_SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")
_BYTE_RANGE_RE = re.compile(r"^bytes=(\d*)-(\d*)$", re.IGNORECASE)
_MANIFEST_FILE = "latest.json"
_APK_MEDIA_TYPE = "application/vnd.android.package-archive"
# 512 KiB 流式读取分块，降低大文件下载时的线程池上下文切换开销。
_STREAM_CHUNK_SIZE = 512 * 1024


class MobileReleaseInfo(BaseModel):
    """服务端最新移动端安装包元信息。"""

    platform: str = Field(default="android")
    version_name: str
    version_code: int = Field(ge=1)
    file_name: str
    file_size: int = Field(ge=0)
    sha256: str
    changelog: str = ""
    force_update: bool = False
    published_at: datetime
    download_path: str = "/app/releases/download"


def _release_not_found(message: str = "服务端暂未发布移动端安装包") -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail={
            "code": "RELEASE_NOT_FOUND",
            "message": message,
            "details": {},
        },
    )


def _resolve_latest_release(platform: str) -> tuple[MobileReleaseInfo, Path]:
    """读取并严格校验发布目录中的 latest.json 与 APK 文件路径。"""
    if platform != "android":
        raise _release_not_found("当前平台暂不支持自托管更新包")

    releases_dir = Path(get_settings().mobile_releases_dir).resolve()
    manifest_path = releases_dir / _MANIFEST_FILE
    if not manifest_path.is_file():
        raise _release_not_found()

    try:
        raw_data = json.loads(manifest_path.read_text(encoding="utf-8"))
        info = MobileReleaseInfo.model_validate(raw_data)
    except Exception as exc:
        raise _release_not_found("服务端更新清单格式无效") from exc

    if info.platform != platform:
        raise _release_not_found()

    # 严格拦截路径穿越与非 APK 文件名。
    file_name = info.file_name
    if (
        not file_name
        or file_name != Path(file_name).name
        or "/" in file_name
        or "\\" in file_name
        or ".." in file_name
        or not file_name.lower().endswith(".apk")
    ):
        raise _release_not_found("服务端安装包文件名无效")

    if not _SHA256_RE.fullmatch(info.sha256):
        raise _release_not_found("服务端安装包校验摘要无效")

    apk_path = (releases_dir / file_name).resolve()
    if apk_path.parent != releases_dir or not apk_path.is_file():
        raise _release_not_found("服务端安装包文件不存在")

    resolved_info = info.model_copy(
        update={
            "sha256": info.sha256.lower(),
            "file_size": apk_path.stat().st_size,
            "download_path": "/app/releases/download",
        }
    )
    return resolved_info, apk_path


class _RangeNotSatisfiableError(Exception):
    """客户端请求的字节区间越界或语法非法。"""


def _build_etag(sha256: str) -> str:
    """构造强 ETag（以 APK 的小写 SHA-256 摘要作为版本标识）。"""
    return f'"{sha256}"'


def _build_download_headers(
    info: MobileReleaseInfo,
    *,
    content_length: int,
    content_range: str | None = None,
) -> dict[str, str]:
    """统一构造 APK 下载/探测响应头（兼容 HTTP Range 与客户端版本一致性校验）。"""
    headers = {
        "Accept-Ranges": "bytes",
        "ETag": _build_etag(info.sha256),
        "X-Release-Sha256": info.sha256,
        "Cache-Control": "no-store",
        "Content-Disposition": f'attachment; filename="{info.file_name}"',
        "Content-Length": str(content_length),
    }
    if content_range is not None:
        headers["Content-Range"] = content_range
    return headers


def _if_range_matches(if_range: str | None, etag: str) -> bool:
    """校验 If-Range 请求头是否与当前安装包强 ETag 一致；未传时视为匹配。"""
    if if_range is None or not if_range.strip():
        return True
    return if_range.strip() == etag


def _parse_byte_range(range_header: str, file_size: int) -> tuple[int, int] | None:
    """解析 RFC 9110 单区间 bytes Range 头。

    - 多区间或非 bytes 单位返回 None，按规范回退 200 全量下载；
    - 语法非法、空文件或区间越界/倒置抛出 `_RangeNotSatisfiableError`，返回 416。
    """
    value = range_header.strip()
    if "," in value or not value.lower().startswith("bytes="):
        return None
    match = _BYTE_RANGE_RE.fullmatch(value)
    if match is None:
        raise _RangeNotSatisfiableError()
    start_str, end_str = match.groups()
    if not start_str and not end_str:
        raise _RangeNotSatisfiableError()
    if file_size <= 0:
        raise _RangeNotSatisfiableError()

    if not start_str:
        # 后缀区间：bytes=-<suffix>
        suffix = int(end_str)
        if suffix <= 0:
            raise _RangeNotSatisfiableError()
        start = max(file_size - suffix, 0)
        end = file_size - 1
        return start, end

    start = int(start_str)
    if start >= file_size:
        raise _RangeNotSatisfiableError()

    if not end_str:
        # 开放区间：bytes=<start>-
        return start, file_size - 1

    end = int(end_str)
    if end < start:
        raise _RangeNotSatisfiableError()
    return start, min(end, file_size - 1)


async def _iter_file_range(
    path: Path,
    start: int,
    end: int,
    chunk_size: int = _STREAM_CHUNK_SIZE,
) -> AsyncIterator[bytes]:
    """按闭区间 [start, end] 在线程池中大块异步流式读取文件，并在断开时可靠关闭句柄。"""
    remaining = end - start + 1
    fp = await anyio.to_thread.run_sync(path.open, "rb")
    try:
        if start > 0:
            await anyio.to_thread.run_sync(fp.seek, start)
        while remaining > 0:
            read_size = min(chunk_size, remaining)
            chunk = await anyio.to_thread.run_sync(fp.read, read_size)
            if not chunk:
                break
            remaining -= len(chunk)
            yield chunk
    finally:
        await anyio.to_thread.run_sync(fp.close)


@router.get(
    "/app/releases/latest",
    response_model=MobileReleaseInfo,
    operation_id="getLatestMobileRelease",
)
async def get_latest_mobile_release(
    platform: str = Query(default="android", pattern="^android$"),
    _current_user: User = Depends(get_current_user),
) -> MobileReleaseInfo:
    """获取当前平台最新已发布的移动端版本元信息。"""
    info, _ = _resolve_latest_release(platform)
    return info


@router.head(
    "/app/releases/download",
    operation_id="headLatestMobileRelease",
    responses={
        200: {
            "description": "返回最新 APK 的大小、强 ETag、SHA-256 与 Range 支持能力",
        }
    },
)
async def head_latest_mobile_release(
    platform: str = Query(default="android", pattern="^android$"),
    _current_user: User = Depends(get_current_user),
) -> Response:
    """探测最新已发布 Android APK 的元信息与断点续传能力（空响应体）。"""
    info, _ = _resolve_latest_release(platform)
    return Response(
        status_code=status.HTTP_200_OK,
        media_type=_APK_MEDIA_TYPE,
        headers=_build_download_headers(info, content_length=info.file_size),
    )


@router.get(
    "/app/releases/download",
    operation_id="downloadLatestMobileRelease",
    responses={
        200: {
            "content": {_APK_MEDIA_TYPE: {}},
            "description": "最新 Android APK 安装包全量文件流",
        },
        206: {
            "content": {_APK_MEDIA_TYPE: {}},
            "description": "最新 Android APK 安装包分片断点续传文件流",
        },
        416: {
            "description": "请求的字节区间越界或语法非法",
        },
    },
)
async def download_latest_mobile_release(
    request: Request,
    platform: str = Query(default="android", pattern="^android$"),
    _current_user: User = Depends(get_current_user),
) -> Response:
    """流式下载当前平台最新已发布的 Android APK（支持 Range / If-Range / ETag 断点续传）。"""
    info, apk_path = _resolve_latest_release(platform)
    file_size = info.file_size
    etag = _build_etag(info.sha256)
    range_header = request.headers.get("range")
    if_range = request.headers.get("if-range")

    # 仅在客户端传了 Range 且 If-Range 与当前版本 ETag 一致时返回 206 分片，防止跨版本拼接损坏。
    if range_header and _if_range_matches(if_range, etag):
        try:
            byte_range = _parse_byte_range(range_header, file_size)
        except _RangeNotSatisfiableError:
            return Response(
                status_code=status.HTTP_416_RANGE_NOT_SATISFIABLE,
                headers={
                    "Accept-Ranges": "bytes",
                    "ETag": etag,
                    "X-Release-Sha256": info.sha256,
                    "Cache-Control": "no-store",
                    "Content-Range": f"bytes */{file_size}",
                },
            )
        if byte_range is not None:
            start, end = byte_range
            chunk_len = end - start + 1
            return StreamingResponse(
                _iter_file_range(apk_path, start, end),
                status_code=status.HTTP_206_PARTIAL_CONTENT,
                media_type=_APK_MEDIA_TYPE,
                headers=_build_download_headers(
                    info,
                    content_length=chunk_len,
                    content_range=f"bytes {start}-{end}/{file_size}",
                ),
            )

    return StreamingResponse(
        _iter_file_range(apk_path, 0, file_size - 1) if file_size > 0 else _empty_stream(),
        status_code=status.HTTP_200_OK,
        media_type=_APK_MEDIA_TYPE,
        headers=_build_download_headers(info, content_length=file_size),
    )


async def _empty_stream() -> AsyncIterator[bytes]:
    """零字节文件兜底空流。"""
    if False:  # pragma: no cover
        yield b""
