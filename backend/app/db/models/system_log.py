"""系统日志与诊断事件 ORM 模型，对应 `system_logs` 表。"""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import DateTime, ForeignKey, Index, String, Text, func, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class SystemLog(Base):
    """系统日志与诊断事件表：持久化异常堆栈、定时任务台账、安全运维审计与客户端上报日志。"""

    __tablename__ = "system_logs"
    __table_args__ = (
        Index("idx_system_logs_created_at", text("created_at DESC")),
        Index("idx_system_logs_level_created", "level", text("created_at DESC")),
        Index(
            "idx_system_logs_source_cat_created",
            "source",
            "category",
            text("created_at DESC"),
        ),
        Index("idx_system_logs_request_id", "request_id"),
        {
            "comment": (
                "系统日志与诊断事件表：持久化服务端异常堆栈、定时任务台账、"
                "安全运维审计、外部依赖降级与客户端上报诊断事件"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="系统日志主键UUID",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="日志产生时间（UTC TIMESTAMPTZ）",
    )
    level: Mapped[str] = mapped_column(
        String(16),
        nullable=False,
        comment="日志级别：DEBUG/INFO/WARNING/ERROR/CRITICAL",
    )
    source: Mapped[str] = mapped_column(
        String(16),
        nullable=False,
        comment="日志来源端：backend后端/scheduler定时任务/web网页端/mobile移动端",
    )
    category: Mapped[str] = mapped_column(
        String(32),
        nullable=False,
        comment="日志业务分类：http/exception/job/security/market/exchange/ai/backup/client",
    )
    logger_name: Mapped[str] = mapped_column(
        String(128),
        nullable=False,
        server_default=text("''"),
        comment="产生日志的模块或记录器名称",
    )
    request_id: Mapped[str | None] = mapped_column(
        String(64),
        nullable=True,
        comment="关联HTTP全链路追踪ID，用于串联前后端现场",
    )
    user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        comment="关联触发用户ID，外键关联users.id（删除时置空）",
    )
    message: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="脱敏后的日志摘要正文",
    )
    context: Mapped[dict[str, Any]] = mapped_column(
        JSONB,
        nullable=False,
        server_default=text("'{}'::jsonb"),
        comment="脱敏后的结构化上下文JSON（路径、状态码、耗时毫秒、任务条数、客户端版本等）",
    )
    traceback: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
        comment="脱敏后的异常堆栈或错误详情，仅异常时写入",
    )
