"""用户与认证会话域 ORM 模型，包含 `users` 与 `refresh_tokens`。"""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import Boolean, DateTime, ForeignKey, String, Text, func, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class User(Base):
    """用户表：存储管理员账号、认证密钥、主币种、主时区及界面与 AI 配置偏好。"""

    __tablename__ = "users"
    __table_args__ = {
        "comment": "用户表：存储管理员账号、认证密钥、主币种、主时区及界面与AI配置偏好"
    }

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="用户主键UUID",
    )
    email: Mapped[str] = mapped_column(
        String(255),
        unique=True,
        nullable=False,
        comment="登录邮箱，全局唯一",
    )
    password_hash: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="Argon2id密码哈希",
    )
    totp_secret_enc: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
        comment="TOTP双因素密钥密文（AES-GCM加密）",
    )
    totp_enabled: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("FALSE"),
        comment="是否启用TOTP双因素认证",
    )
    base_currency: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        server_default=text("'CNY'"),
        comment="默认汇总主币种代码，默认CNY",
    )
    timezone: Mapped[str] = mapped_column(
        String(64),
        nullable=False,
        server_default=text("'Asia/Shanghai'"),
        comment="主时区IANA标识，用于本地展示与日切",
    )
    ai_config_enc: Mapped[dict[str, Any] | None] = mapped_column(
        JSONB,
        nullable=True,
        comment="AI记账配置JSON（含base_url、AES-GCM加密api_key_enc与文本/视觉模型名）",
    )
    ui_preferences: Mapped[dict[str, Any]] = mapped_column(
        JSONB,
        nullable=False,
        server_default=text(
            '\'{"theme":"linear","color_mode":"dark","pnl_color_scheme":"cn"}\'::jsonb'
        ),
        comment="界面偏好JSON（theme、color_mode、pnl_color_scheme及market_refresh_mode）",
    )
    shortcut_token_hash: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
        comment="快捷记账Webhook专用令牌SHA-256哈希",
    )
    logs_acknowledged_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="用户最近一次确认系统错误日志已读的时间（UTC TIMESTAMPTZ）",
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
        comment="最后更新时间（UTC TIMESTAMPTZ）",
    )


class RefreshToken(Base):
    """刷新令牌表：存储 Web 与移动端长效登录会话令牌哈希、过期与吊销时间。"""

    __tablename__ = "refresh_tokens"
    __table_args__ = {
        "comment": "刷新令牌表：存储Web与移动端长效登录会话令牌哈希、过期与吊销时间"
    }

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
        comment="刷新令牌主键UUID",
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        comment="所属用户ID，外键关联users.id（级联删除）",
    )
    token_hash: Mapped[str] = mapped_column(
        String(64),
        unique=True,
        nullable=False,
        comment="刷新令牌SHA-256十六进制哈希，全局唯一",
    )
    expires_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        comment="令牌过期时间（UTC TIMESTAMPTZ）",
    )
    revoked_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        comment="令牌吊销时间（UTC TIMESTAMPTZ），为空表示有效",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        comment="创建时间（UTC TIMESTAMPTZ）",
    )
