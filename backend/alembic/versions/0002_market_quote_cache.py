"""Add persistent market_quote_cache table for offline-first SWR reads.

Revision ID: 0002_market_quote_cache
Revises: 0001_initial_schema
Create Date: 2026-12-18
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0002_market_quote_cache"
down_revision: str | None = "0001_initial_schema"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "market_quote_cache",
        sa.Column("asset_class", sa.String(24), primary_key=True),
        sa.Column("symbol", sa.String(64), primary_key=True),
        sa.Column("name", sa.String(128), nullable=False, server_default=sa.text("''")),
        sa.Column("currency", sa.String(10), nullable=False, server_default=sa.text("'CNY'")),
        sa.Column("price", sa.Numeric(24, 10), nullable=False),
        sa.Column("prev_close", sa.Numeric(24, 10), nullable=True),
        sa.Column("change_amount", sa.Numeric(24, 10), nullable=True),
        sa.Column("change_pct", sa.Numeric(10, 4), nullable=True),
        sa.Column(
            "is_estimated", sa.Boolean(), nullable=False, server_default=sa.text("FALSE")
        ),
        sa.Column("source", sa.String(64), nullable=False, server_default=sa.text("''")),
        sa.Column(
            "market_status", sa.String(16), nullable=False, server_default=sa.text("'unknown'")
        ),
        sa.Column("valuation_tier", sa.String(32), nullable=True),
        sa.Column("valuation_detail", sa.String(255), nullable=True),
        sa.Column("nav_date", sa.Date(), nullable=True),
        sa.Column("trade_date", sa.Date(), nullable=True),
        sa.Column(
            "as_of", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index(
        "idx_quote_cache_updated_at",
        "market_quote_cache",
        [sa.text("updated_at DESC")],
    )


def downgrade() -> None:
    op.drop_index("idx_quote_cache_updated_at", table_name="market_quote_cache")
    op.drop_table("market_quote_cache")
