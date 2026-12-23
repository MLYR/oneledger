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


class AuthTokenResponse(BaseModel):
    access_token: str | None = None
    refresh_token: str | None = None
    token_type: str = "bearer"
    expires_in: int = 0
    totp_required: bool = False
    pending_token: str | None = None
    user: UserBrief | None = None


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
