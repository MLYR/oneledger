import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class MarketQuoteCache(Base):
    __tablename__ = "market_quote_cache"
    __table_args__ = (Index("idx_quote_cache_updated_at", text("updated_at DESC")),)

    asset_class: Mapped[str] = mapped_column(String(24), primary_key=True)
    symbol: Mapped[str] = mapped_column(String(64), primary_key=True)
    name: Mapped[str] = mapped_column(String(128), nullable=False, server_default=text("''"))
    currency: Mapped[str] = mapped_column(String(10), nullable=False, server_default=text("'CNY'"))
    price: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    prev_close: Mapped[Decimal | None] = mapped_column(Numeric(24, 10), nullable=True)
    change_amount: Mapped[Decimal | None] = mapped_column(Numeric(24, 10), nullable=True)
    change_pct: Mapped[Decimal | None] = mapped_column(Numeric(10, 4), nullable=True)
    is_estimated: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("FALSE")
    )
    source: Mapped[str] = mapped_column(String(64), nullable=False, server_default=text("''"))
    market_status: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'unknown'")
    )
    valuation_tier: Mapped[str | None] = mapped_column(String(32), nullable=True)
    valuation_detail: Mapped[str | None] = mapped_column(String(255), nullable=True)
    nav_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    trade_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    as_of: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class AssetPriceDaily(Base):
    __tablename__ = "asset_prices_daily"
    __table_args__ = (
        Index("idx_prices_estimated", "trade_date", postgresql_where=text("is_estimated = TRUE")),
    )

    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("assets.id", ondelete="CASCADE"), primary_key=True
    )
    trade_date: Mapped[date] = mapped_column(Date, primary_key=True)
    close_price: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    prev_close: Mapped[Decimal | None] = mapped_column(Numeric(24, 10), nullable=True)
    is_estimated: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("FALSE")
    )
    source: Mapped[str] = mapped_column(String(32), nullable=False)
    fetched_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class FxRateDaily(Base):
    __tablename__ = "fx_rates_daily"

    base_currency: Mapped[str] = mapped_column(String(10), primary_key=True)
    quote_currency: Mapped[str] = mapped_column(String(10), primary_key=True)
    rate_date: Mapped[date] = mapped_column(Date, primary_key=True)
    rate: Mapped[Decimal] = mapped_column(Numeric(18, 8), nullable=False)
    source: Mapped[str] = mapped_column(String(32), nullable=False)
    fetched_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class NetWorthSnapshot(Base):
    __tablename__ = "net_worth_snapshots"
    __table_args__ = (
        CheckConstraint("granularity IN ('hourly', 'daily')", name="ck_nw_granularity"),
        UniqueConstraint("user_id", "granularity", "snapshot_at", name="uq_nw_user_gran_at"),
        Index(
            "idx_nw_user_daily",
            "user_id",
            text("snapshot_date DESC"),
            postgresql_where=text("granularity = 'daily'"),
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    granularity: Mapped[str] = mapped_column(String(12), nullable=False)
    snapshot_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    snapshot_date: Mapped[date] = mapped_column(Date, nullable=False)
    base_currency: Mapped[str] = mapped_column(String(10), nullable=False)
    cash_total: Mapped[Decimal] = mapped_column(Numeric(18, 2), nullable=False)
    liability_total: Mapped[Decimal] = mapped_column(Numeric(18, 2), nullable=False)
    invest_total: Mapped[Decimal] = mapped_column(Numeric(18, 2), nullable=False)
    net_worth: Mapped[Decimal] = mapped_column(Numeric(18, 2), nullable=False)
    daily_pnl: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    daily_expense: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    has_estimated: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("FALSE")
    )
    breakdown: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )
