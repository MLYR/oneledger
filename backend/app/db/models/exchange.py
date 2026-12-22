import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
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


class ExchangeConnection(Base):
    __tablename__ = "exchange_connections"
    __table_args__ = (
        CheckConstraint(
            "account_mode IN ('portfolio_margin', 'classic')",
            name="ck_exchange_conn_account_mode",
        ),
        UniqueConstraint("user_id", "exchange", "label", name="uq_exchange_conn_user_ex_label"),
        Index("idx_exchange_conn_user", "user_id"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    exchange: Mapped[str] = mapped_column(
        String(32), nullable=False, server_default=text("'binance'")
    )
    label: Mapped[str] = mapped_column(
        String(100), nullable=False, server_default=text("'币安主账户'")
    )
    account_mode: Mapped[str] = mapped_column(
        String(24), nullable=False, server_default=text("'portfolio_margin'")
    )
    api_key_enc: Mapped[str] = mapped_column(Text, nullable=False)
    api_secret_enc: Mapped[str] = mapped_column(Text, nullable=False)
    spot_account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False
    )
    proxy_url: Mapped[str | None] = mapped_column(String(512), nullable=True)

    sync_spot: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("TRUE"))
    sync_earn: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("TRUE"))
    sync_funding: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("TRUE"))
    sync_futures_um: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE")
    )
    sync_futures_cm: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE")
    )
    auto_sync_enabled: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE")
    )
    dust_threshold_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("1.00")
    )

    actual_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    account_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    uni_mmr: Mapped[Decimal | None] = mapped_column(Numeric(18, 6), nullable=True)
    account_status: Mapped[str | None] = mapped_column(String(32), nullable=True)
    account_initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    account_maint_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    futures_unrealized_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    futures_realized_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    futures_funding_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    futures_commission_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )

    collateral_balances: Mapped[list[dict[str, Any]]] = mapped_column(
        JSONB, nullable=False, server_default=text("'[]'::jsonb")
    )
    wallet_summary: Mapped[dict[str, Any]] = mapped_column(
        JSONB, nullable=False, server_default=text("'{}'::jsonb")
    )
    api_permissions: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)

    last_synced_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    last_sync_status: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'never'")
    )
    last_sync_error: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class ExchangeFuturesPosition(Base):
    __tablename__ = "exchange_futures_positions"
    __table_args__ = (
        UniqueConstraint(
            "connection_id",
            "market_type",
            "symbol",
            "position_side",
            name="uq_ex_fut_pos_key",
        ),
        Index("idx_ex_fut_pos_user", "user_id"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    market_type: Mapped[str] = mapped_column(String(16), nullable=False)
    symbol: Mapped[str] = mapped_column(String(64), nullable=False)
    position_side: Mapped[str] = mapped_column(String(16), nullable=False)
    position_amt: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    entry_price: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    mark_price: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    liquidation_price: Mapped[Decimal | None] = mapped_column(Numeric(24, 10), nullable=True)
    leverage: Mapped[int] = mapped_column(Integer, nullable=False, server_default=text("1"))
    margin_type: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'cross'")
    )
    notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    unrealized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    maint_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    break_even_price: Mapped[Decimal | None] = mapped_column(Numeric(24, 10), nullable=True)
    open_order_initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    bid_notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    ask_notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    position_updated_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    margin_asset: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDT'")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class ExchangeDailyPnl(Base):
    __tablename__ = "exchange_daily_pnl"
    __table_args__ = (
        Index("idx_ex_daily_pnl_user_date", "user_id", text("trade_date DESC")),
    )

    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        primary_key=True,
    )
    trade_date: Mapped[date] = mapped_column(Date, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    actual_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    unrealized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    realized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    funding_fee_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    commission_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    daily_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )


class ExchangeFuturesTrade(Base):
    __tablename__ = "exchange_futures_trades"
    __table_args__ = (
        UniqueConstraint(
            "connection_id",
            "market_type",
            "symbol",
            "trade_id",
            name="uq_ex_fut_trade_key",
        ),
        Index("idx_ex_fut_trade_user_time", "user_id", text("traded_at DESC")),
        Index("idx_ex_fut_trade_conn_sym", "connection_id", "symbol", text("traded_at DESC")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    market_type: Mapped[str] = mapped_column(String(16), nullable=False)
    symbol: Mapped[str] = mapped_column(String(64), nullable=False)
    trade_id: Mapped[int] = mapped_column(BigInteger, nullable=False)
    order_id: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    side: Mapped[str] = mapped_column(String(16), nullable=False)
    position_side: Mapped[str] = mapped_column(String(16), nullable=False)
    price: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    qty: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    quote_qty_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    realized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    commission: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0")
    )
    commission_asset: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDT'")
    )
    commission_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    is_maker: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("FALSE"))
    traded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)


class ExchangeFuturesIncome(Base):
    __tablename__ = "exchange_futures_incomes"
    __table_args__ = (
        UniqueConstraint(
            "connection_id",
            "market_type",
            "tran_id",
            "income_type",
            "asset",
            name="uq_ex_fut_inc_key",
        ),
        Index("idx_ex_fut_inc_user_time", "user_id", text("occurred_at DESC")),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()")
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    market_type: Mapped[str] = mapped_column(String(16), nullable=False)
    symbol: Mapped[str] = mapped_column(String(64), nullable=False, server_default=text("''"))
    income_type: Mapped[str] = mapped_column(String(32), nullable=False)
    income: Mapped[Decimal] = mapped_column(Numeric(24, 10), nullable=False)
    asset: Mapped[str] = mapped_column(String(16), nullable=False, server_default=text("'USDT'"))
    income_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0")
    )
    tran_id: Mapped[str] = mapped_column(String(64), nullable=False)
    trade_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    info: Mapped[str | None] = mapped_column(String(128), nullable=True)
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
