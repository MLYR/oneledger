"""Add futures position detail columns plus trades & incomes history tables.

Revision ID: 0004_exchange_futures_history
Revises: 0003_exchange_sync_and_futures
Create Date: 2026-12-22
"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0004_exchange_futures_history"
down_revision: str | None = "0003_exchange_sync_and_futures"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "exchange_futures_positions",
        sa.Column(
            "initial_margin_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column(
            "maint_margin_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column("break_even_price", sa.Numeric(24, 10), nullable=True),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column(
            "open_order_initial_margin_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column(
            "bid_notional_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column(
            "ask_notional_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
    )
    op.add_column(
        "exchange_futures_positions",
        sa.Column("position_updated_at", sa.DateTime(timezone=True), nullable=True),
    )

    op.create_table(
        "exchange_futures_trades",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
        ),
        sa.Column(
            "connection_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("exchange_connections.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("market_type", sa.String(16), nullable=False),
        sa.Column("symbol", sa.String(64), nullable=False),
        sa.Column("trade_id", sa.BigInteger(), nullable=False),
        sa.Column("order_id", sa.BigInteger(), nullable=True),
        sa.Column("side", sa.String(16), nullable=False),
        sa.Column("position_side", sa.String(16), nullable=False),
        sa.Column("price", sa.Numeric(24, 10), nullable=False),
        sa.Column("qty", sa.Numeric(24, 10), nullable=False),
        sa.Column("quote_qty_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "realized_pnl_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("commission", sa.Numeric(24, 10), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "commission_asset", sa.String(16), nullable=False, server_default=sa.text("'USDT'")
        ),
        sa.Column("commission_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column("is_maker", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")),
        sa.Column("traded_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint(
            "connection_id",
            "market_type",
            "symbol",
            "trade_id",
            name="uq_ex_fut_trade_key",
        ),
    )
    op.create_index(
        "idx_ex_fut_trade_user_time",
        "exchange_futures_trades",
        ["user_id", sa.text("traded_at DESC")],
    )
    op.create_index(
        "idx_ex_fut_trade_conn_sym",
        "exchange_futures_trades",
        ["connection_id", "symbol", sa.text("traded_at DESC")],
    )

    op.create_table(
        "exchange_futures_incomes",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
        ),
        sa.Column(
            "connection_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("exchange_connections.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("market_type", sa.String(16), nullable=False),
        sa.Column("symbol", sa.String(64), nullable=False, server_default=sa.text("''")),
        sa.Column("income_type", sa.String(32), nullable=False),
        sa.Column("income", sa.Numeric(24, 10), nullable=False),
        sa.Column("asset", sa.String(16), nullable=False, server_default=sa.text("'USDT'")),
        sa.Column("income_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column("tran_id", sa.String(64), nullable=False),
        sa.Column("trade_id", sa.String(64), nullable=True),
        sa.Column("info", sa.String(128), nullable=True),
        sa.Column("occurred_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint(
            "connection_id",
            "market_type",
            "tran_id",
            "income_type",
            "asset",
            name="uq_ex_fut_inc_key",
        ),
    )
    op.create_index(
        "idx_ex_fut_inc_user_time",
        "exchange_futures_incomes",
        ["user_id", sa.text("occurred_at DESC")],
    )


def downgrade() -> None:
    op.drop_index("idx_ex_fut_inc_user_time", table_name="exchange_futures_incomes")
    op.drop_table("exchange_futures_incomes")
    op.drop_index("idx_ex_fut_trade_conn_sym", table_name="exchange_futures_trades")
    op.drop_index("idx_ex_fut_trade_user_time", table_name="exchange_futures_trades")
    op.drop_table("exchange_futures_trades")
    op.drop_column("exchange_futures_positions", "position_updated_at")
    op.drop_column("exchange_futures_positions", "ask_notional_usd")
    op.drop_column("exchange_futures_positions", "bid_notional_usd")
    op.drop_column("exchange_futures_positions", "open_order_initial_margin_usd")
    op.drop_column("exchange_futures_positions", "break_even_price")
    op.drop_column("exchange_futures_positions", "maint_margin_usd")
    op.drop_column("exchange_futures_positions", "initial_margin_usd")
