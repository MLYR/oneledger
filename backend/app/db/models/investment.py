"""投资标的、QDII 估值配置、持仓汇总与投资交易事件域 ORM 模型。"""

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
    """投资标的主数据表：维护 A 股、港股、美股、公募基金、QDII 及加密货币主数据。"""

    __tablename__ = "assets"
    __table_args__ = (
        UniqueConstraint("asset_class", "symbol", name="uq_assets_class_symbol"),
        {
            "comment": (
                "投资标的主数据表：维护A股、港股、美股、公募基金、QDII及加密货币"
                "标准化代码与元数据"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="标的主键UUID",
    )
    asset_class: Mapped[str] = mapped_column(
        String(24),
        nullable=False,
        comment="资产类别：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO",
    )
    symbol: Mapped[str] = mapped_column(
        String(64),
        nullable=False,
        comment="标准化标的代码（如600519.SH/00700.HK/AAPL/270042/BTCUSDT）",
    )
    name: Mapped[str] = mapped_column(
        String(128),
        nullable=False,
        comment="标的中文或通用简称",
    )
    currency: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        comment="标的基础报价币种：CNY/HKD/USD/USDT",
    )
    exchange: Mapped[str | None] = mapped_column(
        String(32),
        nullable=True,
        comment="所属交易所或市场标识（可为空）",
    )
    metadata_: Mapped[dict[str, Any]] = mapped_column(
        "metadata",
        JSONB,
        nullable=False,
        server_default=text("'{}'::jsonb"),
        comment="标的扩展元数据JSON（如板块、来源标记或同步属性）",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )


class QdiiValuationConfig(Base):
    """QDII 基金实时估值配置表：配置代理指数/ETF、仓位系数、汇率对与前十大重仓股。"""

    __tablename__ = "qdii_valuation_config"
    __table_args__ = (
        CheckConstraint(
            "mode IN ('auto', 'proxy_index', 'top10_holdings')", name="ck_qdii_mode"
        ),
        {
            "comment": (
                "QDII基金实时估值配置表：配置代理指数/ETF、仓位系数、汇率对与季报前十大重仓股"
            )
        },
    )

    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("assets.id", ondelete="CASCADE"),
        primary_key=True,
        comment="QDII标的ID（主键兼外键，关联assets.id并级联删除）",
    )
    mode: Mapped[str] = mapped_column(
        String(24),
        nullable=False,
        server_default=text("'auto'"),
        comment="估值模式：auto自动分级/proxy_index代理指数/top10_holdings前十大重仓穿透",
    )
    proxy_symbol: Mapped[str | None] = mapped_column(
        String(64),
        nullable=True,
        comment="代理跟踪指数或ETF代码（如QQQ/^NDX/SPY/HSTECH）",
    )
    proxy_market: Mapped[str | None] = mapped_column(
        String(24),
        nullable=True,
        comment="代理标的市场：US_STOCK/HK_STOCK/INDEX/CN_STOCK",
    )
    equity_ratio: Mapped[Decimal] = mapped_column(
        Numeric(6, 4),
        nullable=False,
        server_default=text("0.9000"),
        comment="股票仓位系数NUMERIC(6,4)，默认0.9000用于折算仓位敞口",
    )
    fx_pair: Mapped[str] = mapped_column(
        String(16),
        nullable=False,
        server_default=text("'USDCNY'"),
        comment="汇率折算货币对标识，默认USDCNY",
    )
    top10_holdings: Mapped[list[dict[str, Any]] | None] = mapped_column(
        JSONB,
        nullable=True,
        comment="季报前十大重仓股权重JSON数组（含symbol/market/weight/name）",
    )
    report_quarter: Mapped[str | None] = mapped_column(
        String(16),
        nullable=True,
        comment="重仓股披露报告期（如2026Q3）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class Position(Base):
    """用户投资持仓汇总表：按用户、资金账户与标的聚合当前份额、成本与累计盈亏。"""

    __tablename__ = "positions"
    __table_args__ = (
        UniqueConstraint("user_id", "account_id", "asset_id", name="uq_positions_user_acc_asset"),
        Index("idx_positions_user_active", "user_id", postgresql_where=text("quantity > 0")),
        {
            "comment": (
                "用户投资持仓汇总表：按用户、资金账户与标的聚合当前份额、加权成本与累计盈亏"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="持仓记录主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("accounts.id"),
        nullable=False,
        comment="托管资金账户ID，外键关联accounts.id",
    )
    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("assets.id"),
        nullable=False,
        comment="持仓标的ID，外键关联assets.id",
    )
    quantity: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        server_default=text("0"),
        comment="当前持仓份额或数量NUMERIC(24,10)",
    )
    avg_cost: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        server_default=text("0"),
        comment="标的币种加权持仓均价NUMERIC(24,10)，含手续费",
    )
    avg_cost_fx: Mapped[Decimal] = mapped_column(
        Numeric(18, 8),
        nullable=False,
        server_default=text("1"),
        comment="建仓加权汇率NUMERIC(18,8)，用于拆算汇率损益",
    )
    realized_pnl: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        server_default=text("0"),
        comment="累计已实现盈亏NUMERIC(18,2)，标的币种计价",
    )
    dividend_total: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        server_default=text("0"),
        comment="累计现金分红NUMERIC(18,2)，标的币种计价",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
        comment="最后重放或同步更新时间（UTC TIMESTAMPTZ）",
    )


