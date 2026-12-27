"""行情缓存、日收盘价、外汇汇率与净值时序快照域 ORM 模型。"""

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
    """跨市场实时行情持久化缓存表：缓存最新行情与 QDII 估值供离线秒开与弱网兜底。"""

    __tablename__ = "market_quote_cache"
    __table_args__ = (
        Index("idx_quote_cache_updated_at", text("updated_at DESC")),
        {
            "comment": (
                "跨市场实时行情持久化缓存表：缓存最新行情与QDII估值供离线秒开与弱网兜底"
            )
        },
    )

    asset_class: Mapped[str] = mapped_column(
        String(24),
        primary_key=True,
        comment="资产类别（联合主键）：CN_STOCK/HK_STOCK/US_STOCK/CN_FUND/CN_QDII/CRYPTO",
    )
    symbol: Mapped[str] = mapped_column(
        String(64),
        primary_key=True,
        comment="标准化标的代码（联合主键，含活跃持仓与QDII成分股）",
    )
    name: Mapped[str] = mapped_column(
        String(128),
        nullable=False,
        server_default=text("''"),
        comment="标的简称缓存",
    )
    currency: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        server_default=text("'CNY'"),
        comment="行情报价币种代码，默认CNY",
    )
    price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        comment="最新价或估算净值NUMERIC(24,10)",
    )
    prev_close: Mapped[Decimal | None] = mapped_column(
        Numeric(24, 10),
        nullable=True,
        comment="昨收价或前一日单位净值NUMERIC(24,10)",
    )
    change_amount: Mapped[Decimal | None] = mapped_column(
        Numeric(24, 10),
        nullable=True,
        comment="较昨收涨跌额NUMERIC(24,10)",
    )
    change_pct: Mapped[Decimal | None] = mapped_column(
        Numeric(10, 4),
        nullable=True,
        comment="较昨收涨跌幅百分比NUMERIC(10,4)",
    )
    is_estimated: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("FALSE"),
        comment="是否为盘中估算值（基金或QDII估值标TRUE）",
    )
    source: Mapped[str] = mapped_column(
        String(64),
        nullable=False,
        server_default=text("''"),
        comment="行情数据源标识（如eastmoney/yahoo/binance等）",
    )
    market_status: Mapped[str] = mapped_column(
        String(16),
        nullable=False,
        server_default=text("'unknown'"),
        comment="市场状态标识（如open/closed/pre_market/unknown）",
    )
    valuation_tier: Mapped[str | None] = mapped_column(
        String(32),
        nullable=True,
        comment="QDII估值分级标识（如tier1代理/tier2重仓/tier3官方净值）",
    )
    valuation_detail: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
        comment="估值来源或口径补充说明文案",
    )
    nav_date: Mapped[date | None] = mapped_column(
        Date,
        nullable=True,
        comment="基金官方净值对应日期",
    )
    trade_date: Mapped[date | None] = mapped_column(
        Date,
        nullable=True,
        comment="行情报价所属实际交易日",
    )
    as_of: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="行情源原始报价时间戳（UTC TIMESTAMPTZ）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
        comment="缓存记录最后写入时间（UTC TIMESTAMPTZ）",
    )


