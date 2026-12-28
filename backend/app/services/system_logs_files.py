"""全量 JSONL 日志文件读取与筛选引擎：按应用分仓（api/web/mobile/scheduler）直查。"""

from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from app.core.config import get_settings
from app.core.logging import APP_LOG_FILES, infer_source_and_category
from app.services.system_logs import VALID_CATEGORIES, VALID_LEVELS, VALID_SOURCES

# 单应用最多扫描最近 2 份轮转文件，保障全量分页检索毫秒级响应。
_MAX_FILES_PER_APP = 2
_MAX_LINES_PER_FILE = 8000
_VALID_METHODS = frozenset({"GET", "POST", "PUT", "PATCH", "DELETE"})
_VALID_STATUS_GROUPS = frozenset({"2xx", "4xx", "5xx", "slow"})
_VALID_CLIENT_TYPES = frozenset({"web", "mobile"})


@dataclass(slots=True)
class FileLogRecord:
    """从宿主机 `*.jsonl*` 解析得到的标准化日志项（与 `SystemLogItem` 字段对齐）。"""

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


def _iter_app_log_files(log_dir: Path, source_filter: str | None) -> list[Path]:
    """按应用来源定位待扫描物理文件：单应用直读分仓，全部应用合并扫描。"""
    if not log_dir.exists() or not log_dir.is_dir():
        return []
    basenames = (
        [APP_LOG_FILES[source_filter]]
        if source_filter and source_filter in APP_LOG_FILES
        else list(APP_LOG_FILES.values())
    )
    ordered: list[Path] = []
    for base in basenames:
        active = log_dir / base
        if active.is_file() and not active.is_symlink():
            ordered.append(active)
        for idx in range(1, _MAX_FILES_PER_APP):
            rotated = log_dir / f"{base}.{idx}"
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


def _matches_http_filters(
    rec: FileLogRecord,
    *,
    norm_method: str | None,
    norm_status_group: str | None,
    norm_client_type: str | None,
    has_sql: bool | None,
    slow_threshold_ms: int,
) -> bool:
    if norm_method:
        rec_method = str(rec.context.get("method") or "").upper()
        if rec_method != norm_method:
            return False
    if norm_client_type:
        rec_ct = str(rec.context.get("client_type") or "").lower()
        if rec_ct != norm_client_type:
            return False
    if norm_status_group:
        status_val = rec.context.get("status_code")
        dur_val = rec.context.get("duration_ms")
        if norm_status_group == "slow":
            if not isinstance(dur_val, (int, float)) or dur_val < slow_threshold_ms:
                return False
        elif not isinstance(status_val, int):
            return False
        elif norm_status_group == "2xx" and not (200 <= status_val < 300):
            return False
        elif norm_status_group == "4xx" and not (400 <= status_val < 500):
            return False
        elif norm_status_group == "5xx" and status_val < 500:
            return False
    if has_sql is True:
        sql_cnt = rec.context.get("sql_count")
        if not isinstance(sql_cnt, int) or sql_cnt <= 0:
            return False
    return True


def _matches_filters(
    rec: FileLogRecord,
    *,
    allowed_levels: set[str] | None,
    norm_source: str | None,
    norm_category: str | None,
    norm_method: str | None,
    norm_status_group: str | None,
    norm_client_type: str | None,
    has_sql: bool | None,
    slow_threshold_ms: int,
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
    if not _matches_http_filters(
        rec,
        norm_method=norm_method,
        norm_status_group=norm_status_group,
        norm_client_type=norm_client_type,
        has_sql=has_sql,
        slow_threshold_ms=slow_threshold_ms,
    ):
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
    method: str | None = None,
    status_group: str | None = None,
    client_type: str | None = None,
    has_sql: bool | None = None,
    request_id: str | None = None,
    q: str | None = None,
    start_at: datetime | None = None,
    end_at: datetime | None = None,
    include_health: bool = False,
    include_log_queries: bool = False,
    page: int = 1,
    page_size: int = 50,
) -> tuple[list[FileLogRecord], int]:
    """倒序扫描指定应用或全量 `*.jsonl*` 日志流，按多维条件筛选并分页返回。"""
    settings = get_settings()
    directory = log_dir or Path(settings.log_dir)
    raw_src = source.strip().lower() if source else ""
    norm_source = raw_src if raw_src in VALID_SOURCES else None
    files = _iter_app_log_files(directory, norm_source)
    if not files:
        return [], 0

    allowed_levels: set[str] | None = None
    if level:
        parsed = {lv.strip().upper() for lv in level.split(",") if lv.strip()}
        valid = parsed & VALID_LEVELS
        if valid:
            allowed_levels = valid

    raw_cat = category.strip().lower() if category else ""
    norm_category = raw_cat if raw_cat in VALID_CATEGORIES else None
    raw_method = method.strip().upper() if method else ""
    norm_method = raw_method if raw_method in _VALID_METHODS else None
    raw_sg = status_group.strip().lower() if status_group else ""
    norm_status_group = raw_sg if raw_sg in _VALID_STATUS_GROUPS else None
    raw_ct = client_type.strip().lower() if client_type else ""
    norm_client_type = raw_ct if raw_ct in _VALID_CLIENT_TYPES else None
    rid_filter = request_id.strip().lower() if request_id and request_id.strip() else None
    keyword_lower = q.strip().lower() if q and q.strip() else None
    slow_ms = max(100, int(settings.log_slow_request_ms))

    matched: list[FileLogRecord] = []
    for path in files:
        try:
            raw_lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
            continue
        start_idx = max(0, len(raw_lines) - _MAX_LINES_PER_FILE)
        for line_no in range(len(raw_lines), start_idx, -1):
            rec = _parse_jsonl_line(path.name, line_no, raw_lines[line_no - 1])
            if rec is None:
                continue
            if _matches_filters(
                rec,
                allowed_levels=allowed_levels,
                norm_source=norm_source,
                norm_category=norm_category,
                norm_method=norm_method,
                norm_status_group=norm_status_group,
                norm_client_type=norm_client_type,
                has_sql=has_sql,
                slow_threshold_ms=slow_ms,
                rid_filter=rid_filter,
                keyword_lower=keyword_lower,
                start_at=start_at,
                end_at=end_at,
                include_health=include_health,
                include_log_queries=include_log_queries,
            ):
                matched.append(rec)

    # 当合并扫描多个应用分仓时，统一按时间戳倒序归并排序。
    if norm_source is None and len(files) > 1:
        matched.sort(key=lambda item: item.created_at, reverse=True)

    total = len(matched)
    offset = max(0, (page - 1) * page_size)
    return matched[offset : offset + page_size], total