class InvestmentTransaction(Base):
    """投资交易事件流水表：记录建档、买卖、分红、红利再投、拆合股、空投与校准事件。"""

    __tablename__ = "investment_transactions"
    __table_args__ = (
        UniqueConstraint("user_id", "idempotency_key", name="uq_inv_tx_user_idempotency"),
        Index("idx_inv_tx_user_asset_time", "user_id", "asset_id", text("occurred_at DESC")),
        {
            "comment": (
                "投资交易事件流水表：记录建档、买卖、分红、红利再投、拆合股、空投与校准等事件"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="投资事件主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("accounts.id"),
        nullable=False,
        comment="资金账户ID，外键关联accounts.id",
    )
    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("assets.id"),
        nullable=False,
        comment="关联投资标的ID，外键关联assets.id",
    )
    event_type: Mapped[str] = mapped_column(
        String(24),
        nullable=False,
        comment=(
            "事件类型：INITIAL/BUY/SELL/DIVIDEND_CASH/"
            "DIVIDEND_REINVEST/SPLIT/AIRDROP/ADJUST"
        ),
    )
    quantity_delta: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        server_default=text("0"),
        comment="份额变动量NUMERIC(24,10)，买入为正、卖出为负",
    )
    unit_price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        server_default=text("0"),
        comment="成交单价或净值NUMERIC(24,10)，标的币种计价",
    )
    fee: Mapped[Decimal] = mapped_column(
        Numeric(18, 4),
        nullable=False,
        server_default=text("0"),
        comment="交易手续费或税费NUMERIC(18,4)，标的币种计价",
    )
    currency: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        comment="事件成交计价币种代码",
    )
    fx_rate_used: Mapped[Decimal] = mapped_column(
        Numeric(18, 8),
        nullable=False,
        server_default=text("1"),
        comment="交易当日对主币种汇率NUMERIC(18,8)",
    )
    linked_tx_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("transactions.id", ondelete="SET NULL"),
        nullable=True,
        comment="关联日常资金流水ID，外键关联transactions.id（删流水置空）",
    )
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        comment="事件发生时间（UTC TIMESTAMPTZ），持仓按此字段升序重放",
    )
    note: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
        comment="交易备注或校准说明",
    )
    idempotency_key: Mapped[str | None] = mapped_column(
        String(128),
        nullable=True,
        comment="客户端幂等写入键，同用户下唯一",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