class AssetPriceDaily(Base):
    """标的每日收盘价与净值历史表：按实际交易日存储官方收盘价、净值或估算价。"""

    __tablename__ = "asset_prices_daily"
    __table_args__ = (
        Index("idx_prices_estimated", "trade_date", postgresql_where=text("is_estimated = TRUE")),
        {
            "comment": (
                "标的每日收盘价与净值历史表：按实际交易日存储官方收盘价、基金净值或盘中估算价"
            )
        },
    )

    asset_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("assets.id", ondelete="CASCADE"),
        primary_key=True,
        comment="投资标的ID（联合主键兼外键，关联assets.id并级联删除）",
    )
    trade_date: Mapped[date] = mapped_column(
        Date,
        primary_key=True,
        comment="价格所属实际交易日（联合主键）",
    )
    close_price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10),
        nullable=False,
        comment="当日收盘价或单位净值NUMERIC(24,10)",
    )
    prev_close: Mapped[Decimal | None] = mapped_column(
        Numeric(24, 10),
        nullable=True,
        comment="前一交易日收盘价或净值NUMERIC(24,10)",
    )
    is_estimated: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("FALSE"),
        comment="是否为估算值（QDII盘中估值TRUE，官方净值回补后改FALSE）",
    )
    source: Mapped[str] = mapped_column(
        String(32),
        nullable=False,
        comment="收盘价或净值数据来源标识",
    )
    fetched_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="抓取入库时间（UTC TIMESTAMPTZ）",
    )


class FxRateDaily(Base):
    """每日外汇汇率历史表：按日冻结货币对汇率用于实时估值与历史快照折算。"""

    __tablename__ = "fx_rates_daily"
    __table_args__ = {
        "comment": "每日外汇汇率历史表：按日冻结货币对汇率用于实时估值与历史快照折算"
    }

    base_currency: Mapped[str] = mapped_column(
        String(10),
        primary_key=True,
        comment="基准币种代码（联合主键，如USD）",
    )
    quote_currency: Mapped[str] = mapped_column(
        String(10),
        primary_key=True,
        comment="目标计价币种代码（联合主键，如CNY）",
    )
    rate_date: Mapped[date] = mapped_column(
        Date,
        primary_key=True,
        comment="汇率所属日期（联合主键）",
    )
    rate: Mapped[Decimal] = mapped_column(
        Numeric(18, 8),
        nullable=False,
        comment="当日折算汇率NUMERIC(18,8)",
    )
    source: Mapped[str] = mapped_column(
        String(32),
        nullable=False,
        comment="汇率数据源标识",
    )
    fetched_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="抓取入库时间（UTC TIMESTAMPTZ）",
    )


class NetWorthSnapshot(Base):
    """资产净值时序快照表：按小时与用户主时区日切记录总资产、负债、盈亏与拆分明细。"""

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
        {
            "comment": (
                "资产净值时序快照表：按小时与用户主时区日切记录总资产、负债、盈亏及资产拆分明细"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="快照记录主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    granularity: Mapped[str] = mapped_column(
        String(12),
        nullable=False,
        comment="快照粒度：hourly小时/daily日级",
    )
    snapshot_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        comment="快照UTC时间戳（daily对应用户主时区当日00:00）",
    )
    snapshot_date: Mapped[date] = mapped_column(
        Date,
        nullable=False,
        comment="快照所属用户主时区本地日期",
    )
    base_currency: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        comment="快照折算主币种代码",
    )
    cash_total: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        comment="现金与储蓄资产总额NUMERIC(18,2)",
    )
    liability_total: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        comment="信用卡等负债总额NUMERIC(18,2)，按正数存储",
    )
    invest_total: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        comment="投资资产总额NUMERIC(18,2)",
    )
    net_worth: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        comment="净资产NUMERIC(18,2)，等于cash_total+invest_total-liability_total",
    )
    daily_pnl: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        server_default=text("0"),
        comment="剔除净入金出金后的当日投资盈亏NUMERIC(18,2)",
    )
    daily_expense: Mapped[Decimal] = mapped_column(
        Numeric(18, 2),
        nullable=False,
        server_default=text("0"),
        comment="当日日常消费支出合计NUMERIC(18,2)",
    )
    has_estimated: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("FALSE"),
        comment="是否包含未落定基金或QDII盘中估算价",
    )
    breakdown: Mapped[dict[str, Any]] = mapped_column(
        JSONB,
        nullable=False,
        comment="按资产大类与市场拆分的快照明细JSON（冻结当日汇率）",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
        comment="最后重算更新时间（UTC TIMESTAMPTZ）",
    )
