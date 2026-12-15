"""Initial OneLedger PostgreSQL schema (all 14 core tables).

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-12-15
"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0001_initial_schema"
down_revision: str | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("CREATE EXTENSION IF NOT EXISTS pgcrypto;")

    op.create_table(
        "users",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
        ),
        sa.Column("email", sa.String(255), nullable=False, unique=True),
        sa.Column("password_hash", sa.Text(), nullable=False),
        sa.Column("totp_secret_enc", sa.Text(), nullable=True),
        sa.Column("totp_enabled", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")),
        sa.Column(
            "base_currency", sa.String(10), nullable=False, server_default=sa.text("'CNY'")
        ),
        sa.Column(
            "timezone", sa.String(64), nullable=False, server_default=sa.text("'Asia/Shanghai'")
        ),
        sa.Column("ai_config_enc", postgresql.JSONB(), nullable=True),
        sa.Column(
            "ui_preferences",
            postgresql.JSONB(),
            nullable=False,
            server_default=sa.text(
                '\'{"theme":"linear","color_mode":"dark","pnl_color_scheme":"cn"}\'::jsonb'
            ),
        ),
        sa.Column("shortcut_token_hash", sa.Text(), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )

    op.create_table(
        "refresh_tokens",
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
        sa.Column("token_hash", sa.String(64), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )

    op.create_table(
        "accounts",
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
        sa.Column("name", sa.String(100), nullable=False),
        sa.Column("account_type", sa.String(32), nullable=False),
        sa.Column("currency", sa.String(10), nullable=False, server_default=sa.text("'CNY'")),
        sa.Column(
            "initial_balance", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "current_balance", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("credit_limit", sa.Numeric(18, 2), nullable=True),
        sa.Column("is_archived", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")),
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index(
        "idx_accounts_user",
        "accounts",
        ["user_id"],
        postgresql_where=sa.text("NOT is_archived"),
    )

    op.create_table(
        "categories",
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
        sa.Column(
            "parent_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("categories.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("name", sa.String(64), nullable=False),
        sa.Column("flow_type", sa.String(16), nullable=False),
        sa.Column("icon", sa.String(64), nullable=True),
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint("flow_type IN ('expense', 'income')", name="ck_categories_flow_type"),
    )
    op.create_index("idx_categories_user_flow", "categories", ["user_id", "flow_type", "parent_id"])

    op.create_table(
        "transactions",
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
        sa.Column("tx_type", sa.String(16), nullable=False),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=False,
        ),
        sa.Column(
            "to_account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=True,
        ),
        sa.Column(
            "category_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("categories.id"),
            nullable=True,
        ),
        sa.Column("amount", sa.Numeric(18, 2), nullable=False),
        sa.Column("currency", sa.String(10), nullable=False),
        sa.Column("to_amount", sa.Numeric(18, 2), nullable=True),
        sa.Column("fx_rate_used", sa.Numeric(18, 8), nullable=True),
        sa.Column("occurred_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column(
            "tags", postgresql.ARRAY(sa.Text()), nullable=False, server_default=sa.text("'{}'")
        ),
        sa.Column("source", sa.String(32), nullable=False, server_default=sa.text("'manual'")),
        sa.Column("dedup_hash", sa.String(64), nullable=True),
        sa.Column("idempotency_key", sa.String(128), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint(
            "tx_type IN ('expense', 'income', 'transfer')", name="ck_transactions_tx_type"
        ),
        sa.CheckConstraint("amount > 0", name="ck_transactions_amount_positive"),
        sa.UniqueConstraint("user_id", "dedup_hash", name="uq_transactions_user_dedup"),
        sa.UniqueConstraint("user_id", "idempotency_key", name="uq_transactions_user_idempotency"),
    )
    op.create_index("idx_tx_user_time", "transactions", ["user_id", sa.text("occurred_at DESC")])
    op.create_index(
        "idx_tx_user_account",
        "transactions",
        ["user_id", "account_id", sa.text("occurred_at DESC")],
    )
    op.create_index(
        "idx_tx_user_category",
        "transactions",
        ["user_id", "category_id", sa.text("occurred_at DESC")],
    )

    op.create_table(
        "budgets",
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
        sa.Column(
            "category_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("categories.id", ondelete="CASCADE"),
            nullable=True,
        ),
        sa.Column("year_month", postgresql.CHAR(7), nullable=False),
        sa.Column("amount_limit", sa.Numeric(18, 2), nullable=False),
        sa.Column("currency", sa.String(10), nullable=False, server_default=sa.text("'CNY'")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint("amount_limit > 0", name="ck_budgets_amount_positive"),
    )
    op.execute(
        """
        CREATE UNIQUE INDEX uq_budgets_user_cat_month
        ON budgets(
            user_id,
            COALESCE(category_id, '00000000-0000-0000-0000-000000000000'::uuid),
            year_month
        );
        """
    )

    op.create_table(
        "recurring_rules",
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
        sa.Column("name", sa.String(100), nullable=False),
        sa.Column("tx_type", sa.String(16), nullable=False),
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=False,
        ),
        sa.Column(
            "to_account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=True,
        ),
        sa.Column(
            "category_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("categories.id"),
            nullable=True,
        ),
        sa.Column("amount", sa.Numeric(18, 2), nullable=False),
        sa.Column("currency", sa.String(10), nullable=False),
        sa.Column("cron_expr", sa.String(64), nullable=False),
        sa.Column("next_run_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("TRUE")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint(
            "tx_type IN ('expense', 'income', 'transfer')", name="ck_recurring_tx_type"
        ),
        sa.CheckConstraint("amount > 0", name="ck_recurring_amount_positive"),
    )

    op.create_table(
        "assets",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            primary_key=True,
            server_default=sa.text("gen_random_uuid()"),
        ),
        sa.Column("asset_class", sa.String(24), nullable=False),
        sa.Column("symbol", sa.String(64), nullable=False),
        sa.Column("name", sa.String(128), nullable=False),
        sa.Column("currency", sa.String(10), nullable=False),
        sa.Column("exchange", sa.String(32), nullable=True),
        sa.Column(
            "metadata", postgresql.JSONB(), nullable=False, server_default=sa.text("'{}'::jsonb")
        ),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("asset_class", "symbol", name="uq_assets_class_symbol"),
    )

    op.create_table(
        "qdii_valuation_config",
        sa.Column(
            "asset_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("assets.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("mode", sa.String(24), nullable=False, server_default=sa.text("'auto'")),
        sa.Column("proxy_symbol", sa.String(64), nullable=True),
        sa.Column("proxy_market", sa.String(24), nullable=True),
        sa.Column(
            "equity_ratio", sa.Numeric(6, 4), nullable=False, server_default=sa.text("0.9000")
        ),
        sa.Column("fx_pair", sa.String(16), nullable=False, server_default=sa.text("'USDCNY'")),
        sa.Column("top10_holdings", postgresql.JSONB(), nullable=True),
        sa.Column("report_quarter", sa.String(16), nullable=True),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint(
            "mode IN ('auto', 'proxy_index', 'top10_holdings')", name="ck_qdii_mode"
        ),
    )

    op.create_table(
        "positions",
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
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=False,
        ),
        sa.Column(
            "asset_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("assets.id"),
            nullable=False,
        ),
        sa.Column("quantity", sa.Numeric(24, 10), nullable=False, server_default=sa.text("0")),
        sa.Column("avg_cost", sa.Numeric(24, 10), nullable=False, server_default=sa.text("0")),
        sa.Column("avg_cost_fx", sa.Numeric(18, 8), nullable=False, server_default=sa.text("1")),
        sa.Column("realized_pnl", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "dividend_total", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint(
            "user_id", "account_id", "asset_id", name="uq_positions_user_acc_asset"
        ),
    )
    op.create_index(
        "idx_positions_user_active",
        "positions",
        ["user_id"],
        postgresql_where=sa.text("quantity > 0"),
    )

    op.create_table(
        "investment_transactions",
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
        sa.Column(
            "account_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("accounts.id"),
            nullable=False,
        ),
        sa.Column(
            "asset_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("assets.id"),
            nullable=False,
        ),
        sa.Column("event_type", sa.String(24), nullable=False),
        sa.Column(
            "quantity_delta", sa.Numeric(24, 10), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("unit_price", sa.Numeric(24, 10), nullable=False, server_default=sa.text("0")),
        sa.Column("fee", sa.Numeric(18, 4), nullable=False, server_default=sa.text("0")),
        sa.Column("currency", sa.String(10), nullable=False),
        sa.Column(
            "fx_rate_used", sa.Numeric(18, 8), nullable=False, server_default=sa.text("1")
        ),
        sa.Column(
            "linked_tx_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("transactions.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("occurred_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column("idempotency_key", sa.String(128), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("user_id", "idempotency_key", name="uq_inv_tx_user_idempotency"),
    )
    op.create_index(
        "idx_inv_tx_user_asset_time",
        "investment_transactions",
        ["user_id", "asset_id", sa.text("occurred_at DESC")],
    )

    op.create_table(
        "asset_prices_daily",
        sa.Column(
            "asset_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("assets.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("trade_date", sa.Date(), primary_key=True),
        sa.Column("close_price", sa.Numeric(24, 10), nullable=False),
        sa.Column("prev_close", sa.Numeric(24, 10), nullable=True),
        sa.Column("is_estimated", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")),
        sa.Column("source", sa.String(32), nullable=False),
        sa.Column(
            "fetched_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index(
        "idx_prices_estimated",
        "asset_prices_daily",
        ["trade_date"],
        postgresql_where=sa.text("is_estimated = TRUE"),
    )

    op.create_table(
        "fx_rates_daily",
        sa.Column("base_currency", sa.String(10), primary_key=True),
        sa.Column("quote_currency", sa.String(10), primary_key=True),
        sa.Column("rate_date", sa.Date(), primary_key=True),
        sa.Column("rate", sa.Numeric(18, 8), nullable=False),
        sa.Column("source", sa.String(32), nullable=False),
        sa.Column(
            "fetched_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )

    op.create_table(
        "net_worth_snapshots",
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
        sa.Column("granularity", sa.String(12), nullable=False),
        sa.Column("snapshot_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("snapshot_date", sa.Date(), nullable=False),
        sa.Column("base_currency", sa.String(10), nullable=False),
        sa.Column("cash_total", sa.Numeric(18, 2), nullable=False),
        sa.Column("liability_total", sa.Numeric(18, 2), nullable=False),
        sa.Column("invest_total", sa.Numeric(18, 2), nullable=False),
        sa.Column("net_worth", sa.Numeric(18, 2), nullable=False),
        sa.Column("daily_pnl", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")),
        sa.Column(
            "daily_expense", sa.Numeric(18, 2), nullable=False, server_default=sa.text("0")
        ),
        sa.Column("has_estimated", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")),
        sa.Column("breakdown", postgresql.JSONB(), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint("granularity IN ('hourly', 'daily')", name="ck_nw_granularity"),
        sa.UniqueConstraint("user_id", "granularity", "snapshot_at", name="uq_nw_user_gran_at"),
    )
    op.create_index(
        "idx_nw_user_daily",
        "net_worth_snapshots",
        ["user_id", sa.text("snapshot_date DESC")],
        postgresql_where=sa.text("granularity = 'daily'"),
    )


def downgrade() -> None:
    op.drop_index("idx_nw_user_daily", table_name="net_worth_snapshots")
    op.drop_table("net_worth_snapshots")
    op.drop_table("fx_rates_daily")
    op.drop_index("idx_prices_estimated", table_name="asset_prices_daily")
    op.drop_table("asset_prices_daily")
    op.drop_index("idx_inv_tx_user_asset_time", table_name="investment_transactions")
    op.drop_table("investment_transactions")
    op.drop_index("idx_positions_user_active", table_name="positions")
    op.drop_table("positions")
    op.drop_table("qdii_valuation_config")
    op.drop_table("assets")
    op.drop_table("recurring_rules")
    op.execute("DROP INDEX IF EXISTS uq_budgets_user_cat_month;")
    op.drop_table("budgets")
    op.drop_index("idx_tx_user_category", table_name="transactions")
    op.drop_index("idx_tx_user_account", table_name="transactions")
    op.drop_index("idx_tx_user_time", table_name="transactions")
    op.drop_table("transactions")
    op.drop_index("idx_categories_user_flow", table_name="categories")
    op.drop_table("categories")
    op.drop_index("idx_accounts_user", table_name="accounts")
    op.drop_table("accounts")
    op.drop_table("refresh_tokens")
    op.drop_table("users")
