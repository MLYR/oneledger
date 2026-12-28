"""认证与会话接口：系统首次初始化、登录、令牌轮换刷新、退出及 TOTP 二次验证管理。"""

import uuid
from datetime import UTC, datetime, timedelta

from fastapi import APIRouter, Body, Cookie, Depends, Header, HTTPException, Response, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.core.security import (
    build_totp_uri,
    create_access_token,
    create_totp_pending_token,
    create_totp_trust_token,
    decode_token,
    decrypt_secret,
    encrypt_secret,
    generate_opaque_token,
    generate_totp_secret,
    hash_password,
    sha256_hex,
    verify_password,
    verify_totp_code,
)
from app.db.models.user import RefreshToken, User
from app.db.session import get_db
from app.schemas.auth import (
    AuthStatusResponse,
    AuthTokenResponse,
    LoginRequest,
    MessageResponse,
    RefreshTokenRequest,
    SetupRequest,
    TotpCodeRequest,
    TotpSetupResponse,
    TotpVerifyRequest,
    UserBrief,
)
from app.services.ledger import seed_default_categories
from app.services.system_logs import record_audit_event

router = APIRouter(prefix="/auth", tags=["auth"])

REFRESH_COOKIE_NAME = "oneledger_refresh_token"
TOTP_TRUST_COOKIE_NAME = "oneledger_totp_trust"
CLIENT_TYPE_HEADER = "X-Client-Type"
REFRESH_TOKEN_HEADER = "X-Refresh-Token"


def _is_mobile_client(client_type: str | None) -> bool:
    return (client_type or "").strip().lower() == "mobile"


# 解析 Refresh Token 来源，返回 (token, 是否非 Cookie 来源)；
# 优先级：JSON 请求体 -> X-Refresh-Token 请求头 -> HttpOnly Cookie。
def _resolve_refresh_token(
    payload: RefreshTokenRequest | None,
    header_token: str | None,
    cookie_token: str | None,
) -> tuple[str | None, bool]:
    body_token = payload.refresh_token.strip() if payload and payload.refresh_token else None
    if body_token:
        return body_token, True
    if header_token and header_token.strip():
        return header_token.strip(), True
    if cookie_token:
        return cookie_token, False
    return None, False


# 读取用户 TOTP 空闲免验证时长（分钟），钳制在 [0, 10080]；0 表示每次登录均需验证。
def _get_totp_idle_timeout(user: User) -> int:
    raw = (user.ui_preferences or {}).get("totp_idle_timeout_minutes", 30)
    try:
        return max(0, min(10080, int(raw)))
    except (TypeError, ValueError):
        return 30


# 签发或清除 TOTP 信任 Cookie（仅作用域 /api/v1/auth，生产环境强制 Secure）。
def _set_totp_trust_cookie(response: Response, user: User) -> None:
    timeout_minutes = _get_totp_idle_timeout(user)
    if timeout_minutes <= 0:
        response.delete_cookie(key=TOTP_TRUST_COOKIE_NAME, path="/api/v1/auth")
        return
    settings = get_settings()
    trust_token = create_totp_trust_token(str(user.id), timeout_minutes)
    response.set_cookie(
        key=TOTP_TRUST_COOKIE_NAME,
        value=trust_token,
        httponly=True,
        secure=settings.app_env == "production",
        samesite="lax",
        max_age=timeout_minutes * 60,
        path="/api/v1/auth",
    )


def _has_valid_totp_trust(cookie_val: str | None, user: User) -> bool:
    if not cookie_val or _get_totp_idle_timeout(user) <= 0:
        return False
    sub = decode_token(cookie_val, expected_type="totp_trust")
    return sub == str(user.id)


def _user_brief(user: User) -> UserBrief:
    return UserBrief(
        id=user.id,
        email=user.email,
        base_currency=user.base_currency,
        timezone=user.timezone,
        totp_enabled=user.totp_enabled,
        totp_idle_timeout_minutes=_get_totp_idle_timeout(user),
    )


