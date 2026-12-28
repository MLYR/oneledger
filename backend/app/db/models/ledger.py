"""统一账户与日常记账域 ORM 模型，包含账户、分类、流水、预算与周期规则。"""

import uuid
from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    Boolean,
    CheckConstraint,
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
from sqlalchemy.dialects.postgresql import ARRAY, CHAR, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Account(Base):
    """资金账户表：统一管理现金、银行卡、支付宝、微信、信用卡、券商及交易所账户。"""

    __tablename__ = "accounts"
    __table_args__ = (
        Index("idx_accounts_user", "user_id", postgresql_where=text("NOT is_archived")),
        {
            "comment": (
                "资金账户表：统一管理现金、银行卡、支付宝、微信、信用卡、券商及交易所资金账户"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="资金账户主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    name: Mapped[str] = mapped_column(String(100), nullable=False, comment="账户显示名称")
    account_type: Mapped[str] = mapped_column(
        String(32), nullable=False,
        comment="账户类型：cash/bank/alipay/wechat/credit_card/brokerage_cash/exchange_cash",
    )
    currency: Mapped[str] = mapped_column(
        String(10), nullable=False, server_default=text("'CNY'"),
        comment="账户记账币种代码，默认CNY",
    )
    initial_balance: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="期初余额NUMERIC(18,2)，信用卡欠款记负数",
    )
    current_balance: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, server_default=text("0"),
        comment="当前余额NUMERIC(18,2)，随流水事务加行锁原子维护",
    )
    credit_limit: Mapped[Decimal | None] = mapped_column(
        Numeric(18, 2), nullable=True,
        comment="信用额度NUMERIC(18,2)，仅credit_card账户使用",
    )
    is_archived: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("FALSE"),
        comment="是否已归档，归档后保留历史快照但不计入活跃列表",
    )
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0"),
        comment="界面展示排序权重，数值越小越靠前",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now(),
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class Category(Base):
    """收支分类表：维护支持两级父子层级的日常支出与收入分类树。"""

    __tablename__ = "categories"
    __table_args__ = (
        CheckConstraint("flow_type IN ('expense', 'income')", name="ck_categories_flow_type"),
        Index("idx_categories_user_flow", "user_id", "flow_type", "parent_id"),
        {"comment": "收支分类表：维护支持两级父子层级的日常支出与收入分类树"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="收支分类主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    parent_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("categories.id", ondelete="SET NULL"), nullable=True,
        comment="父级分类ID，外键关联categories.id，为空表示一级分类",
    )
    name: Mapped[str] = mapped_column(String(64), nullable=False, comment="分类名称")
    flow_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="收支方向：expense支出/income收入"
    )
    icon: Mapped[str | None] = mapped_column(
        String(64), nullable=True, comment="分类图标标识名（如Lucide图标键）"
    )
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0"),
        comment="同级分类展示排序权重，数值越小越靠前",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )


