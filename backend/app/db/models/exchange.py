"""交易所只读 API 同步、合约仓位、每日盈亏及历史成交流水域 ORM 模型。"""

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
    """交易所只读 API 连接与账户快照表：存储加密凭证、同步配置与权益保证金概览。"""

    __tablename__ = "exchange_connections"
    __table_args__ = (
        CheckConstraint(
            "account_mode IN ('portfolio_margin', 'classic')",
            name="ck_exchange_conn_account_mode",
        ),
        UniqueConstraint("user_id", "exchange", "label", name="uq_exchange_conn_user_ex_label"),
        Index("idx_exchange_conn_user", "user_id"),
        {
            "comment": (
                "交易所只读API连接与账户快照表：存储加密API凭证、同步配置与最新权益保证金概览"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="交易所连接主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    exchange: Mapped[str] = mapped_column(
        String(32), nullable=False, server_default=text("'binance'"),
        comment="交易所标识，当前默认binance",
    )
    label: Mapped[str] = mapped_column(
        String(100), nullable=False, server_default=text("'币安主账户'"),
        comment="连接自定义备注名称，同用户同交易所下唯一",
    )
    account_mode: Mapped[str] = mapped_column(
        String(24), nullable=False, server_default=text("'portfolio_margin'"),
        comment="账户模式：portfolio_margin统一保证金/classic经典模式",
    )
    api_key_enc: Mapped[str] = mapped_column(
        Text, nullable=False, comment="只读API Key密文（AES-GCM加密）"
    )
    api_secret_enc: Mapped[str] = mapped_column(
        Text, nullable=False, comment="只读API Secret密文（AES-GCM加密）"
    )
    spot_account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False,
        comment="绑定的交易所资金账户ID，外键关联accounts.id",
    )
    proxy_url: Mapped[str | None] = mapped_column(
        String(512), nullable=True, comment="可选HTTP/SOCKS代理地址"
    )
    sync_spot: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"), comment="是否同步现货钱包余额"
    )
    sync_earn: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"),
        comment="是否同步理财赚币资产（去重LD*凭证）",
    )
    sync_funding: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"), comment="是否同步资金账户余额"
    )
    sync_futures_um: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"),
        comment="是否同步U本位合约（UM）仓位与流水",
    )
    sync_futures_cm: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"),
        comment="是否同步币本位合约（CM）仓位与流水",
    )
    auto_sync_enabled: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"),
        comment="是否允许后台调度自动同步",
    )
    dust_threshold_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("1.00"),
        comment="小额碎币过滤阈值NUMERIC(18,2)，单位USD",
    )
    actual_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="统一账户实际权益NUMERIC(18,2)，单位USD",
    )
    account_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="账户调整后权益NUMERIC(18,2)，单位USD",
    )
    uni_mmr: Mapped[Decimal | None] = mapped_column(
        Numeric(18, 6), nullable=True, comment="统一账户维持保证金率uniMMR，NUMERIC(18,6)"
    )
    account_status: Mapped[str | None] = mapped_column(
        String(32), nullable=True, comment="交易所返回的账户风险状态标识"
    )
    account_initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="账户总初始保证金占用NUMERIC(18,2)，单位USD",
    )
    account_maint_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="账户总维持保证金占用NUMERIC(18,2)，单位USD",
    )
    futures_unrealized_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="合约未实现盈亏汇总NUMERIC(18,2)，单位USD",
    )
    futures_realized_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="近24小时合约已实现盈亏NUMERIC(18,2)，单位USD",
    )
    futures_funding_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="近24小时合约资金费用NUMERIC(18,2)，单位USD",
    )
    futures_commission_24h_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="近24小时合约手续费NUMERIC(18,2)，单位USD",
    )
    collateral_balances: Mapped[list[dict[str, Any]]] = mapped_column(
        JSONB, nullable=False, server_default=text("'[]'::jsonb"),
        comment="统一账户抵押品及各子钱包余额明细JSON数组",
    )
    wallet_summary: Mapped[dict[str, Any]] = mapped_column(
        JSONB, nullable=False, server_default=text("'{}'::jsonb"),
        comment="现货/理财/资金/合约各钱包汇总金额JSON",
    )
    api_permissions: Mapped[dict[str, Any] | None] = mapped_column(
        JSONB, nullable=True, comment="交易所API权限与安全检查结果JSON"
    )
    last_synced_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True,
        comment="最近一次同步完成时间（UTC TIMESTAMPTZ）",
    )
    last_sync_status: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'never'"),
        comment="最近同步状态：never未同步/ok成功/partial部分成功/error失败",
    )
    last_sync_error: Mapped[str | None] = mapped_column(
        Text, nullable=True, comment="最近同步失败或局部告警摘要"
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now(),
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class ExchangeFuturesPosition(Base):
    """交易所合约当前持仓表：记录 UM/CM 合约多空仓位、杠杆、强平价与保证金明细。"""

    __tablename__ = "exchange_futures_positions"
    __table_args__ = (
        UniqueConstraint(
            "connection_id", "market_type", "symbol", "position_side", name="uq_ex_fut_pos_key"
        ),
        Index("idx_ex_fut_pos_user", "user_id"),
        {"comment": "交易所合约当前持仓表：记录UM/CM合约多空仓位、杠杆、强平价与保证金占用明细"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="合约持仓主键UUID",
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False, comment="所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    market_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="合约市场类型：UM为U本位/CM为币本位"
    )
    symbol: Mapped[str] = mapped_column(
        String(64), nullable=False, comment="合约交易对代码（如BTCUSDT/BTCUSD_PERP）"
    )
    position_side: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="持仓方向：LONG多/SHORT空/BOTH单向净仓"
    )
    position_amt: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="持仓数量NUMERIC(24,10)，空头可为负"
    )
    entry_price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="开仓均价NUMERIC(24,10)"
    )
    mark_price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="最新标记价格NUMERIC(24,10)"
    )
    liquidation_price: Mapped[Decimal | None] = mapped_column(
        Numeric(24, 10), nullable=True, comment="预估强平价格NUMERIC(24,10)"
    )
    leverage: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("1"), comment="当前杠杆倍数"
    )
    margin_type: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'cross'"),
        comment="保证金模式：cross全仓/isolated逐仓",
    )
    notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="仓位名义价值NUMERIC(18,2)，单位USD",
    )
    unrealized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="仓位未实现盈亏NUMERIC(18,2)，单位USD",
    )
    initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="仓位初始保证金占用NUMERIC(18,2)，单位USD",
    )
    maint_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="仓位维持保证金占用NUMERIC(18,2)，单位USD",
    )
    break_even_price: Mapped[Decimal | None] = mapped_column(
        Numeric(24, 10), nullable=True, comment="盈亏平衡价格NUMERIC(24,10)"
    )
    open_order_initial_margin_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当前挂单占用的初始保证金NUMERIC(18,2)，单位USD",
    )
    bid_notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="未成交委买挂单名义价值NUMERIC(18,2)，单位USD",
    )
    ask_notional_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="未成交委卖挂单名义价值NUMERIC(18,2)，单位USD",
    )
    position_updated_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True,
        comment="交易所侧仓位最后变更时间（UTC TIMESTAMPTZ）",
    )
    margin_asset: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDT'"),
        comment="保证金计价币种代码，默认USDT",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now(),
        comment="本地记录最后同步时间（UTC TIMESTAMPTZ）",
    )


