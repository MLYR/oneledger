"""新增账户余额校准审计记录表 `account_calibrations`。

Revision ID: 0007_account_calibrations
Revises: 0006_system_logs
Create Date: 2026-12-28
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0007_account_calibrations"
down_revision: str | None = "0006_system_logs"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

TABLE_COMMENT = (
    "账户余额校准审计记录表：持久化每次手动余额校准与自动对账修正前后的余额、"
    "差额、来源与备注，防止静默篡改账本余额"
)

COLUMN_COMMENTS: dict[str, str] = {
    "id": "校准记录主键UUID",
    "user_id": "所属用户ID，外键关联users.id（级联删除）",
    "account_id": "关联资金账户ID，外键关联accounts.id（级联删除）",
    "previous_balance": "校准前账户余额NUMERIC(18,2)",
    "new_balance": "校准后目标余额NUMERIC(18,2)",
    "delta": "本次校准差额NUMERIC(18,2)，等于new_balance减previous_balance",
    "currency": "账户币种代码（如CNY/USD/HKD/USDT）",
    "source": "校准来源：manual手动校准/reconcile_fix自动对账修正",
    "note": "校准原因或说明备注",
    "calibrated_at": "校准发生时间（UTC TIMESTAMPTZ）",
}


def _quote_sql_literal(value: str) -> str:
    """将字符串转义为安全 PostgreSQL 单引号字面量，供 COMMENT ON 语句使用。"""
    return "'" + value.replace("'", "''") + "'"


def upgrade() -> None:
    """创建 `account_calibrations` 表、查询索引及中文表/字段备注。"""
    op.create_table(
        "account_calibrations",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
            comment=COLUMN_COMMENTS["id"],
        ),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
            comment=COLUMN_COMMENTS["user_id"],
        ),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id", ondelete="CASCADE"),
            nullable=False,
            comment=COLUMN_COMMENTS["account_id"],
        ),
        sa.Column(
            "previous_balance",
            sa.Numeric(18, 2),
            nullable=False,
            comment=COLUMN_COMMENTS["previous_balance"],
        ),
        sa.Column(
            "new_balance",
            sa.Numeric(18, 2),
            nullable=False,
            comment=COLUMN_COMMENTS["new_balance"],
        ),
        sa.Column(
            "delta",
            sa.Numeric(18, 2),
            nullable=False,
            comment=COLUMN_COMMENTS["delta"],
        ),
        sa.Column(
            "currency",
            sa.String(10),
            nullable=False,
            comment=COLUMN_COMMENTS["currency"],
        ),
        sa.Column(
            "source",
            sa.String(24),
            nullable=False,
            server_default=sa.text("'manual'"),
            comment=COLUMN_COMMENTS["source"],
        ),
        sa.Column(
            "note",
            sa.Text(),
            nullable=True,
            comment=COLUMN_COMMENTS["note"],
        ),
        sa.Column(
            "calibrated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
            comment=COLUMN_COMMENTS["calibrated_at"],
        ),
        comment=TABLE_COMMENT,
    )

    op.create_index(
        "idx_account_calibrations_acc_time",
        "account_calibrations",
        ["account_id", sa.text("calibrated_at DESC")],
    )
    op.create_index(
        "idx_account_calibrations_user",
        "account_calibrations",
        ["user_id", sa.text("calibrated_at DESC")],
    )

    op.execute(f"COMMENT ON TABLE account_calibrations IS {_quote_sql_literal(TABLE_COMMENT)}")
    for col_name, col_comment in COLUMN_COMMENTS.items():
        op.execute(
            f"COMMENT ON COLUMN account_calibrations.{col_name} IS "
            f"{_quote_sql_literal(col_comment)}"
        )


def downgrade() -> None:
    """回滚 `account_calibrations` 表及全部索引。"""
    op.drop_index("idx_account_calibrations_user", table_name="account_calibrations")
    op.drop_index("idx_account_calibrations_acc_time", table_name="account_calibrations")
    op.drop_table("account_calibrations")
