import uuid

import pyotp
import pytest
from httpx import ASGITransport, AsyncClient

from app.api.v1.auth import REFRESH_COOKIE_NAME
from app.api.v1.settings import _build_settings_response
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
    mask_secret,
    sha256_hex,
    verify_password,
    verify_totp_code,
)
from app.db.models.user import RefreshToken, User
from app.db.session import get_db
from app.main import app


def test_argon2id_password_hashing() -> None:
    hashed = hash_password("OneLedger#2026")
    assert hashed.startswith("$argon2id$")
    assert verify_password("OneLedger#2026", hashed) is True
    assert verify_password("wrong-password", hashed) is False


def test_aes_gcm_secret_roundtrip_and_masking() -> None:
    raw_key = "sk-proj-1234567890abcdef"
    enc1 = encrypt_secret(raw_key)
    enc2 = encrypt_secret(raw_key)
    assert enc1 != enc2  # random 12-byte nonce
    assert decrypt_secret(enc1) == raw_key
    assert mask_secret(raw_key) == "sk-****cdef"
    assert mask_secret("short") == "****"
    assert mask_secret(None) is None


def test_jwt_access_and_totp_pending_type_isolation() -> None:
    uid = str(uuid.uuid4())
    access, ttl = create_access_token(uid)
    pending = create_totp_pending_token(uid)
    assert ttl > 0
    assert decode_token(access, expected_type="access") == uid
    assert decode_token(access, expected_type="totp_pending") is None
    assert decode_token(pending, expected_type="totp_pending") == uid
    assert decode_token(pending, expected_type="access") is None


def test_totp_generation_and_verification() -> None:
    secret = generate_totp_secret()
    uri = build_totp_uri(secret, "owner@oneledger.local")
    assert "otpauth://totp/" in uri
    assert "OneLedger" in uri
    valid_code = pyotp.TOTP(secret).now()
    assert verify_totp_code(secret, valid_code) is True
    assert verify_totp_code(secret, "000000") is False


def test_settings_response_masks_ai_key_and_never_leaks_plaintext() -> None:
    raw_key = "sk-deepseek-super-secret-9988"
    user = User(
        id=uuid.uuid4(),
        email="owner@oneledger.local",
        password_hash="hash",
        base_currency="CNY",
        timezone="Asia/Shanghai",
        totp_enabled=False,
        ui_preferences={"theme": "stripe", "color_mode": "light", "pnl_color_scheme": "global"},
        ai_config_enc={
            "base_url": "https://api.deepseek.com/v1",
            "text_model": "deepseek-chat",
            "vision_model": "gpt-4o-mini",
            "api_key_enc": encrypt_secret(raw_key),
        },
        shortcut_token_hash=sha256_hex(generate_opaque_token("ol_sc_")),
    )
    resp = _build_settings_response(user)
    dumped = resp.model_dump_json()
    assert raw_key not in dumped
    assert resp.ai_config.has_api_key is True
    assert resp.ai_config.api_key_masked == "sk-****9988"
    assert resp.has_shortcut_token is True
    assert resp.ui_preferences.theme == "stripe"
    assert resp.totp_idle_timeout_minutes == 30


def test_totp_trust_token_isolation_and_idle_timeout_override() -> None:
    uid = str(uuid.uuid4())
    trust = create_totp_trust_token(uid, expire_minutes=30)
    assert decode_token(trust, expected_type="totp_trust") == uid
    assert decode_token(trust, expected_type="access") is None
    assert decode_token(trust, expected_type="totp_pending") is None

    user = User(
        id=uuid.uuid4(),
        email="owner@oneledger.local",
        password_hash="hash",
        base_currency="CNY",
        timezone="Asia/Shanghai",
        totp_enabled=True,
        ui_preferences={
            "theme": "linear",
            "color_mode": "dark",
            "pnl_color_scheme": "cn",
            "totp_idle_timeout_minutes": 60,
        },
    )
    resp = _build_settings_response(user)
    assert resp.totp_idle_timeout_minutes == 60


class _FakeScalarResult:
    def __init__(self, value: object | None) -> None:
        self._value = value

    def scalar_one_or_none(self) -> object | None:
        return self._value


