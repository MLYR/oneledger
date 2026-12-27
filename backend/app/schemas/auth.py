"""认证接口 Schema：覆盖系统初始化、登录、令牌续期与 TOTP 二次验证请求/响应。"""

import uuid

from pydantic import BaseModel, Field


class AuthStatusResponse(BaseModel):
    initialized: bool


class SetupRequest(BaseModel):
    email: str = Field(min_length=3, max_length=255)
    password: str = Field(min_length=8, max_length=128)
    base_currency: str = Field(default="CNY", min_length=3, max_length=10)
    timezone: str = Field(default="Asia/Shanghai", min_length=2, max_length=64)


class LoginRequest(BaseModel):
    email: str = Field(min_length=3, max_length=255)
    password: str = Field(min_length=1, max_length=128)


class UserBrief(BaseModel):
    id: uuid.UUID
    email: str
    base_currency: str
    timezone: str
    totp_enabled: bool
    totp_idle_timeout_minutes: int = 30


# 令牌响应：启用 TOTP 且未命中信任 Cookie 时仅返回 totp_required 与 pending_token。
class AuthTokenResponse(BaseModel):
    access_token: str | None = None
    refresh_token: str | None = None
    token_type: str = "bearer"
    expires_in: int = 0
    totp_required: bool = False
    pending_token: str | None = None
    user: UserBrief | None = None


# 刷新令牌请求体（Web 端通常留空并依赖 HttpOnly Cookie，移动端显式传 JSON 字段）。
class RefreshTokenRequest(BaseModel):
    refresh_token: str | None = Field(default=None, min_length=8, max_length=256)


class TotpVerifyRequest(BaseModel):
    pending_token: str
    code: str = Field(min_length=6, max_length=8)


class TotpSetupResponse(BaseModel):
    secret: str
    otpauth_uri: str


class TotpCodeRequest(BaseModel):
    code: str = Field(min_length=6, max_length=8)


class MessageResponse(BaseModel):
    message: str
