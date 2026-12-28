"""全量 JSONL 日志文件读取与筛选引擎：支撑日志页直查每一次 HTTP 请求与全部级别日志。"""

from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from app.core.config import get_settings
from app.core.logging import LOG_FILE_BASENAME, infer_source_and_category
from app.services.system_logs import VALID_CATEGORIES, VALID_LEVELS, VALID_SOURCES

# 单次全量查询最多扫描最近 2 份轮转文件（api.jsonl + api.jsonl.1），确保毫秒级响应。
_MAX_FILES_TO_SCAN = 2
_MAX_LINES_PER_FILE = 8000


@dataclass(slots=True)
class FileLogRecord:
    """从宿主机 `api.jsonl*` 解析得到的单条标准化日志项（与 `SystemLogItem` 字段对齐）。"""

    id: str
    created_at: datetime
    level: str
    source: str
    category: str
    logger_name: str
    request_id: str | None
    message: str
    context: dict[str, Any]
    traceback: str | None


def _parse_iso_ts(raw: Any) -> datetime:
    if isinstance(raw, str) and raw.strip():
        try:
            dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
            return dt.astimezone(UTC) if dt.tzinfo else dt.replace(tzinfo=UTC)
        except ValueError:
            pass
    return datetime.now(UTC)


def _iter_recent_log_files(log_dir: Path) -> list[Path]:
    """按最新到较旧顺序返回待扫描日志文件列表：`api.jsonl`、`api.jsonl.1`..."""
    if not log_dir.exists() or not log_dir.is_dir():
        return []
    ordered: list[Path] = []
    active = log_dir / LOG_FILE_BASENAME
    if active.is_file() and not active.is_symlink():
        ordered.append(active)
    for idx in range(1, _MAX_FILES_TO_SCAN):
        rotated = log_dir / f"{LOG_FILE_BASENAME}.{idx}"
        if rotated.is_file() and not rotated.is_symlink():
            ordered.append(rotated)
    return ordered


def _parse_jsonl_line(filename: str, line_no: int, raw_line: str) -> FileLogRecord | None:
    text = raw_line.strip()
    if not text:
        return None
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return None
    if not isinstance(data, dict):
        return None

    logger_name = str(data.get("logger") or data.get("logger_name") or "")[:128]
    inferred_src, inferred_cat = infer_source_and_category(logger_name)
    raw_src = str(data.get("source") or inferred_src).lower()
    raw_cat = str(data.get("category") or inferred_cat).lower()
    raw_level = str(data.get("level") or "INFO").upper()

    ctx_raw = data.get("context")
    ctx: dict[str, Any] = dict(ctx_raw) if isinstance(ctx_raw, dict) else {}
    if data.get("client_type") and "client_type" not in ctx:
        ctx["client_type"] = str(data["client_type"])

    rid_val = data.get("request_id")
    rid = str(rid_val).strip()[:64] if rid_val else None
    tb_val = data.get("traceback")
    tb = str(tb_val) if tb_val else None

    return FileLogRecord(
        id=f"file:{filename}:{line_no}",
        created_at=_parse_iso_ts(data.get("ts") or data.get("created_at")),
        level=raw_level if raw_level in VALID_LEVELS else "INFO",
        source=raw_src if raw_src in VALID_SOURCES else inferred_src,
        category=raw_cat if raw_cat in VALID_CATEGORIES else inferred_cat,
        logger_name=logger_name,
        request_id=rid,
        message=str(data.get("message") or ""),
        context=ctx,
        traceback=tb,
    )


def _matches_filters(
    rec: FileLogRecord,
    *,
    allowed_levels: set[str] | None,
    norm_source: str | None,
    norm_category: str | None,
    rid_filter: str | None,
    keyword_lower: str | None,
    start_at: datetime | None,
    end_at: datetime | None,
    include_health: bool,
    include_log_queries: bool,
) -> bool:
    if not include_health and rec.context.get("is_health") is True:
        return False
    if not include_log_queries and rec.context.get("is_log_viewer") is True:
        return False
    if allowed_levels and rec.level not in allowed_levels:
        return False
    if norm_source and rec.source != norm_source:
        return False
    if norm_category and rec.category != norm_category:
        return False
    if rid_filter:
        if not rec.request_id or rid_filter not in rec.request_id.lower():
            return False
    if start_at is not None and rec.created_at < start_at:
        return False
    if end_at is not None and rec.created_at > end_at:
        return False
    if keyword_lower:
        haystack_parts = [
            rec.message.lower(),
            rec.logger_name.lower(),
            (rec.request_id or "").lower(),
            (rec.traceback or "").lower(),
        ]
        if rec.context:
            haystack_parts.append(json.dumps(rec.context, ensure_ascii=False).lower())
        if not any(keyword_lower in part for part in haystack_parts):
            return False
    return True


def query_file_system_logs(
    *,
    log_dir: Path | None = None,
    level: str | None = None,
    source: str | None = None,
    category: str | None = None,
    request_id: str | None = None,
    q: str | None = None,
    start_at: datetime | None = None,
    end_at: datetime | None = None,
    include_health: bool = False,
    include_log_queries: bool = False,
    page: int = 1,
    page_size: int = 50,
) -> tuple[list[FileLogRecord], int]:
    """倒序扫描宿主机 `api.jsonl*` 全量日志流，按多维条件筛选并分页返回。"""
    directory = log_dir or Path(get_settings().log_dir)
    files = _iter_recent_log_files(directory)
    if not files:
        return [], 0

    allowed_levels: set[str] | None = None
    if level:
        parsed = {lv.strip().upper() for lv in level.split(",") if lv.strip()}
        valid = parsed & VALID_LEVELS
        if valid:
            allowed_levels = valid

    raw_src = source.strip().lower() if source else ""
    norm_source = raw_src if raw_src in VALID_SOURCES else None
    raw_cat = category.strip().lower() if category else ""
    norm_category = raw_cat if raw_cat in VALID_CATEGORIES else None
    rid_filter = request_id.strip().lower() if request_id and request_id.strip() else None
    keyword_lower = q.strip().lower() if q and q.strip() else None

    matched: list[FileLogRecord] = []
    for path in files:
        try:
            raw_lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue
        start_idx = max(0, len(raw_lines) - _MAX_LINES_PER_FILE)
        # 倒序遍历使最新日志排在最前。
        for line_no in range(len(raw_lines), start_idx, -1):
            rec = _parse_jsonl_line(path.name, line_no, raw_lines[line_no - 1])
            if rec is None:
                continue
            if _matches_filters(
                rec,
                allowed_levels=allowed_levels,
                norm_source=norm_source,
                norm_category=norm_category,
                rid_filter=rid_filter,
                keyword_lower=keyword_lower,
                start_at=start_at,
                end_at=end_at,
                include_health=include_health,
                include_log_queries=include_log_queries,
            ):
                matched.append(rec)

    total = len(matched)
    offset = max(0, (page - 1) * page_size)
    return matched[offset : offset + page_size], total
