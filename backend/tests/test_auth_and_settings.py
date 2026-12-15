import uuid

import pyotp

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
from app.db.models.user import User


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
