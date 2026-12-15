import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Asset(Base):
    __tablename__ = "assets"
    __table_args__ = (UniqueConstraint("asset_class", "symbol", name="uq_assets_class_symbol"),)

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    asset_class: Mapped[str] = mapped_column(String(24), nullable=False)
    symbol: Mapped[str] = mapped_column(String(64), nullable=False)
    name: Mapped[str] = mapped_column(String(128), nullable=False)
    currency: Mapped[str] = mapped_column(String(10), nullable=False)
    exchange: Mapped[str | None] = mapped_column(String(32), nullable=True)
    metadata_: Mapped[dict[str, Any]] = mapped_column(
        "metadata", JSONB, nullable=False, server_default=text("'{}'::jsonb")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class QdiiValuationConfig(Base):
    __tablename__ = "qdii_valuation_config"
    __table_args__ = (
        CheckConstraint(
            "mode IN ('auto', 'proxy_index', 'top10_holdings')", name="ck_qdii_mode"
        ),
    )

    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("assets.id", ondelete="CASCADE"), primary_key=True
    )
    mode: Mapped[str] = mapped_column(String(24), nullable=False, server_default=text("'auto'"))
    proxy_symbol: Mapped[str | None] = mapped_column(String(64), nullable=True)
    proxy_market: Mapped[str | None] = mapped_column(String(24), nullable=True)
    equity_ratio: Mapped[Decimal] = mapped_column(
        Numeric(6, 4), nullable=False, server_default=text("0.9000")
    )
    fx_pair: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDCNY'")
    )
    top10_holdings: Mapped[list[dict[str, Any]] | None] = mapped_column(JSONB, nullable=True)
    report_quarter: Mapped[str | None] = mapped_column(String(16), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class Position(Base):
    __tablename__ = "positions"
    __table_args__ = (
        UniqueConstraint("user_id", "account_id", "asset_id", name="uq_positions_user_acc_asset"),
        Index("idx_positions_user_active", "user_id", postgresql_where=text("quantity > 0")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False
    )
    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("assets.id"), nullable=False
    )
    quantity: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0")
    )
    avg_cost: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0")
    )
    avg_cost_fx: Mapped[Decimal] = mapped_column(
        Numeric(18, 8), nullable=False, server_default=text("1")
    )
    realized_pnl: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    dividend_total: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class InvestmentTransaction(Base):
    __tablename__ = "investment_transactions"
    __table_args__ = (
        UniqueConstraint("user_id", "idempotency_key", name="uq_inv_tx_user_idempotency"),
        Index("idx_inv_tx_user_asset_time", "user_id", "asset_id", text("occurred_at DESC")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False
    )
    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("assets.id"), nullable=False
    )
    event_type: Mapped[str] = mapped_column(String(24), nullable=False)
    quantity_delta: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0")
    )
    unit_price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0")
    )
    fee: Mapped[Decimal] = mapped_column(
        Numeric(18, 4), nullable=False, server_default=text("0")
    )
    currency: Mapped[str] = mapped_column(String(10), nullable=False)
    fx_rate_used: Mapped[Decimal] = mapped_column(
        Numeric(18, 8), nullable=False, server_default=text("1")
    )
    linked_tx_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("transactions.id", ondelete="SET NULL"), nullable=True
    )
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    note: Mapped[str | None] = mapped_column(Text, nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(128), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