# 签发访问令牌与不透明刷新令牌（库内仅存 SHA-256 哈希）；
# 移动端通过响应体回传 refresh_token，Web 端写入 HttpOnly Cookie。
async def _issue_session(
    user: User,
    response: Response,
    db: AsyncSession,
    *,
    include_refresh_token: bool = False,
) -> AuthTokenResponse:
    settings = get_settings()
    access_token, expires_in = create_access_token(str(user.id))
    raw_refresh = generate_opaque_token(prefix="ol_rt_")
    expires_at = datetime.now(UTC) + timedelta(days=settings.jwt_refresh_token_expire_days)

    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=sha256_hex(raw_refresh),
            expires_at=expires_at,
        )
    )
    await db.commit()

    if not include_refresh_token:
        response.set_cookie(
            key=REFRESH_COOKIE_NAME,
            value=raw_refresh,
            httponly=True,
            secure=settings.app_env == "production",
            samesite="lax",
            max_age=settings.jwt_refresh_token_expire_days * 86400,
            path="/api/v1/auth",
        )
    return AuthTokenResponse(
        access_token=access_token,
        refresh_token=raw_refresh if include_refresh_token else None,
        expires_in=expires_in,
        totp_required=False,
        user=_user_brief(user),
    )


@router.get("/status", response_model=AuthStatusResponse, operation_id="getAuthStatus")
async def get_auth_status(db: AsyncSession = Depends(get_db)) -> AuthStatusResponse:
    count = await db.scalar(select(func.count(User.id)))
    return AuthStatusResponse(initialized=bool(count and count > 0))


# 首次初始化管理员账号并播种默认收支分类；已存在任意用户时返回 409。
@router.post(
    "/setup",
    response_model=AuthTokenResponse,
    status_code=status.HTTP_201_CREATED,
    operation_id="setupAdmin",
)
async def setup_admin(
    payload: SetupRequest,
    response: Response,
    x_client_type: str | None = Header(default=None, alias=CLIENT_TYPE_HEADER),
    db: AsyncSession = Depends(get_db),
) -> AuthTokenResponse:
    count = await db.scalar(select(func.count(User.id)))
    if count and count > 0:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"code": "ALREADY_INITIALIZED", "message": "系统已完成初始化", "details": {}},
        )

    user = User(
        email=payload.email.strip().lower(),
        password_hash=hash_password(payload.password),
        base_currency=payload.base_currency.upper(),
        timezone=payload.timezone,
    )
    db.add(user)
    await db.flush()
    await seed_default_categories(db, user.id)
    return await _issue_session(
        user, response, db, include_refresh_token=_is_mobile_client(x_client_type)
    )


# 邮箱密码登录：移动端始终强制 TOTP，Web 端在信任 Cookie 有效期内可续期免验。
@router.post("/login", response_model=AuthTokenResponse, operation_id="login")
async def login(
    payload: LoginRequest,
    response: Response,
    totp_trust_cookie: str | None = Cookie(default=None, alias=TOTP_TRUST_COOKIE_NAME),
    x_client_type: str | None = Header(default=None, alias=CLIENT_TYPE_HEADER),
    db: AsyncSession = Depends(get_db),
) -> AuthTokenResponse:
    email = payload.email.strip().lower()
    result = await db.execute(select(User).where(User.email == email))
    user = result.scalar_one_or_none()
    if not user or not verify_password(payload.password, user.password_hash):
        record_audit_event(
            category="security",
            level="WARNING",
            logger_name="app.api.v1.auth",
            message=f"账号登录失败（邮箱或密码错误）：{email}",
            context={
                "email": email,
                "client_type": "mobile" if _is_mobile_client(x_client_type) else "web",
            },
        )
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "INVALID_CREDENTIALS", "message": "邮箱或密码错误", "details": {}},
        )

    is_mobile = _is_mobile_client(x_client_type)
    if user.totp_enabled and user.totp_secret_enc:
        if not is_mobile and _has_valid_totp_trust(totp_trust_cookie, user):
            _set_totp_trust_cookie(response, user)
            record_audit_event(
                category="security",
                level="INFO",
                user_id=user.id,
                logger_name="app.api.v1.auth",
                message=f"账号登录成功（Web 信任设备免 2FA）：{email}",
                context={"client_type": "web"},
            )
            return await _issue_session(user, response, db, include_refresh_token=False)
        return AuthTokenResponse(
            totp_required=True,
            pending_token=create_totp_pending_token(str(user.id)),
        )

    record_audit_event(
        category="security",
        level="INFO",
        user_id=user.id,
        logger_name="app.api.v1.auth",
        message=f"账号登录成功：{email}",
        context={"client_type": "mobile" if is_mobile else "web"},
    )
    return await _issue_session(user, response, db, include_refresh_token=is_mobile)