class ExchangeDailyPnl(Base):
    """交易所每日权益与合约盈亏快照表：按日汇总实际权益、盈亏、资金费与手续费。"""

    __tablename__ = "exchange_daily_pnl"
    __table_args__ = (
        Index("idx_ex_daily_pnl_user_date", "user_id", text("trade_date DESC")),
        {
            "comment": (
                "交易所每日权益与合约盈亏快照表：按日汇总实际权益、已实现/未实现盈亏、"
                "资金费与手续费"
            )
        },
    )

    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        primary_key=True, comment="所属交易所连接ID（联合主键兼外键，级联删除）",
    )
    trade_date: Mapped[date] = mapped_column(
        Date, primary_key=True, comment="统计交易日期（联合主键）"
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    actual_equity_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日账户实际权益NUMERIC(18,2)，单位USD",
    )
    unrealized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日合约未实现盈亏NUMERIC(18,2)，单位USD",
    )
    realized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日合约已实现盈亏NUMERIC(18,2)，单位USD",
    )
    funding_fee_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日资金费用净额NUMERIC(18,2)，单位USD",
    )
    commission_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日合约手续费NUMERIC(18,2)，单位USD",
    )
    daily_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当日综合净盈亏NUMERIC(18,2)，已剔除划转影响，单位USD",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now(),
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class ExchangeFuturesTrade(Base):
    """交易所合约历史成交明细表：持久化逐笔成交价、数量、已实现盈亏与手续费。"""

    __tablename__ = "exchange_futures_trades"
    __table_args__ = (
        UniqueConstraint(
            "connection_id", "market_type", "symbol", "trade_id", name="uq_ex_fut_trade_key"
        ),
        Index("idx_ex_fut_trade_user_time", "user_id", text("traded_at DESC")),
        Index("idx_ex_fut_trade_conn_sym", "connection_id", "symbol", text("traded_at DESC")),
        {"comment": "交易所合约历史成交明细表：持久化逐笔开平仓成交价、数量、已实现盈亏与手续费"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="成交记录主键UUID",
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False, comment="所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    market_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="合约市场类型：UM为U本位/CM为币本位"
    )
    symbol: Mapped[str] = mapped_column(String(64), nullable=False, comment="合约交易对代码")
    trade_id: Mapped[int] = mapped_column(
        BigInteger, nullable=False, comment="交易所逐笔成交ID，用于去重唯一键"
    )
    order_id: Mapped[int | None] = mapped_column(
        BigInteger, nullable=True, comment="交易所关联委托订单ID"
    )
    side: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="成交买卖方向：BUY买入/SELL卖出"
    )
    position_side: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="持仓方向：LONG多/SHORT空/BOTH单向净仓"
    )
    price: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="成交价格NUMERIC(24,10)"
    )
    qty: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="成交数量NUMERIC(24,10)"
    )
    quote_qty_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="成交金额折算USD，NUMERIC(18,2)",
    )
    realized_pnl_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="该笔平仓已实现盈亏NUMERIC(18,2)，单位USD",
    )
    commission: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, server_default=text("0"),
        comment="手续费原始币种数量NUMERIC(24,10)",
    )
    commission_asset: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDT'"),
        comment="手续费扣除币种代码，默认USDT",
    )
    commission_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="手续费折算USD，NUMERIC(18,2)",
    )
    is_maker: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("FALSE"),
        comment="是否为挂单成交（TRUE为Maker，FALSE为Taker）",
    )
    traded_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, comment="成交发生时间（UTC TIMESTAMPTZ）"
    )