class Transaction(Base):
    """日常收支与转账流水表：记录消费、收入、跨币种转账及导入去重与幂等凭据。"""

    __tablename__ = "transactions"
    __table_args__ = (
        CheckConstraint(
            "tx_type IN ('expense', 'income', 'transfer')", name="ck_transactions_tx_type"
        ),
        CheckConstraint("amount > 0", name="ck_transactions_amount_positive"),
        UniqueConstraint("user_id", "dedup_hash", name="uq_transactions_user_dedup"),
        UniqueConstraint("user_id", "idempotency_key", name="uq_transactions_user_idempotency"),
        Index("idx_tx_user_time", "user_id", text("occurred_at DESC")),
        Index("idx_tx_user_account", "user_id", "account_id", text("occurred_at DESC")),
        Index("idx_tx_user_category", "user_id", "category_id", text("occurred_at DESC")),
        {"comment": "日常收支与转账流水表：记录消费、收入、跨币种转账及导入去重与幂等凭据"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="流水主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    tx_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="流水类型：expense支出/income收入/transfer转账"
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False,
        comment="源资金账户ID，外键关联accounts.id",
    )
    to_account_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=True,
        comment="转入目标账户ID，外键关联accounts.id，仅transfer非空",
    )
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("categories.id"), nullable=True,
        comment="收支分类ID，外键关联categories.id，转账可为空",
    )
    amount: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, comment="源账户流水金额NUMERIC(18,2)，恒大于0"
    )
    currency: Mapped[str] = mapped_column(
        String(10), nullable=False, comment="源账户流水币种代码"
    )
    to_amount: Mapped[Decimal | None] = mapped_column(
        Numeric(18, 2), nullable=True, comment="跨币种转账目标入账金额NUMERIC(18,2)"
    )
    fx_rate_used: Mapped[Decimal | None] = mapped_column(
        Numeric(18, 8), nullable=True, comment="跨币种转账实际折算汇率NUMERIC(18,8)"
    )
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, comment="交易实际发生时间（UTC TIMESTAMPTZ）"
    )
    note: Mapped[str | None] = mapped_column(Text, nullable=True, comment="备注或商户摘要说明")
    tags: Mapped[list[str]] = mapped_column(
        ARRAY(Text), nullable=False, server_default=text("'{}'"),
        comment="自定义标签字符串数组",
    )
    source: Mapped[str] = mapped_column(
        String(32), nullable=False, server_default=text("'manual'"),
        comment=(
            "记录来源：manual/shortcut/csv_alipay/csv_wechat/"
            "ai_text/ai_image/recurring/investment_link"
        ),
    )
    dedup_hash: Mapped[str | None] = mapped_column(
        String(64), nullable=True, comment="CSV账单导入去重指纹哈希，同用户下唯一"
    )
    idempotency_key: Mapped[str | None] = mapped_column(
        String(128), nullable=True,
        comment="客户端幂等写入键（含移动端离线同步防重），同用户下唯一",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now(),
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class Budget(Base):
    """月度预算表：按自然月配置全局总预算或指定分类预算上限。"""

    __tablename__ = "budgets"
    __table_args__ = (
        CheckConstraint("amount_limit > 0", name="ck_budgets_amount_positive"),
        Index(
            "uq_budgets_user_cat_month",
            "user_id",
            text("COALESCE(category_id, '00000000-0000-0000-0000-000000000000'::uuid)"),
            "year_month",
            unique=True,
        ),
        {"comment": "月度预算表：按自然月配置全局总预算或指定分类预算上限"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="预算主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("categories.id", ondelete="CASCADE"), nullable=True,
        comment="绑定分类ID，外键关联categories.id（级联删除），为空表示月度总预算",
    )
    year_month: Mapped[str] = mapped_column(
        CHAR(7), nullable=False, comment="预算所属自然月，格式YYYY-MM"
    )
    amount_limit: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, comment="月度预算上限金额NUMERIC(18,2)，恒大于0"
    )
    currency: Mapped[str] = mapped_column(
        String(10), nullable=False, server_default=text("'CNY'"),
        comment="预算币种代码，默认CNY",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )


class RecurringRule(Base):
    """周期性自动记账规则表：按 Cron 计划定时自动生成固定收支或转账流水。"""

    __tablename__ = "recurring_rules"
    __table_args__ = (
        CheckConstraint(
            "tx_type IN ('expense', 'income', 'transfer')", name="ck_recurring_tx_type"
        ),
        CheckConstraint("amount > 0", name="ck_recurring_amount_positive"),
        {"comment": "周期性自动记账规则表：按Cron计划定时自动生成固定收支或转账流水"},
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="周期规则主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    name: Mapped[str] = mapped_column(
        String(100), nullable=False, comment="周期规则名称（如房租、工资）"
    )
    tx_type: Mapped[str] = mapped_column(
        String(16), nullable=False, comment="生成流水类型：expense支出/income收入/transfer转账"
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=False,
        comment="源资金账户ID，外键关联accounts.id",
    )
    to_account_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id"), nullable=True,
        comment="转入目标账户ID，外键关联accounts.id，仅transfer非空",
    )
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("categories.id"), nullable=True,
        comment="关联收支分类ID，外键关联categories.id",
    )
    amount: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, comment="单期生成金额NUMERIC(18,2)，恒大于0"
    )
    currency: Mapped[str] = mapped_column(
        String(10), nullable=False, comment="规则金额币种代码"
    )
    cron_expr: Mapped[str] = mapped_column(
        String(64), nullable=False, comment="标准5段Cron调度表达式"
    )
    next_run_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, comment="下次计划执行时间（UTC TIMESTAMPTZ）"
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("TRUE"), comment="规则是否启用"
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )


class AccountCalibration(Base):
    """账户余额校准审计记录表：留存每次手动校准与自动对账修正的前后余额及备注。"""

    __tablename__ = "account_calibrations"
    __table_args__ = (
        Index("idx_account_calibrations_acc_time", "account_id", text("calibrated_at DESC")),
        Index("idx_account_calibrations_user", "user_id", text("calibrated_at DESC")),
        {
            "comment": (
                "账户余额校准审计记录表：持久化每次手动余额校准与自动对账修正前后的余额、"
                "差额、来源与备注，防止静默篡改账本余额"
            )
        },
    )

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"),
        comment="校准记录主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id", ondelete="CASCADE"), nullable=False,
        comment="关联资金账户ID，外键关联accounts.id（级联删除）",
    )
    previous_balance: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, comment="校准前账户余额NUMERIC(18,2)",
    )
    new_balance: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False, comment="校准后目标余额NUMERIC(18,2)",
    )
    delta: Mapped[Decimal] = mapped_column(
        Numeric(18, 2), nullable=False,
        comment="本次校准差额NUMERIC(18,2)，等于new_balance减previous_balance",
    )
    currency: Mapped[str] = mapped_column(
        String(10), nullable=False, comment="账户币种代码（如CNY/USD/HKD/USDT）",
    )
    source: Mapped[str] = mapped_column(
        String(24), nullable=False, server_default=text("'manual'"),
        comment="校准来源：manual手动校准/reconcile_fix自动对账修正",
    )
    note: Mapped[str | None] = mapped_column(
        Text, nullable=True, comment="校准原因或说明备注",
    )
    calibrated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(),
        comment="校准发生时间（UTC TIMESTAMPTZ）",
    )
