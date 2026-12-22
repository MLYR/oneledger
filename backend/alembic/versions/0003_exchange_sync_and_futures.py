"""Add exchange_connections, exchange_futures_positions, and exchange_daily_pnl tables.

Revision ID: 0003_exchange_sync_and_futures
Revises: 0002_market_quote_cache
Create Date: 2026-12-22
"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0003_exchange_sync_and_futures"
down_revision: str | None = "0002_market_quote_cache"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "exchange_connections",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
        ),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("exchange", sa.String(32), nullable=False, server_default=sa.text("'binance'")),
        sa.Column(
            "label", sa.String(100), nullable=False, server_default=sa.text("'币安主账户'")
        ),
        sa.Column(
            "account_mode",
            sa.String(24),
            nullable=False,
            server_default=sa.text("'portfolio_margin'"),
        ),
        sa.Column("api_key_enc", sa.Text(), nullable=False),
        sa.Column("api_secret_enc", sa.Text(), nullable=False),
        sa.Column(
            "spot_account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=False,
        ),
        sa.Column("proxy_url", sa.String(512), nullable=True),
        sa.Column("sync_spot", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column("sync_earn", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column("sync_funding", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column("sync_futures_um", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column("sync_futures_cm", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column(
            "auto_sync_enabled", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")
        ),
        sa.Column(
            "dust_threshold_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("1.00"),
        ),
        sa.Column(
            "actual_equity_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "account_equity_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("uni_mmr", sa.Numeric(18, 6), nullable=True),
        sa.Column("account_status", sa.String(32), nullable=True),
        sa.Column(
            "account_initial_margin_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "account_maint_margin_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "futures_unrealized_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "futures_realized_24h_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "futures_funding_24h_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "futures_commission_24h_usd",
            sa.Numeric(18, 2),
            nullable=False,
            server_default=sa.text("0"),
        ),
        sa.Column(
            "collateral_balances",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'[]'::jsonb"),
        ),
        sa.Column(
            "wallet_summary",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("api_permissions", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("last_synced_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "last_sync_status",
            sa.String(16),
            nullable=False,
            server_default=sa.text("'never'"),
        ),
        sa.Column("last_sync_error", sa.Text(), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint(
            "account_mode IN ('portfolio_margin', 'classic')",
            name="ck_exchange_conn_account_mode",
        ),
        sa.UniqueConstraint("user_id", "exchange", "label", name="uq_exchange_conn_user_ex_label"),
    )
    op.create_index("idx_exchange_conn_user", "exchange_connections", ["user_id"])

    op.create_table(
        "exchange_futures_positions",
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
        sa.Column("position_side", sa.String(16), nullable=False),
        sa.Column("position_amt", sa.Numeric(24, 10), nullable=False),
        sa.Column("entry_price", sa.Numeric(24, 10), nullable=False),
        sa.Column("mark_price", sa.Numeric(24, 10), nullable=False),
        sa.Column("liquidation_price", sa.Numeric(24, 10), nullable=True),
        sa.Column("leverage", sa.Integer(), nullable=False, server_default=sa.text("1")),
        sa.Column("margin_type", sa.String(16), nullable=False, server_default=sa.text("'cross'")),
        sa.Column("notional_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "unrealized_pnl_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("margin_asset", sa.String(16), nullable=False, server_default=sa.text("'USDT'")),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint(
            "connection_id",
            "market_type",
            "symbol",
            "position_side",
            name="uq_ex_fut_pos_key",
        ),
    )
    op.create_index("idx_ex_fut_pos_user", "exchange_futures_positions", ["user_id"])

    op.create_table(
        "exchange_daily_pnl",
        sa.Column(
            "connection_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("exchange_connections.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("trade_date", sa.Date(), primary_key=True),
        sa.Column(
            "user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "actual_equity_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "unrealized_pnl_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "realized_pnl_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "funding_fee_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("commission_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column("daily_pnl_usd", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index(
        "idx_ex_daily_pnl_user_date",
        "exchange_daily_pnl",
        ["user_id", sa.text("trade_date DESC")],
    )


def downgrade() -> None:
    op.drop_index("idx_ex_daily_pnl_user_date", table_name="exchange_daily_pnl")
    op.drop_table("exchange_daily_pnl")
    op.drop_index("idx_ex_fut_pos_user", table_name="exchange_futures_positions")
    op.drop_table("exchange_futures_positions")
    op.drop_index("idx_exchange_conn_user", table_name="exchange_connections")
    op.drop_table("exchange_connections")