@router.post("/totp/verify", response_model=AuthTokenResponse, operation_id="verifyTotpLogin")
async def verify_totp_login(
    payload: TotpVerifyRequest,
    response: Response,
    x_client_type: str | None = Header(default=None, alias=CLIENT_TYPE_HEADER),
    db: AsyncSession = Depends(get_db),
) -> AuthTokenResponse:
    sub = decode_token(payload.pending_token, expected_type="totp_pending")
    if not sub:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "code": "INVALID_PENDING_TOKEN",
                "message": "二次验证会话已过期",
                "details": {},
            },
        )
    user = await db.get(User, uuid.UUID(sub))
    if not user or not user.totp_enabled or not user.totp_secret_enc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "TOTP_NOT_ENABLED", "message": "未启用二次验证", "details": {}},
        )
    secret = decrypt_secret(user.totp_secret_enc)
    if not verify_totp_code(secret, payload.code):
        record_audit_event(
            category="security",
            level="WARNING",
            user_id=user.id,
            logger_name="app.api.v1.auth",
            message=f"TOTP 二次验证失败：{user.email}",
            context={"client_type": "mobile" if _is_mobile_client(x_client_type) else "web"},
        )
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "INVALID_TOTP_CODE", "message": "动态验证码错误", "details": {}},
        )
    is_mobile = _is_mobile_client(x_client_type)
    if not is_mobile:
        _set_totp_trust_cookie(response, user)
    record_audit_event(
        category="security",
        level="INFO",
        user_id=user.id,
        logger_name="app.api.v1.auth",
        message=f"TOTP 二次验证登录成功：{user.email}",
        context={"client_type": "mobile" if is_mobile else "web"},
    )
    return await _issue_session(user, response, db, include_refresh_token=is_mobile)


@router.post("/totp/unlock", response_model=MessageResponse, operation_id="unlockTotpSession")
async def unlock_totp_session(
    payload: TotpCodeRequest,
    response: Response,
    current_user: User = Depends(get_current_user),
) -> MessageResponse:
    if not current_user.totp_enabled or not current_user.totp_secret_enc:
        return MessageResponse(message="当前未启用二次验证")
    secret = decrypt_secret(current_user.totp_secret_enc)
    if not verify_totp_code(secret, payload.code):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "INVALID_TOTP_CODE", "message": "动态验证码错误", "details": {}},
        )
    _set_totp_trust_cookie(response, current_user)
    return MessageResponse(message="二次验证已解锁")


