"""移动端安装包发布与自托管应用内更新接口。"""

import json
import re
from datetime import datetime
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.db.models.user import User

router = APIRouter(tags=["app_releases"])

_SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")
_MANIFEST_FILE = "latest.json"
_APK_MEDIA_TYPE = "application/vnd.android.package-archive"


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


@router.get(
    "/app/releases/download",
    operation_id="downloadLatestMobileRelease",
    responses={
        200: {
            "content": {_APK_MEDIA_TYPE: {}},
            "description": "最新 Android APK 安装包文件流",
        }
    },
)
async def download_latest_mobile_release(
    platform: str = Query(default="android", pattern="^android$"),
    _current_user: User = Depends(get_current_user),
) -> FileResponse:
    """流式下载当前平台最新已发布的 Android APK 安装包。"""
    info, apk_path = _resolve_latest_release(platform)
    return FileResponse(
        path=apk_path,
        media_type=_APK_MEDIA_TYPE,
        filename=info.file_name,
        headers={
            "X-Release-Sha256": info.sha256,
            "Cache-Control": "no-store",
        },
    )