class _FakeAuthSession:
    def __init__(self, user: User) -> None:
        self.user = user
        self.tokens: dict[str, RefreshToken] = {}

    def add(self, obj: object) -> None:
        if isinstance(obj, RefreshToken):
            self.tokens[obj.token_hash] = obj

    async def commit(self) -> None:
        return None

    async def get(self, model: type[object], ident: object) -> object | None:
        if model is User and ident == self.user.id:
            return self.user
        return None

    async def execute(self, stmt: object) -> _FakeScalarResult:
        params = stmt.compile().params  # type: ignore[attr-defined]
        sql = str(stmt)
        if "FROM users" in sql:
            email = next(iter(params.values()), None)
            return _FakeScalarResult(self.user if email == self.user.email else None)
        if "FROM refresh_tokens" in sql:
            token_hash = next(iter(params.values()), None)
            return _FakeScalarResult(self.tokens.get(str(token_hash)))
        return _FakeScalarResult(None)


@pytest.mark.asyncio
async def test_web_and_mobile_refresh_token_flows() -> None:
    user = User(
        id=uuid.uuid4(),
        email="owner@oneledger.local",
        password_hash=hash_password("OneLedger#2026"),
        base_currency="CNY",
        timezone="Asia/Shanghai",
        totp_enabled=False,
        ui_preferences={},
    )
    fake_db = _FakeAuthSession(user)

    async def _override_db():
        yield fake_db

    app.dependency_overrides[get_db] = _override_db
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as client:
            # 1) Web login: HttpOnly cookie set, JSON refresh_token stays null
            web_login = await client.post(
                "/api/v1/auth/login",
                json={"email": user.email, "password": "OneLedger#2026"},
            )
            assert web_login.status_code == 200
            web_body = web_login.json()
            assert web_body["access_token"]
            assert web_body["refresh_token"] is None
            web_cookie = web_login.cookies.get(REFRESH_COOKIE_NAME)
            assert web_cookie and web_cookie.startswith("ol_rt_")

            # 2) Web empty-body refresh using cookie stays compatible
            web_refresh = await client.post(
                "/api/v1/auth/refresh",
                cookies={REFRESH_COOKIE_NAME: web_cookie},
            )
            assert web_refresh.status_code == 200
            assert web_refresh.json()["refresh_token"] is None

            # 3) Mobile login: returns ol_rt_* token in JSON & stores only SHA-256 hash
            client.cookies.clear()
            mob_login = await client.post(
                "/api/v1/auth/login",
                headers={"X-Client-Type": "mobile"},
                json={"email": user.email, "password": "OneLedger#2026"},
            )
            assert mob_login.status_code == 200
            rt1 = mob_login.json()["refresh_token"]
            assert rt1 and rt1.startswith("ol_rt_")
            assert REFRESH_COOKIE_NAME not in mob_login.cookies
            assert rt1 not in fake_db.tokens
            assert sha256_hex(rt1) in fake_db.tokens

            # 4) Mobile refresh via JSON body rotates old token
            mob_refresh_1 = await client.post(
                "/api/v1/auth/refresh",
                headers={"X-Client-Type": "mobile"},
                json={"refresh_token": rt1},
            )
            assert mob_refresh_1.status_code == 200
            rt2 = mob_refresh_1.json()["refresh_token"]
            assert rt2 and rt2 != rt1

            # Old token reuse rejected
            stale_refresh = await client.post(
                "/api/v1/auth/refresh",
                headers={"X-Client-Type": "mobile"},
                json={"refresh_token": rt1},
            )
            assert stale_refresh.status_code == 401

            # 5) Mobile refresh via X-Refresh-Token header succeeds & rotates
            mob_refresh_2 = await client.post(
                "/api/v1/auth/refresh",
                headers={"X-Refresh-Token": rt2},
            )
            assert mob_refresh_2.status_code == 200
            rt3 = mob_refresh_2.json()["refresh_token"]
            assert rt3 and rt3 != rt2

            # 6) Mobile logout revokes token so subsequent refresh returns 401
            mob_logout = await client.post(
                "/api/v1/auth/logout",
                json={"refresh_token": rt3},
            )
            assert mob_logout.status_code == 200
            after_logout = await client.post(
                "/api/v1/auth/refresh",
                json={"refresh_token": rt3},
            )
            assert after_logout.status_code == 401
    finally:
        app.dependency_overrides.pop(get_db, None)
