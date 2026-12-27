"""用户设置 Schema：定义界面偏好、行情刷新模式、脱敏 AI 配置及快捷记账令牌模型。"""

from typing import Literal

from pydantic import BaseModel, Field

# manual_only 开启后跳过全部后台自动联网与前端定时轮询。
MarketRefreshMode = Literal["auto", "manual_only"]


class UiPreferences(BaseModel):
    theme: Literal["linear", "stripe", "warm"] = "linear"
    color_mode: Literal["system", "light", "dark"] = "dark"
    pnl_color_scheme: Literal["cn", "global"] = "cn"
    market_refresh_mode: MarketRefreshMode = "auto"


# 对外仅返回脱敏后的 API Key（api_key_masked）与是否已配置标志。
class AiConfigPublic(BaseModel):
    base_url: str = ""
    text_model: str = ""
    vision_model: str = ""
    api_key_masked: str | None = None
    has_api_key: bool = False


class AiConfigUpdate(BaseModel):
    base_url: str | None = Field(default=None, max_length=512)
    api_key: str | None = Field(default=None, max_length=512)
    text_model: str | None = Field(default=None, max_length=128)
    vision_model: str | None = Field(default=None, max_length=128)
    clear_api_key: bool = False


class SettingsResponse(BaseModel):
    email: str
    base_currency: str
    timezone: str
    totp_enabled: bool
    totp_idle_timeout_minutes: int = 30
    has_shortcut_token: bool
    ui_preferences: UiPreferences
    ai_config: AiConfigPublic


# 设置更新请求：totp_idle_timeout_minutes 为 0~10080 分钟（0 表示每次登录强制校验）。
class SettingsUpdateRequest(BaseModel):
    base_currency: str | None = Field(default=None, min_length=3, max_length=10)
    timezone: str | None = Field(default=None, min_length=2, max_length=64)
    totp_idle_timeout_minutes: int | None = Field(default=None, ge=0, le=10080)
    ui_preferences: UiPreferences | None = None
    ai_config: AiConfigUpdate | None = None


class ShortcutTokenResponse(BaseModel):
    token: str
    message: str