# 刷新令牌采用轮换机制：每次使用后立即将旧记录标记 revoked_at 并签发新会话。
@router.post("/refresh", response_model=AuthTokenResponse, operation_id="refreshToken")
async def refresh_token(
    response: Response,
    payload: RefreshTokenRequest | None = Body(default=None),
    x_refresh_token: str | None = Header(default=None, alias=REFRESH_TOKEN_HEADER),
    x_client_type: str | None = Header(default=None, alias=CLIENT_TYPE_HEADER),
    refresh_cookie: str | None = Cookie(default=None, alias=REFRESH_COOKIE_NAME),
    totp_trust_cookie: str | None = Cookie(default=None, alias=TOTP_TRUST_COOKIE_NAME),
    db: AsyncSession = Depends(get_db),
) -> AuthTokenResponse:
    raw_token, from_non_cookie = _resolve_refresh_token(payload, x_refresh_token, refresh_cookie)
    if not raw_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "MISSING_REFRESH_TOKEN", "message": "缺少刷新令牌", "details": {}},
        )

    token_hash = sha256_hex(raw_token)
    result = await db.execute(select(RefreshToken).where(RefreshToken.token_hash == token_hash))
    stored = result.scalar_one_or_none()
    now = datetime.now(UTC)
    if not stored or stored.revoked_at is not None or stored.expires_at <= now:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "code": "INVALID_REFRESH_TOKEN",
                "message": "刷新令牌无效或已过期",
                "details": {},
            },
        )

    user = await db.get(User, stored.user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "USER_NOT_FOUND", "message": "用户不存在", "details": {}},
        )

    include_refresh_token = _is_mobile_client(x_client_type) or from_non_cookie
    stored.revoked_at = now
    if not include_refresh_token and user.totp_enabled and _has_valid_totp_trust(
        totp_trust_cookie, user
    ):
        _set_totp_trust_cookie(response, user)
    return await _issue_session(user, response, db, include_refresh_token=include_refresh_token)


@router.post("/logout", response_model=MessageResponse, operation_id="logout")
async def logout(
    response: Response,
    payload: RefreshTokenRequest | None = Body(default=None),
    x_refresh_token: str | None = Header(default=None, alias=REFRESH_TOKEN_HEADER),
    refresh_cookie: str | None = Cookie(default=None, alias=REFRESH_COOKIE_NAME),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    raw_token, _ = _resolve_refresh_token(payload, x_refresh_token, refresh_cookie)
    if raw_token:
        token_hash = sha256_hex(raw_token)
        result = await db.execute(select(RefreshToken).where(RefreshToken.token_hash == token_hash))
        stored = result.scalar_one_or_none()
        if stored and stored.revoked_at is None:
            stored.revoked_at = datetime.now(UTC)
            await db.commit()
    response.delete_cookie(key=REFRESH_COOKIE_NAME, path="/api/v1/auth")
    return MessageResponse(message="已退出登录")


# 写入新的加密 TOTP 密钥但保持 totp_enabled=False，需 /totp/confirm 校验通过才正式启用。
@router.post("/totp/setup", response_model=TotpSetupResponse, operation_id="setupTotp")
async def setup_totp(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TotpSetupResponse:
    secret = generate_totp_secret()
    current_user.totp_secret_enc = encrypt_secret(secret)
    current_user.totp_enabled = False
    await db.commit()
    return TotpSetupResponse(secret=secret, otpauth_uri=build_totp_uri(secret, current_user.email))


@router.post("/totp/confirm", response_model=MessageResponse, operation_id="confirmTotp")
async def confirm_totp(
    payload: TotpCodeRequest,
    response: Response,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    if not current_user.totp_secret_enc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "code": "TOTP_NOT_INITIALIZED",
                "message": "请先生成二次验证密钥",
                "details": {},
            },
        )
    secret = decrypt_secret(current_user.totp_secret_enc)
    if not verify_totp_code(secret, payload.code):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "INVALID_TOTP_CODE", "message": "动态验证码错误", "details": {}},
        )
    current_user.totp_enabled = True
    await db.commit()
    _set_totp_trust_cookie(response, current_user)
    return MessageResponse(message="已开启 TOTP 二次验证")


@router.post("/totp/disable", response_model=MessageResponse, operation_id="disableTotp")
async def disable_totp(
    payload: TotpCodeRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    if not current_user.totp_enabled or not current_user.totp_secret_enc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "TOTP_NOT_ENABLED", "message": "当前未开启二次验证", "details": {}},
        )
    secret = decrypt_secret(current_user.totp_secret_enc)
    if not verify_totp_code(secret, payload.code):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"code": "INVALID_TOTP_CODE", "message": "动态验证码错误", "details": {}},
        )
    current_user.totp_enabled = False
    current_user.totp_secret_enc = None
    await db.commit()
    return MessageResponse(message="已关闭 TOTP 二次验证")
