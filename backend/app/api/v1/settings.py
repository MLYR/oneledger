"""用户设置接口：读写本位币、时区、界面偏好、AI 密钥配置及轮换快捷记账 Token。"""

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.core.security import (
    decrypt_secret,
    encrypt_secret,
    generate_opaque_token,
    mask_secret,
    sha256_hex,
)
from app.db.models.user import User
from app.db.session import get_db
from app.schemas.settings import (
    AiConfigPublic,
    SettingsResponse,
    SettingsUpdateRequest,
    ShortcutTokenResponse,
    UiPreferences,
)

router = APIRouter(prefix="/settings", tags=["settings"])


# 组装对外设置响应：AI Key 仅解密后脱敏展示；解密失败时回落为 "****" 防止接口报错。
def _build_settings_response(user: User) -> SettingsResponse:
    raw_ai = user.ai_config_enc or {}
    api_key_masked: str | None = None
    has_api_key = False
    enc_key = raw_ai.get("api_key_enc")
    if isinstance(enc_key, str) and enc_key:
        try:
            api_key_masked = mask_secret(decrypt_secret(enc_key))
            has_api_key = True
        except Exception:
            api_key_masked = "****"
            has_api_key = True

    ai_public = AiConfigPublic(
        base_url=str(raw_ai.get("base_url") or ""),
        text_model=str(raw_ai.get("text_model") or ""),
        vision_model=str(raw_ai.get("vision_model") or ""),
        api_key_masked=api_key_masked,
        has_api_key=has_api_key,
    )
    raw_prefs = dict(user.ui_preferences or {})
    # 兼容历史脏值，将 TOTP 空闲免验证时长钳制在 [0, 10080] 分钟（默认 30 分钟）。
    raw_timeout = raw_prefs.get("totp_idle_timeout_minutes", 30)
    try:
        totp_idle_timeout_minutes = max(0, min(10080, int(raw_timeout)))
    except (TypeError, ValueError):
        totp_idle_timeout_minutes = 30

    ui_prefs = UiPreferences.model_validate(raw_prefs)
    return SettingsResponse(
        email=user.email,
        base_currency=user.base_currency,
        timezone=user.timezone,
        totp_enabled=user.totp_enabled,
        totp_idle_timeout_minutes=totp_idle_timeout_minutes,
        has_shortcut_token=bool(user.shortcut_token_hash),
        ui_preferences=ui_prefs,
        ai_config=ai_public,
    )


@router.get("", response_model=SettingsResponse, operation_id="getSettings")
async def get_settings_endpoint(
    current_user: User = Depends(get_current_user),
) -> SettingsResponse:
    return _build_settings_response(current_user)


# 增量更新用户设置：ui_preferences 合并写回，AI API Key 经 AES-GCM 加密或显式清空。
@router.patch("", response_model=SettingsResponse, operation_id="updateSettings")
async def update_settings_endpoint(
    payload: SettingsUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SettingsResponse:
    if payload.base_currency is not None:
        current_user.base_currency = payload.base_currency.upper()
    if payload.timezone is not None:
        current_user.timezone = payload.timezone
    if payload.ui_preferences is not None or payload.totp_idle_timeout_minutes is not None:
        merged_prefs = dict(current_user.ui_preferences or {})
        if payload.ui_preferences is not None:
            merged_prefs.update(payload.ui_preferences.model_dump())
        if payload.totp_idle_timeout_minutes is not None:
            merged_prefs["totp_idle_timeout_minutes"] = payload.totp_idle_timeout_minutes
        current_user.ui_preferences = merged_prefs
    if payload.ai_config is not None:
        existing = dict(current_user.ai_config_enc or {})
        if payload.ai_config.base_url is not None:
            existing["base_url"] = payload.ai_config.base_url.strip()
        if payload.ai_config.text_model is not None:
            existing["text_model"] = payload.ai_config.text_model.strip()
        if payload.ai_config.vision_model is not None:
            existing["vision_model"] = payload.ai_config.vision_model.strip()
        if payload.ai_config.clear_api_key:
            existing.pop("api_key_enc", None)
        elif payload.ai_config.api_key is not None and payload.ai_config.api_key.strip():
            existing["api_key_enc"] = encrypt_secret(payload.ai_config.api_key.strip())
        current_user.ai_config_enc = existing

    await db.commit()
    await db.refresh(current_user)
    return _build_settings_response(current_user)


# 轮换快捷记账 Webhook Token：库中仅持久化 SHA-256 哈希，明文只在本次响应返回一次。
@router.post(
    "/shortcut-token",
    response_model=ShortcutTokenResponse,
    operation_id="rotateShortcutToken",
)
async def rotate_shortcut_token(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ShortcutTokenResponse:
    raw_token = generate_opaque_token(prefix="ol_sc_")
    current_user.shortcut_token_hash = sha256_hex(raw_token)
    await db.commit()
    return ShortcutTokenResponse(
        token=raw_token,
        message="快捷记账 Webhook Token 已生成，仅展示这一次，请妥善保存。",
    )
