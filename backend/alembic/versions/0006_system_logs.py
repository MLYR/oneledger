"""新增系统日志与诊断事件表 `system_logs` 及用户日志已读游标 `users.logs_acknowledged_at`。

Revision ID: 0006_system_logs
Revises: 0005_chinese_comments
Create Date: 2026-12-28
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0006_system_logs"
down_revision: str | None = "0005_chinese_comments"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

SYSTEM_LOGS_TABLE_COMMENT = (
    "系统日志与诊断事件表：持久化服务端异常堆栈、定时任务台账、"
    "安全运维审计、外部依赖降级与客户端上报诊断事件"
)
USERS_ACK_COLUMN_COMMENT = "用户最近一次确认系统错误日志已读的时间（UTC TIMESTAMPTZ）"

SYSTEM_LOGS_COLUMN_COMMENTS: dict[str, str] = {
    "id": "系统日志主键UUID",
    "created_at": "日志产生时间（UTC TIMESTAMPTZ）",
    "level": "日志级别：DEBUG/INFO/WARNING/ERROR/CRITICAL",
    "source": "日志来源端：backend后端/scheduler定时任务/web网页端/mobile移动端",
    "category": "日志业务分类：http/exception/job/security/market/exchange/ai/backup/client",
    "logger_name": "产生日志的模块或记录器名称",
    "request_id": "关联HTTP全链路追踪ID，用于串联前后端现场",
    "user_id": "关联触发用户ID，外键关联users.id（删除时置空）",
    "message": "脱敏后的日志摘要正文",
    "context": "脱敏后的结构化上下文JSON（路径、状态码、耗时毫秒、任务条数、客户端版本等）",
    "traceback": "脱敏后的异常堆栈或错误详情，仅异常时写入",
}


def _quote_sql_literal(value: str) -> str:
    """将字符串转义为安全 PostgreSQL 单引号字面量，供 COMMENT ON 语句使用。"""
    return "'" + value.replace("'", "''") + "'"


def upgrade() -> None:
    """创建 `system_logs` 表、索引与 `users.logs_acknowledged_at` 列，并同步写入中文备注。"""
    op.add_column(
        "users",
        sa.Column(
            "logs_acknowledged_at",
            sa.DateTime(timezone=True),
            nullable=True,
            comment=USERS_ACK_COLUMN_COMMENT,
        ),
    )
    op.execute(
        f"COMMENT ON COLUMN users.logs_acknowledged_at IS "
        f"{_quote_sql_literal(USERS_ACK_COLUMN_COMMENT)}"
    )

    op.create_table(
        "system_logs",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["id"],
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["created_at"],
        ),
        sa.Column(
            "level",
            sa.String(16),
            nullable=False,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["level"],
        ),
        sa.Column(
            "source",
            sa.String(16),
            nullable=False,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["source"],
        ),
        sa.Column(
            "category",
            sa.String(32),
            nullable=False,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["category"],
        ),
        sa.Column(
            "logger_name",
            sa.String(128),
            nullable=False,
            server_default=sa.text("''"),
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["logger_name"],
        ),
        sa.Column(
            "request_id",
            sa.String(64),
            nullable=True,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["request_id"],
        ),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["user_id"],
        ),
        sa.Column(
            "message",
            sa.Text(),
            nullable=False,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["message"],
        ),
        sa.Column(
            "context",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["context"],
        ),
        sa.Column(
            "traceback",
            sa.Text(),
            nullable=True,
            comment=SYSTEM_LOGS_COLUMN_COMMENTS["traceback"],
        ),
        comment=SYSTEM_LOGS_TABLE_COMMENT,
    )

    op.create_index(
        "idx_system_logs_created_at",
        "system_logs",
        [sa.text("created_at DESC")],
    )
    op.create_index(
        "idx_system_logs_level_created",
        "system_logs",
        ["level", sa.text("created_at DESC")],
    )
    op.create_index(
        "idx_system_logs_source_cat_created",
        "system_logs",
        ["source", "category", sa.text("created_at DESC")],
    )
    op.create_index(
        "idx_system_logs_request_id",
        "system_logs",
        ["request_id"],
    )

    op.execute(
        f"COMMENT ON TABLE system_logs IS {_quote_sql_literal(SYSTEM_LOGS_TABLE_COMMENT)}"
    )
    for col_name, col_comment in SYSTEM_LOGS_COLUMN_COMMENTS.items():
        op.execute(
            f"COMMENT ON COLUMN system_logs.{col_name} IS {_quote_sql_literal(col_comment)}"
        )


def downgrade() -> None:
    """回滚 `system_logs` 表、全部索引与 `users.logs_acknowledged_at` 列。"""
    op.drop_index("idx_system_logs_request_id", table_name="system_logs")
    op.drop_index("idx_system_logs_source_cat_created", table_name="system_logs")
    op.drop_index("idx_system_logs_level_created", table_name="system_logs")
    op.drop_index("idx_system_logs_created_at", table_name="system_logs")
    op.drop_table("system_logs")
    op.drop_column("users", "logs_acknowledged_at")
