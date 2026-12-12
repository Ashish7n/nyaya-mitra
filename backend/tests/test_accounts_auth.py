"""Comprehensive PostgreSQL, OAuth, RS256 JWT, concurrency, and account lifecycle tests."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import sqlite3
import sys
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import jwt
import pytest
from alembic import command
from alembic.config import Config
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from sqlalchemy import delete, select, text

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from account_models import (  # noqa: E402
    AccountDeletionRequest,
    AuthIdentity,
    SecurityEvent,
    User,
    UserPreference,
    UserSession,
)
from account_service import finalize_user_deletion_idempotent, suspend_user_account  # noqa: E402
from api_v1_routes import (  # noqa: E402
    AuthRateLimiter,
    get_google_verifier_dependency,
    get_rate_limiter,
)
from auth_config import AuthConfigurationError, AuthSettings, get_auth_settings  # noqa: E402
from google_oauth import GoogleTokenVerificationError, verify_google_id_token  # noqa: E402
from jwt_tokens import (  # noqa: E402
    TokenValidationError,
    create_access_token,
    decode_access_token,
    hash_refresh_token,
)
from main import app  # noqa: E402
from pg_database import get_pg_engine, get_pg_session_factory, load_backend_env  # noqa: E402

TEST_GOOGLE_CLIENT_ID = "test-web-client-12345.apps.googleusercontent.com"


def _ensure_staging_env() -> None:
    load_backend_env()
    env = os.getenv("ENVIRONMENT", "").strip().lower()
    if env != "staging":
        raise RuntimeError(
            f"Refusing to run destructive staging account tests in ENVIRONMENT='{env}'."
        )


def _reset_staging_accounts_and_sequence() -> None:
    """Clean test rows and reset NM sequence back to 300 in staging only."""
    _ensure_staging_env()
    SessionFactory = get_pg_session_factory()
    with SessionFactory() as db:
        db.execute(delete(AccountDeletionRequest))
        db.execute(delete(SecurityEvent))
        db.execute(delete(UserSession))
        db.execute(delete(AuthIdentity))
        db.execute(delete(UserPreference))
        db.execute(delete(User))
        db.execute(text("ALTER SEQUENCE nm_account_id_seq RESTART WITH 300"))
        db.commit()


@pytest.fixture(scope="session", autouse=True)
def verify_clean_migration_cycle():
    """Verify Alembic migrations run cleanly from empty DB -> head -> base -> head."""
    _ensure_staging_env()
    alembic_cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    alembic_cfg.set_main_option("script_location", str(BACKEND_DIR / "alembic"))

    command.downgrade(alembic_cfg, "base")
    command.upgrade(alembic_cfg, "head")
    yield
    _reset_staging_accounts_and_sequence()


@pytest.fixture(autouse=True)
def isolated_staging_db():
    yield
    _reset_staging_accounts_and_sequence()


@pytest.fixture
def staging_auth_settings() -> AuthSettings:
    base = get_auth_settings()
    return AuthSettings(
        environment="staging",
        google_client_ids=(TEST_GOOGLE_CLIENT_ID,),
        jwt_private_key_path=base.jwt_private_key_path,
        jwt_public_key_path=base.jwt_public_key_path,
        jwt_private_key_pem=base.jwt_private_key_pem,
        jwt_public_key_pem=base.jwt_public_key_pem,
        jwt_issuer=base.jwt_issuer,
        jwt_audience=base.jwt_audience,
        access_token_expire_minutes=15,
        refresh_token_expire_days=30,
        deletion_reauth_max_age_seconds=300,
    )


def _make_fake_google_verifier(claims_by_token: dict[str, dict[str, Any]]):
    def _verify(token: str, _request: Any, audience: str) -> dict[str, Any]:
        if token not in claims_by_token:
            raise ValueError("Invalid token")
        claims = dict(claims_by_token[token])
        exp = claims.get("exp")
        if exp is not None and int(exp) < int(time.time()):
            raise ValueError("Token expired")
        if claims.get("aud") != audience:
            raise ValueError("Wrong audience")
        return claims

    return _verify


def _build_test_client(
    settings: AuthSettings,
    claims_by_token: dict[str, dict[str, Any]],
    *,
    rate_limit_max: int = 200,
) -> TestClient:
    verifier = _make_fake_google_verifier(claims_by_token)
    limiter = AuthRateLimiter(max_requests=rate_limit_max, window_seconds=60)
    app.dependency_overrides[get_auth_settings] = lambda: settings
    app.dependency_overrides[get_google_verifier_dependency] = lambda: verifier
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    return TestClient(app)


@pytest.fixture(autouse=True)
def clear_dependency_overrides():
    yield
    app.dependency_overrides.clear()


def _valid_claims(
    *,
    sub: str = "google-sub-001",
    email: str = "tester@example.com",
    name: str = "Asha Rao",
    email_verified: bool = True,
    aud: str = TEST_GOOGLE_CLIENT_ID,
    iss: str = "https://accounts.google.com",
    exp_offset: int = 3600,
    iat_offset: int = 0,
) -> dict[str, Any]:
    now = int(time.time())
    return {
        "iss": iss,
        "aud": aud,
        "sub": sub,
        "email": email,
        "email_verified": email_verified,
        "name": name,
        "iat": now + iat_offset,
        "auth_time": now + iat_offset,
        "exp": now + exp_offset,
    }


# ---------------------------------------------------------------------------
# 1. Google ID Token Cryptographic Verification Tests (Real google-auth JWKS)
# ---------------------------------------------------------------------------


def test_real_google_auth_cryptographic_jwks_verification(staging_auth_settings):
    """Exercise google.oauth2.id_token.verify_oauth2_token against real RS256 JWK certs."""
    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    priv_pem = priv.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )
    jwk_dict = json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(priv.public_key()))
    jwk_dict["kid"] = "google-test-kid-1"
    jwk_dict["use"] = "sig"
    jwk_dict["alg"] = "RS256"
    jwks_body = json.dumps({"keys": [jwk_dict]}).encode("utf-8")

    class _FakeResp:
        status = 200
        headers = {"cache-control": "max-age=300"}
        data = jwks_body

    class _FakeRequest:
        def __call__(self, url, method="GET", body=None, headers=None, timeout=None, **kw):
            return _FakeResp()

    now = int(time.time())
    signed_token = jwt.encode(
        {
            "iss": "https://accounts.google.com",
            "aud": TEST_GOOGLE_CLIENT_ID,
            "sub": "real-rsa-sub-99",
            "email": "RealUser@Example.COM",
            "email_verified": True,
            "name": "Ravi Teja",
            "iat": now,
            "exp": now + 600,
        },
        priv_pem,
        algorithm="RS256",
        headers={"kid": "google-test-kid-1"},
    )

    verified = verify_google_id_token(
        signed_token,
        staging_auth_settings,
        transport_request=_FakeRequest(),
    )
    assert verified.subject == "real-rsa-sub-99"
    assert verified.email == "realuser@example.com"
    assert verified.display_name == "Ravi Teja"

    # Reject wrong audience via real google-auth path
    bad_aud_settings = AuthSettings(
        **{
            **staging_auth_settings.__dict__,
            "google_client_ids": ("different-client-id.apps.googleusercontent.com",),
        }
    )
    with pytest.raises(GoogleTokenVerificationError):
        verify_google_id_token(
            signed_token, bad_aud_settings, transport_request=_FakeRequest()
        )

    # Reject expired token via real google-auth path
    expired_token = jwt.encode(
        {
            "iss": "https://accounts.google.com",
            "aud": TEST_GOOGLE_CLIENT_ID,
            "sub": "real-rsa-sub-99",
            "email": "realuser@example.com",
            "email_verified": True,
            "iat": now - 4000,
            "exp": now - 10,
        },
        priv_pem,
        algorithm="RS256",
        headers={"kid": "google-test-kid-1"},
    )
    with pytest.raises(GoogleTokenVerificationError):
        verify_google_id_token(
            expired_token, staging_auth_settings, transport_request=_FakeRequest()
        )


def test_unconfigured_google_client_id_fails_closed(staging_auth_settings):
    unconfigured = AuthSettings(
        **{**staging_auth_settings.__dict__, "google_client_ids": ()}
    )
    app.dependency_overrides[get_auth_settings] = lambda: unconfigured
    client = TestClient(app)
    res = client.post(
        "/api/v1/auth/google", json={"id_token": "header.payload.signature"}
    )
    assert res.status_code == 503
    assert "GOOGLE_CLIENT_ID" in res.json()["detail"]

    with pytest.raises(AuthConfigurationError):
        unconfigured.require_google_client_ids()


# ---------------------------------------------------------------------------
# 2. Google OAuth Login, NM000300+ Sequence & Profile Rules
# ---------------------------------------------------------------------------


def test_google_auth_nm_sequence_and_identity_preservation(staging_auth_settings):
    tokens = {
        "tok.user1.v1": _valid_claims(
            sub="sub-user-1", email="User1@example.com", name="First User"
        ),
        "tok.user1.renamed": _valid_claims(
            sub="sub-user-1", email="changed1@example.com", name="Google Renamed"
        ),
        "tok.user2.v1": _valid_claims(
            sub="sub-user-2", email="user2@example.com", name="Second User"
        ),
        "tok.bad.issuer": _valid_claims(iss="https://evil.example.com"),
        "tok.unverified": _valid_claims(email_verified=False),
        "tok.expired": _valid_claims(exp_offset=-60),
    }
    client = _build_test_client(staging_auth_settings, tokens)

    # First user -> NM000300
    r1 = client.post("/api/v1/auth/google", json={"id_token": "tok.user1.v1"})
    assert r1.status_code == 200, r1.text
    b1 = r1.json()
    assert b1["is_new_account"] is True
    assert b1["user"]["public_user_id"] == "NM000300"
    assert b1["user"]["display_name"] == "First User"
    assert b1["user"]["email"] == "user1@example.com"
    assert b1["expires_in"] == 900

    # Refresh token stored hashed in Postgres (never raw)
    with get_pg_session_factory()() as db:
        sess = db.execute(select(UserSession)).scalars().all()
        assert len(sess) == 1
        assert sess[0].refresh_token_hash == hash_refresh_token(b1["refresh_token"])
        assert b1["refresh_token"] not in sess[0].refresh_token_hash

    # Returning Google sub with changed name & email -> retrieves NM000300, DOES NOT overwrite profile
    r1_again = client.post(
        "/api/v1/auth/google", json={"id_token": "tok.user1.renamed"}
    )
    assert r1_again.status_code == 200
    b1_again = r1_again.json()
    assert b1_again["is_new_account"] is False
    assert b1_again["user"]["public_user_id"] == "NM000300"
    assert b1_again["user"]["display_name"] == "First User"
    assert b1_again["user"]["email"] == "user1@example.com"

    # Second distinct Google sub -> NM000301
    r2 = client.post("/api/v1/auth/google", json={"id_token": "tok.user2.v1"})
    assert r2.status_code == 200
    assert r2.json()["user"]["public_user_id"] == "NM000301"

    # Invalid Google tokens rejected cleanly
    for bad_tok in ("tok.bad.issuer", "tok.unverified", "tok.expired", "tok.unknown"):
        bad_res = client.post("/api/v1/auth/google", json={"id_token": bad_tok})
        assert bad_res.status_code == 401


def test_concurrent_account_creation_and_duplicate_sub_race(staging_auth_settings):
    """Concurrent distinct and duplicate Google registrations produce unique NM IDs."""
    # Race two identical registrations for the same Google `sub`
    claims = {
        "hdr.dupusera.sig": _valid_claims(sub="dup-sub-999", email="dup@example.com", name="Dup"),
        "hdr.dupuserb.sig": _valid_claims(sub="dup-sub-999", email="dup@example.com", name="Dup"),
    }
    for i in range(5):
        claims[f"hdr.concurrent{i}.sig"] = _valid_claims(
            sub=f"concurrent-sub-{i}",
            email=f"c{i}@example.com",
            name=f"Concurrent {i}",
        )

    verifier = _make_fake_google_verifier(claims)
    limiter = AuthRateLimiter(max_requests=500, window_seconds=60)
    app.dependency_overrides[get_auth_settings] = lambda: staging_auth_settings
    app.dependency_overrides[get_google_verifier_dependency] = lambda: verifier
    app.dependency_overrides[get_rate_limiter] = lambda: limiter

    def _call_login(tok: str) -> dict[str, Any]:
        with TestClient(app) as c:
            res = c.post("/api/v1/auth/google", json={"id_token": tok})
            assert res.status_code == 200, res.text
            return res.json()

    barrier = threading.Barrier(2)

    def _raced_dup(tok: str) -> dict[str, Any]:
        barrier.wait(timeout=5)
        return _call_login(tok)

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_raced_dup, "hdr.dupusera.sig")
        f2 = pool.submit(_raced_dup, "hdr.dupuserb.sig")
        res_a, res_b = f1.result(), f2.result()

    assert res_a["user"]["public_user_id"] == res_b["user"]["public_user_id"]

    # Race 5 distinct users concurrently
    with ThreadPoolExecutor(max_workers=5) as pool:
        distinct_results = list(
            pool.map(_call_login, [f"hdr.concurrent{i}.sig" for i in range(5)])
        )

    nm_ids = [r["user"]["public_user_id"] for r in distinct_results]
    assert len(set(nm_ids)) == 5
    for nm in nm_ids:
        assert nm.startswith("NM") and nm != res_a["user"]["public_user_id"]


# ---------------------------------------------------------------------------
# 3. RS256 Token Security, Refresh Rotation, Reuse Detection & Session Isolation
# ---------------------------------------------------------------------------


def test_rs256_jwt_validation_rejects_tampered_wrong_claims(staging_auth_settings):
    now = datetime.now(timezone.utc)
    uid = uuid.uuid4()
    sid = uuid.uuid4()

    valid_tok, exp_sec = create_access_token(
        user_id=uid, session_id=sid, role="user", settings=staging_auth_settings, now=now
    )
    assert exp_sec == 900
    decoded = decode_access_token(valid_tok, staging_auth_settings)
    assert decoded.user_id == uid
    assert decoded.session_id == sid

    # Expired token rejected
    expired_tok, _ = create_access_token(
        user_id=uid,
        session_id=sid,
        role="user",
        settings=staging_auth_settings,
        now=now - timedelta(minutes=20),
    )
    with pytest.raises(TokenValidationError):
        decode_access_token(expired_tok, staging_auth_settings)

    # Wrong issuer / audience rejected
    wrong_issuer = AuthSettings(
        **{**staging_auth_settings.__dict__, "jwt_issuer": "other-issuer"}
    )
    with pytest.raises(TokenValidationError):
        decode_access_token(valid_tok, wrong_issuer)

    wrong_aud = AuthSettings(
        **{**staging_auth_settings.__dict__, "jwt_audience": "other-audience"}
    )
    with pytest.raises(TokenValidationError):
        decode_access_token(valid_tok, wrong_aud)

    # Crafted HS256 key-confusion attack signed using the raw RSA public key must be rejected
    def _b64url(raw: bytes) -> str:
        return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")

    hs_header = _b64url(json.dumps({"alg": "HS256", "typ": "JWT"}).encode("utf-8"))
    hs_payload = _b64url(
        json.dumps(
            {
                "iss": staging_auth_settings.jwt_issuer,
                "aud": staging_auth_settings.jwt_audience,
                "sub": str(uid),
                "sid": str(sid),
                "role": "user",
                "type": "access",
                "jti": str(uuid.uuid4()),
                "iat": int(now.timestamp()),
                "exp": int((now + timedelta(minutes=15)).timestamp()),
            }
        ).encode("utf-8")
    )
    signing_input = f"{hs_header}.{hs_payload}".encode("ascii")
    hs_sig = _b64url(
        hmac.new(
            staging_auth_settings.load_public_key_pem().encode("utf-8"),
            signing_input,
            hashlib.sha256,
        ).digest()
    )
    hs_tok = f"{hs_header}.{hs_payload}.{hs_sig}"
    with pytest.raises(TokenValidationError):
        decode_access_token(hs_tok, staging_auth_settings)


def test_refresh_rotation_reuse_detection_and_logout_lifecycle(staging_auth_settings):
    tokens = {
        "hdr.rotuser1.sig": _valid_claims(sub="rot-sub-1", email="rot@example.com", name="Rot User"),
        "hdr.otheruser2.sig": _valid_claims(sub="other-sub-2", email="other@example.com", name="Other"),
    }
    client = _build_test_client(staging_auth_settings, tokens)

    login1 = client.post(
        "/api/v1/auth/google",
        json={"id_token": "hdr.rotuser1.sig", "device_info": "Pixel 8 Android"},
    ).json()
    refresh_1 = login1["refresh_token"]
    access_1 = login1["access_token"]

    # Rotate 1 -> 2
    ref2_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_1})
    assert ref2_res.status_code == 200
    login2 = ref2_res.json()
    refresh_2 = login2["refresh_token"]
    access_2 = login2["access_token"]
    assert refresh_2 != refresh_1

    # Old rotated access token access_1 cannot keep hitting protected API once rotated
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {access_1}"}
        ).status_code
        == 401
    )

    # Reuse attack: replay already-rotated refresh_1 -> revokes entire family including refresh_2!
    reuse_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_1})
    assert reuse_res.status_code == 401

    assert (
        client.post(
            "/api/v1/auth/refresh", json={"refresh_token": refresh_2}
        ).status_code
        == 401
    )
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {access_2}"}
        ).status_code
        == 401
    )

    # Verify security_events recorded reuse detection
    with get_pg_session_factory()() as db:
        events = (
            db.execute(
                select(SecurityEvent).where(
                    SecurityEvent.event_type == "refresh_reuse_detected"
                )
            )
            .scalars()
            .all()
        )
        assert len(events) == 1

    # Multi-session isolation, single-session revoke, logout, logout-all
    s_a = client.post(
        "/api/v1/auth/google", json={"id_token": "hdr.rotuser1.sig", "device_info": "Device A"}
    ).json()
    s_b = client.post(
        "/api/v1/auth/google", json={"id_token": "hdr.rotuser1.sig", "device_info": "Device B"}
    ).json()
    s_other = client.post("/api/v1/auth/google", json={"id_token": "hdr.otheruser2.sig"}).json()

    sessions_resp = client.get(
        "/api/v1/users/me/sessions",
        headers={"Authorization": f"Bearer {s_a['access_token']}"},
    )
    assert sessions_resp.status_code == 200
    listed_ids = {s["session_id"] for s in sessions_resp.json()["sessions"]}
    assert listed_ids == {s_a["session_id"], s_b["session_id"]}

    # Cannot revoke another user's session
    cross_del = client.delete(
        f"/api/v1/users/me/sessions/{s_other['session_id']}",
        headers={"Authorization": f"Bearer {s_a['access_token']}"},
    )
    assert cross_del.status_code == 404

    # Logout current session A leaves B alive
    assert (
        client.post(
            "/api/v1/auth/logout",
            headers={"Authorization": f"Bearer {s_a['access_token']}"},
        ).status_code
        == 200
    )
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {s_a['access_token']}"}
        ).status_code
        == 401
    )
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {s_b['access_token']}"}
        ).status_code
        == 200
    )

    # Logout all from B revokes B too (leaving other user intact)
    lo_all = client.post(
        "/api/v1/auth/logout-all",
        headers={"Authorization": f"Bearer {s_b['access_token']}"},
    )
    assert lo_all.status_code == 200
    assert lo_all.json()["revoked_sessions"] >= 1
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {s_b['access_token']}"}
        ).status_code
        == 401
    )
    assert (
        client.get(
            "/api/v1/users/me",
            headers={"Authorization": f"Bearer {s_other['access_token']}"},
        ).status_code
        == 200
    )


def test_concurrent_refresh_allows_only_one_winner(staging_auth_settings):
    """Under concurrent /refresh calls with the same token, only one succeeds and no duplicate rotation occurs."""
    tokens = {"hdr.cruser1.sig": _valid_claims(sub="cr-sub-1", email="cr@example.com")}
    client = _build_test_client(staging_auth_settings, tokens)
    login = client.post("/api/v1/auth/google", json={"id_token": "hdr.cruser1.sig"}).json()
    refresh_tok = login["refresh_token"]

    barrier = threading.Barrier(2)

    def _race_refresh() -> int:
        barrier.wait(timeout=5)
        with TestClient(app) as c:
            return c.post("/api/v1/auth/refresh", json={"refresh_token": refresh_tok}).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_race_refresh)
        f2 = pool.submit(_race_refresh)
        statuses = sorted([f1.result(), f2.result()])

    assert statuses == [200, 401]


# ---------------------------------------------------------------------------
# 4. Profile Edit Restrictions, Account Suspension & Account Deletion
# ---------------------------------------------------------------------------


def test_profile_edit_blocks_immutable_fields(staging_auth_settings):
    tokens = {
        "hdr.profuser1.sig": _valid_claims(sub="prof-sub-1", email="prof@example.com", name="Initial Name")
    }
    client = _build_test_client(staging_auth_settings, tokens)
    auth = client.post("/api/v1/auth/google", json={"id_token": "hdr.profuser1.sig"}).json()
    headers = {"Authorization": f"Bearer {auth['access_token']}"}

    # Display name & preferred_language allowed
    patch_ok = client.patch(
        "/api/v1/users/me",
        headers=headers,
        json={"display_name": "Kiran Kumar", "preferred_language": "te"},
    )
    assert patch_ok.status_code == 200
    assert patch_ok.json()["display_name"] == "Kiran Kumar"
    assert patch_ok.json()["preferred_language"] == "te"
    assert patch_ok.json()["email"] == "prof@example.com"

    # Attempt to modify email, role, account_status, or public_user_id is rejected
    for forbidden_payload in (
        {"email": "hijack@example.com"},
        {"role": "admin"},
        {"account_status": "suspended"},
        {"public_user_id": "NM000001"},
        {"email_verified": False},
    ):
        res = client.patch("/api/v1/users/me", headers=headers, json=forbidden_payload)
        assert res.status_code == 422


def test_suspended_account_blocked_across_all_flows(staging_auth_settings):
    tokens = {
        "hdr.suspuser1.sig": _valid_claims(sub="susp-sub-1", email="susp@example.com", name="Susp")
    }
    client = _build_test_client(staging_auth_settings, tokens)
    auth = client.post("/api/v1/auth/google", json={"id_token": "hdr.suspuser1.sig"}).json()
    access_tok = auth["access_token"]
    refresh_tok = auth["refresh_token"]

    # Suspend user internally
    with get_pg_session_factory()() as db:
        user = db.execute(
            select(User).where(User.public_user_id == auth["user"]["public_user_id"])
        ).scalar_one()
        suspend_user_account(db, user_id=user.id, reason="policy_violation")

    # Old access token rejected (403 suspended)
    me_res = client.get(
        "/api/v1/users/me", headers={"Authorization": f"Bearer {access_tok}"}
    )
    assert me_res.status_code == 403

    # Refresh token rejected (401/403; revoked by suspension)
    ref_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_tok})
    assert ref_res.status_code in (401, 403)

    # New Google sign-in rejected (403)
    login_res = client.post("/api/v1/auth/google", json={"id_token": "hdr.suspuser1.sig"})
    assert login_res.status_code == 403


def test_account_deletion_requires_fresh_reauth_and_confirmation(staging_auth_settings):
    tokens = {
        "tok.del.init": _valid_claims(sub="del-sub-1", email="del@example.com", name="Delete Me"),
        "tok.del.stale": _valid_claims(
            sub="del-sub-1", email="del@example.com", iat_offset=-600
        ),
        "tok.del.other_user": _valid_claims(
            sub="del-sub-OTHER", email="other2@example.com"
        ),
        "tok.del.fresh": _valid_claims(sub="del-sub-1", email="del@example.com"),
    }
    client = _build_test_client(staging_auth_settings, tokens)
    auth = client.post("/api/v1/auth/google", json={"id_token": "tok.del.init"}).json()
    headers = {"Authorization": f"Bearer {auth['access_token']}"}
    original_nm = auth["user"]["public_user_id"]

    # Wrong confirmation rejected
    assert (
        client.request(
            "DELETE",
            "/api/v1/users/me",
            headers=headers,
            json={"google_id_token": "tok.del.fresh", "confirmation": "yes"},
        ).status_code
        == 400
    )

    # Stale Google ID token (>300s) rejected
    assert (
        client.request(
            "DELETE",
            "/api/v1/users/me",
            headers=headers,
            json={
                "google_id_token": "tok.del.stale",
                "confirmation": "DELETE MY ACCOUNT",
            },
        ).status_code
        == 401
    )

    # Another user's Google ID token rejected
    assert (
        client.request(
            "DELETE",
            "/api/v1/users/me",
            headers=headers,
            json={
                "google_id_token": "tok.del.other_user",
                "confirmation": "DELETE MY ACCOUNT",
            },
        ).status_code
        == 401
    )

    # Valid fresh reauth + explicit confirmation succeeds
    del_res = client.request(
        "DELETE",
        "/api/v1/users/me",
        headers=headers,
        json={
            "google_id_token": "tok.del.fresh",
            "confirmation": "DELETE MY ACCOUNT",
            "reason": "no_longer_needed",
        },
    )
    assert del_res.status_code == 200, del_res.text
    assert del_res.json()["retired_public_user_id"] == original_nm

    # Service-level deletion call is idempotent on already-deleted accounts
    with get_pg_session_factory()() as db:
        deleted_user = db.execute(
            select(User).where(User.public_user_id == original_nm)
        ).scalar_one()
        idem_id, idem_ts = finalize_user_deletion_idempotent(
            db,
            user=deleted_user,
            reauthenticated_at=datetime.now(timezone.utc),
        )
        assert idem_id == original_nm
        assert idem_ts is not None

    # Sessions & auth_identities revoked/unlinked; user row anonymized; deletion recorded
    with get_pg_session_factory()() as db:
        user_row = db.execute(
            select(User).where(User.public_user_id == original_nm)
        ).scalar_one()
        assert user_row.account_status == "deleted"
        assert user_row.display_name == "Deleted User"
        assert user_row.email.endswith("@anonymized.invalid")
        assert (
            db.execute(
                select(AuthIdentity).where(AuthIdentity.user_id == user_row.id)
            )
            .scalars()
            .all()
            == []
        )
        del_reqs = (
            db.execute(
                select(AccountDeletionRequest).where(
                    AccountDeletionRequest.user_id == user_row.id
                )
            )
            .scalars()
            .all()
        )
        assert len(del_reqs) == 1
        assert del_reqs[0].status == "completed"

    # Old token & refresh token immediately rejected post-deletion
    assert client.get("/api/v1/users/me", headers=headers).status_code == 403
    assert (
        client.post(
            "/api/v1/auth/refresh", json={"refresh_token": auth["refresh_token"]}
        ).status_code
        == 401
    )

    # Re-registering later with the same Google sub issues a NEW NM ID, never reusing deleted NM ID
    re_join = client.post("/api/v1/auth/google", json={"id_token": "tok.del.fresh"})
    assert re_join.status_code == 200
    assert re_join.json()["user"]["public_user_id"] != original_nm


# ---------------------------------------------------------------------------
# 5. Rate Limiting, Public Telugu Access, DB Separation & Integrity
# ---------------------------------------------------------------------------


def test_auth_rate_limiter_enforces_429(staging_auth_settings):
    tokens = {"hdr.rluser1.sig": _valid_claims(sub="rl-sub-1", email="rl@example.com")}
    client = _build_test_client(staging_auth_settings, tokens, rate_limit_max=3)

    for _ in range(3):
        assert (
            client.post("/api/v1/auth/google", json={"id_token": "hdr.rluser1.sig"}).status_code
            == 200
        )
    blocked = client.post("/api/v1/auth/google", json={"id_token": "hdr.rluser1.sig"})
    assert blocked.status_code == 429


def test_public_telugu_endpoints_and_postgres_sqlite_isolation():
    """Verify guest Telugu legal routes remain public and Postgres has no legal/bookmark tables."""
    client = TestClient(app)

    ch_res = client.get("/chapters/?act=bns")
    assert ch_res.status_code == 200
    assert ch_res.json()["total"] == 20
    assert ch_res.json()["chapters"][0]["heading_te"]

    te_res = client.get("/sections/103/language/te?act=bns")
    assert te_res.status_code == 200
    assert te_res.json()["language"] == "te"
    assert te_res.json()["text"]

    # Confirm Postgres contains ONLY expected account tables (no bookmarks, history, or legal tables)
    with get_pg_engine().connect() as conn:
        pg_tables = {
            r[0]
            for r in conn.execute(
                text(
                    "SELECT table_name FROM information_schema.tables WHERE table_schema='public'"
                )
            ).fetchall()
        }
    expected_tables = {
        "alembic_version",
        "users",
        "auth_identities",
        "user_sessions",
        "user_credentials",
        "user_preferences",
        "security_events",
        "account_deletion_requests",
    }
    assert pg_tables == expected_tables
    forbidden = {"user_bookmarks", "user_reading_history", "bookmark_sync", "reading_history_sync", "acts", "chapters", "sections"}
    assert pg_tables.isdisjoint(forbidden)

    # Confirm SQLite legal DB remains intact
    sqlite_path = BACKEND_DIR / "data" / "nyaya_mitra.db"
    conn = sqlite3.connect(f"file:{sqlite_path.resolve().as_posix()}?mode=ro", uri=True)
    try:
        ic = conn.execute("PRAGMA integrity_check").fetchone()[0]
        assert ic == "ok"
    finally:
        conn.close()
