"""运维管理接口：提供数据库即时加密备份触发与本地备份文件列表查询。"""

from datetime import UTC, datetime
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.db.models.user import User
from app.services.backup import BACKUP_PREFIX, run_database_backup
from app.services.system_logs import record_audit_event

router = APIRouter(tags=["admin"])


class BackupNowResponse(BaseModel):
    filename: str
    size_bytes: int
    encrypted: bool
    pruned_count: int
    remote_synced: bool
    remote_target: str | None = None
    remote_error: str | None = None
    created_at: datetime


class BackupFileItem(BaseModel):
    filename: str
    size_bytes: int
    encrypted: bool
    modified_at: datetime


# 立即触发一次 pg_dump 压缩加密备份（若容器缺少 pg_dump 返回 503）。
@router.post(
    "/admin/backup/now",
    response_model=BackupNowResponse,
    operation_id="runBackupNow",
)
async def trigger_backup_now(
    current_user: User = Depends(get_current_user),
) -> BackupNowResponse:
    try:
        res = await run_database_backup()
    except FileNotFoundError as exc:
        record_audit_event(
            category="backup",
            level="ERROR",
            user_id=current_user.id,
            logger_name="app.api.v1.admin",
            message="手动数据库备份失败：缺少 pg_dump 工具",
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail={
                "code": "PG_DUMP_NOT_FOUND",
                "message": "当前运行环境未安装 pg_dump 客户端工具",
                "details": {},
            },
        ) from exc
    except Exception as exc:
        record_audit_event(
            category="backup",
            level="ERROR",
            user_id=current_user.id,
            logger_name="app.api.v1.admin",
            message=f"手动数据库备份失败：{exc}",
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail={
                "code": "BACKUP_FAILED",
                "message": f"数据库备份执行失败: {exc}",
                "details": {},
            },
        ) from exc

    record_audit_event(
        category="backup",
        level="INFO",
        user_id=current_user.id,
        logger_name="app.api.v1.admin",
        message=f"手动数据库备份成功：{res.filename}",
        context={
            "filename": res.filename,
            "size_bytes": res.size_bytes,
            "encrypted": res.encrypted,
            "pruned_count": res.pruned_count,
            "remote_synced": res.remote_synced,
        },
    )
    return BackupNowResponse(
        filename=res.filename,
        size_bytes=res.size_bytes,
        encrypted=res.encrypted,
        pruned_count=res.pruned_count,
        remote_synced=res.remote_synced,
        remote_target=res.remote_target,
        remote_error=res.remote_error,
        created_at=res.created_at,
    )


# 按修改时间倒序扫描本地备份目录，仅列出符合前缀与后缀约定的有效备份文件。
@router.get(
    "/admin/backups",
    response_model=list[BackupFileItem],
    operation_id="listLocalBackups",
)
async def list_local_backups(
    _current_user: User = Depends(get_current_user),
) -> list[BackupFileItem]:
    backup_dir = Path(get_settings().backup_dir)
    if not backup_dir.exists():
        return []
    items: list[BackupFileItem] = []
    for entry in sorted(backup_dir.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
        if not entry.is_file() or not entry.name.startswith(BACKUP_PREFIX):
            continue
        if not (entry.name.endswith(".dump.gz") or entry.name.endswith(".dump.gz.enc")):
            continue
        stat = entry.stat()
        items.append(
            BackupFileItem(
                filename=entry.name,
                size_bytes=stat.st_size,
                encrypted=entry.name.endswith(".enc"),
                modified_at=datetime.fromtimestamp(stat.st_mtime, tz=UTC),
            )
        )
    return items