class ExchangeFuturesIncome(Base):
    """交易所合约资金流水与费用明细表：持久化已实现盈亏、资金费率、手续费与划转。"""

    __tablename__ = "exchange_futures_incomes"
    __table_args__ = (
        UniqueConstraint(
            "connection_id", "market_type", "tran_id", "income_type", "asset",
            name="uq_ex_fut_inc_key",
        ),
        Index("idx_ex_fut_inc_user_time", "user_id", text("occurred_at DESC")),
        {
            "comment": (
                "交易所合约资金流水与费用明细表：持久化已实现盈亏、资金费率、手续费及划转等损益流水"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="资金流水主键UUID",
    )
    connection_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("exchange_connections.id", ondelete="CASCADE"),
        nullable=False, comment="所属交易所连接ID，外键关联exchange_connections.id（级联删除）",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    market_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="合约市场类型：UM为U本位/CM为币本位"
    )
    symbol: Mapped[str] = mapped_column(
        String(64), nullable=False, server_default=text("''"),
        comment="关联合约交易对代码，账户级流水可为空串",
    )
    income_type: Mapped[str] = mapped_column(
        String(32), nullable=False,
        comment="流水类型：REALIZED_PNL/FUNDING_FEE/COMMISSION/TRANSFER等",
    )
    income: Mapped[Decimal] = mapped_column(
        Numeric(24, 10), nullable=False, comment="原始币种收支变动金额NUMERIC(24,10)"
    )
    asset: Mapped[str] = mapped_column(
        String(16), nullable=False, server_default=text("'USDT'"),
        comment="流水结算币种代码，默认USDT",
    )
    income_usd: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="折算USD金额NUMERIC(18,2)",
    )
    tran_id: Mapped[str] = mapped_column(
        String(64), nullable=False, comment="交易所资金流水ID，参与联合唯一去重"
    )
    trade_id: Mapped[str | None] = mapped_column(
        String(64), nullable=True, comment="关联成交ID（如有）"
    )
    info: Mapped[str | None] = mapped_column(
        String(128), nullable=True, comment="交易所附加说明字段"
    )
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, comment="流水入账发生时间（UTC TIMESTAMPTZ）"
    )
