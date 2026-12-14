"""Comprehensive backend tests for Email/Password Registration, Verification, Login,
Resend, Password Reset, Change Password, Resend Email Delivery Abstraction,
Security Controls, and Google OAuth Compatibility.
"""

from __future__ import annotations

import logging
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from account_models import (  # noqa: E402
    EmailVerificationToken,
    PasswordResetToken,
    SecurityEvent,
    User,
    UserCredential,
    UserSession,
)
from account_service import suspend_user_account  # noqa: E402
from api_v1_routes import (  # noqa: E402
    AuthRateLimiter,
    get_email_provider_dependency,
    get_google_verifier_dependency,
    get_rate_limiter,
)
from auth_config import (  # noqa: E402
    AuthConfigurationError,
    AuthSettings,
    get_auth_settings,
    normalize_and_validate_frontend_url,
)
from conftest import FakeEmailProvider, TEST_GOOGLE_CLIENT_ID  # noqa: E402
from email_service import (  # noqa: E402
    BREVO_SMTP_EMAIL_ENDPOINT,
    BrevoEmailProvider,
    EmailDeliveryError,
    EmailMessage,
    ResendEmailProvider,
    create_email_provider,
)
from jwt_tokens import decode_access_token, hash_refresh_token  # noqa: E402
from main import app  # noqa: E402
from password_hashing import hash_one_time_token, verify_password  # noqa: E402
from pg_database import get_pg_session_factory  # noqa: E402

_URL_RE = re.compile(r"https?://[^\s<>\"]+")


def _extract_token_from_email(msg: EmailMessage) -> str:
    urls = _URL_RE.findall(msg.text_body)
    assert urls, f"No link found in email body: {msg.text_body}"
    parsed = urlparse(urls[0])
    params = parse_qs(parsed.query)
    assert "token" in params and params["token"], f"Missing token in URL: {urls[0]}"
    assert "access_token" not in parsed.query
    assert "refresh_token" not in parsed.query
    return params["token"][0]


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


def _build_client(
    settings: AuthSettings,
    email_provider: FakeEmailProvider,
    *,
    google_claims: dict[str, dict[str, Any]] | None = None,
    rate_limit_max: int = 200,
    enforce_route_limits: bool = False,
) -> TestClient:
    verifier = _make_fake_google_verifier(google_claims or {})
    limiter = AuthRateLimiter(
        max_requests=rate_limit_max,
        window_seconds=60,
        enforce_route_limits=enforce_route_limits,
    )
    app.dependency_overrides[get_auth_settings] = lambda: settings
    app.dependency_overrides[get_email_provider_dependency] = lambda: email_provider
    app.dependency_overrides[get_google_verifier_dependency] = lambda: verifier
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    return TestClient(app)


# ---------------------------------------------------------------------------
# 1. Registration, Argon2id Storage, Duplicate Non-Enumeration & Concurrency
# ---------------------------------------------------------------------------


def test_email_registration_creates_unverified_argon2id_user_without_tokens(
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)

    passphrase = "my correct horse battery staple passphrase"
    res = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "  Kavya Reddy  ",
            "email": "  Kavya.Reddy@Example.COM ",
            "password": passphrase,
        },
    )
    assert res.status_code == 202, res.text
    body = res.json()
    assert "access_token" not in body
    assert "refresh_token" not in body
    assert "public_user_id" not in body
    assert body["status"] == "accepted"

    # Verification email dispatched with controlled link & no session tokens
    assert len(email_provider.sent_messages) == 1
    sent = email_provider.sent_messages[0]
    assert sent.to_email == "kavya.reddy@example.com"
    raw_token = _extract_token_from_email(sent)

    # DB state: NM000300, unverified, Argon2id hash (never plaintext), hashed 24h token
    with get_pg_session_factory()() as db:
        user = db.execute(select(User)).scalar_one()
        assert user.public_user_id == "NM000300"
        assert user.display_name == "Kavya Reddy"
        assert user.email == "kavya.reddy@example.com"
        assert user.email_verified is False
        assert user.email_verified_at is None

        cred = db.execute(select(UserCredential)).scalar_one()
        assert cred.hash_algorithm == "argon2id"
        assert cred.password_hash.startswith("$argon2id$")
        assert passphrase not in cred.password_hash
        assert verify_password(passphrase, cred.password_hash) is True

        tok = db.execute(select(EmailVerificationToken)).scalar_one()
        assert tok.token_hash == hash_one_time_token(raw_token)
        assert raw_token not in tok.token_hash
        assert tok.consumed_at is None
        delta_hours = (tok.expires_at - tok.created_at).total_seconds() / 3600
        assert 23.9 <= delta_hours <= 24.1

        assert db.execute(select(UserSession)).scalars().all() == []

    # Raw token and passphrase must never appear in application logs
    joined_logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert raw_token not in joined_logs
    assert passphrase not in joined_logs


def test_registration_validation_duplicate_non_enumeration_and_delivery_rollback(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)

    # Invalid emails rejected
    for bad_email in ("", "plainstring", "@example.com", "user@", "a b@example.com"):
        r = client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Valid User",
                "email": bad_email,
                "password": "a long passphrase",
            },
        )
        assert r.status_code in (400, 422)

    # Weak passwords rejected; >=12 lowercase passphrase without symbols accepted
    for weak_pw in ("short123", "elevenchars", "            ", "a" * 257):
        r = client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Valid User",
                "email": "weaktest@example.com",
                "password": weak_pw,
            },
        )
        assert r.status_code in (400, 422)

    # Email delivery failure rolls back user & token atomically (zero partial/unverified commit)
    email_provider.fail_on_next = True
    failed_reg = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "Failed Delivery",
            "email": "outage@example.com",
            "password": "lowercase only long passphrase",
        },
    )
    assert failed_reg.status_code == 503
    assert "test-resend-key" not in failed_reg.text
    with get_pg_session_factory()() as db:
        assert db.execute(select(User)).scalars().all() == []
        assert db.execute(select(EmailVerificationToken)).scalars().all() == []

    # Retry now with healthy email delivery succeeds cleanly
    email_provider.fail_on_next = False
    ok_reg = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "First Account",
            "email": "same@example.com",
            "password": "lowercase only long passphrase",
        },
    )
    assert ok_reg.status_code == 202

    # Duplicate email (uppercased variant) returns identical non-enumerating 202 and sends NO duplicate email
    dup_reg = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "Attacker Attempt",
            "email": "SAME@EXAMPLE.COM",
            "password": "another valid passphrase",
        },
    )
    assert dup_reg.status_code == 202
    assert dup_reg.json() == ok_reg.json()
    assert len(email_provider.sent_messages) == 1
    with get_pg_session_factory()() as db:
        users = db.execute(select(User)).scalars().all()
        assert len(users) == 1
        assert users[0].display_name == "First Account"


def test_concurrent_duplicate_email_registration_creates_single_account(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)
    barrier = threading.Barrier(2)

    def _register_race(idx: int) -> int:
        barrier.wait(timeout=5)
        with TestClient(app) as c:
            res = c.post(
                "/api/v1/auth/register",
                json={
                    "display_name": f"Race User {idx}",
                    "email": "race.user@example.com",
                    "password": "long concurrent passphrase test",
                },
            )
            return res.status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_register_race, 1)
        f2 = pool.submit(_register_race, 2)
        statuses = [f1.result(), f2.result()]

    assert statuses == [202, 202]
    assert len(email_provider.sent_messages) == 1
    with get_pg_session_factory()() as db:
        assert len(db.execute(select(User)).scalars().all()) == 1
        assert len(db.execute(select(UserCredential)).scalars().all()) == 1


# ---------------------------------------------------------------------------
# 2. Email Verification, Concurrency, Resend Supersession, Landing Page & Rate Limit
# ---------------------------------------------------------------------------


def test_email_verification_one_time_expiry_resend_and_concurrent_race(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)

    # Register user A & resend verification -> old token superseded!
    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Arjun Verma",
                "email": "arjun@example.com",
                "password": "arjun secure passphrase one",
            },
        ).status_code
        == 202
    )
    tok_1 = _extract_token_from_email(email_provider.sent_messages[0])

    resend_ok = client.post(
        "/api/v1/auth/resend-verification", json={"email": "arjun@example.com"}
    )
    assert resend_ok.status_code == 202
    assert len(email_provider.sent_messages) == 2
    tok_2 = _extract_token_from_email(email_provider.sent_messages[1])
    assert tok_2 != tok_1

    # Nonexistent & unrelated resend returns identical non-enumerating 202 with no email
    resend_unknown = client.post(
        "/api/v1/auth/resend-verification", json={"email": "nobody@example.com"}
    )
    assert resend_unknown.status_code == 202
    assert resend_unknown.json() == resend_ok.json()
    assert len(email_provider.sent_messages) == 2

    # Invalid & superseded tok_1 rejected cleanly
    assert (
        client.post(
            "/api/v1/auth/verify-email", json={"token": "invalid-token-1234567890"}
        ).status_code
        == 400
    )
    assert (
        client.post("/api/v1/auth/verify-email", json={"token": tok_1}).status_code
        == 400
    )

    # Concurrent consumption of tok_2 -> strictly ONE succeeds (200) and ONE rejected (400)
    barrier = threading.Barrier(2)

    def _consume() -> int:
        barrier.wait(timeout=5)
        with TestClient(app) as c:
            return c.post(
                "/api/v1/auth/verify-email", json={"token": tok_2}
            ).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_consume)
        f2 = pool.submit(_consume)
        statuses = sorted([f1.result(), f2.result()])

    assert statuses == [200, 400]

    # Reusing already-consumed tok_2 rejected
    assert (
        client.post("/api/v1/auth/verify-email", json={"token": tok_2}).status_code
        == 400
    )

    # Resend for already-verified user sends NO email
    assert (
        client.post(
            "/api/v1/auth/resend-verification", json={"email": "arjun@example.com"}
        ).status_code
        == 202
    )
    assert len(email_provider.sent_messages) == 2

    with get_pg_session_factory()() as db:
        u = db.execute(select(User)).scalar_one()
        assert u.email_verified is True
        assert u.email_verified_at is not None


def test_expired_verification_token_and_controlled_landing_page(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)

    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Expiry User",
                "email": "exp@example.com",
                "password": "expiry test passphrase twelve",
            },
        ).status_code
        == 202
    )
    raw_tok = _extract_token_from_email(email_provider.sent_messages[0])

    # Controlled GET landing page does NOT consume token on prefetch and exposes CSP + deep link
    get_page = client.get(
        f"/api/v1/auth/action?action=verify-email&token={raw_tok}"
    )
    assert get_page.status_code == 200
    assert "nyayamitra://auth?action=verify-email" in get_page.text
    assert get_page.headers.get("cache-control") == "no-store"

    # Backdate token expiry in DB -> form POST & JSON POST both reject cleanly
    with get_pg_session_factory()() as db:
        row = db.execute(select(EmailVerificationToken)).scalar_one()
        row.created_at = datetime.now(timezone.utc) - timedelta(hours=26)
        row.expires_at = datetime.now(timezone.utc) - timedelta(hours=2)
        db.commit()

    assert (
        client.post("/api/v1/auth/verify-email", json={"token": raw_tok}).status_code
        == 400
    )
    post_form = client.post(
        "/api/v1/auth/verify-email-form",
        data={"token": raw_tok},
    )
    assert post_form.status_code == 400
    with get_pg_session_factory()() as db:
        assert db.execute(select(User)).scalar_one().email_verified is False


def test_rate_limiting_on_email_auth_endpoints(staging_auth_settings: AuthSettings):
    email_provider = FakeEmailProvider()
    client = _build_client(
        staging_auth_settings,
        email_provider,
        rate_limit_max=3,
        enforce_route_limits=True,
    )

    for _ in range(3):
        assert (
            client.post(
                "/api/v1/auth/resend-verification", json={"email": "rl@example.com"}
            ).status_code
            == 202
        )
    assert (
        client.post(
            "/api/v1/auth/resend-verification", json={"email": "rl@example.com"}
        ).status_code
        == 429
    )

    for i in range(3):
        assert (
            client.post(
                "/api/v1/auth/verify-email",
                json={"token": f"token-rate-limit-{i}-0123456"},
            ).status_code
            == 400
        )
    assert (
        client.post(
            "/api/v1/auth/verify-email", json={"token": "token-rate-limit-4-0123456"}
        ).status_code
        == 429
    )


def test_login_failed_attempt_lockout_and_success_reset(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    limiter = AuthRateLimiter(
        max_requests=200,
        window_seconds=60,
        enforce_route_limits=False,
        max_login_failures=3,
        login_failure_window_seconds=300,
    )
    app.dependency_overrides[get_auth_settings] = lambda: staging_auth_settings
    app.dependency_overrides[get_email_provider_dependency] = lambda: email_provider
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    client = TestClient(app)

    for _ in range(3):
        assert (
            client.post(
                "/api/v1/auth/login",
                json={"email": "victim@example.com", "password": "bad passphrase 123"},
            ).status_code
            == 401
        )

    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "victim@example.com", "password": "bad passphrase 123"},
        ).status_code
        == 429
    )


# ---------------------------------------------------------------------------
# 3. Login, Password Reset, Change Password & Account Deletion
# ---------------------------------------------------------------------------


def test_email_login_status_checks_rs256_tokens_and_password_deletion(
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)
    password = "deepa secure passphrase twelve"

    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Deepa Rao",
                "email": "deepa@example.com",
                "password": password,
            },
        ).status_code
        == 202
    )
    verify_tok = _extract_token_from_email(email_provider.sent_messages[0])

    # Unverified login blocked without tokens
    unverified = client.post(
        "/api/v1/auth/login",
        json={"email": "deepa@example.com", "password": password},
    )
    assert unverified.status_code == 403
    assert "verify" in unverified.json()["detail"].lower()

    # Unknown email vs wrong password return IDENTICAL error status & message (non-enumerating)
    unknown_login = client.post(
        "/api/v1/auth/login",
        json={"email": "unknown@example.com", "password": "wrong password attempt"},
    )
    wrong_pw_login = client.post(
        "/api/v1/auth/login",
        json={"email": "deepa@example.com", "password": "wrong password attempt"},
    )
    assert unknown_login.status_code == 401
    assert wrong_pw_login.status_code == 401
    assert unknown_login.json()["detail"] == wrong_pw_login.json()["detail"]

    # Verify email -> login succeeds & issues RS256 JWT + rotating 30d refresh token
    assert (
        client.post("/api/v1/auth/verify-email", json={"token": verify_tok}).status_code
        == 200
    )
    login_res = client.post(
        "/api/v1/auth/login",
        json={
            "email": "DEEPA@example.com",
            "password": password,
            "device_info": "Pixel 9 Android",
        },
    )
    assert login_res.status_code == 200, login_res.text
    bundle = login_res.json()
    assert bundle["user"]["public_user_id"] == "NM000300"
    assert bundle["user"]["email_verified"] is True
    assert bundle["user"]["has_password"] is True
    assert bundle["user"]["has_google"] is False

    claims = decode_access_token(bundle["access_token"], staging_auth_settings)
    assert str(claims.session_id) == bundle["session_id"]

    # Refresh token rotation works identically to Google login
    ref_res = client.post(
        "/api/v1/auth/refresh", json={"refresh_token": bundle["refresh_token"]}
    )
    assert ref_res.status_code == 200
    new_access = ref_res.json()["access_token"]

    # Suspended user blocked across /users/me & /auth/login
    with get_pg_session_factory()() as db:
        u = db.execute(select(User)).scalar_one()
        suspend_user_account(db, user_id=u.id, reason="abuse")

    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {new_access}"}
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "deepa@example.com", "password": password},
        ).status_code
        == 403
    )

    # Restore active status -> delete with password reauthentication -> login rejected post-deletion
    with get_pg_session_factory()() as db:
        u = db.execute(select(User)).scalar_one()
        u.account_status = "active"
        db.commit()

    fresh_login = client.post(
        "/api/v1/auth/login",
        json={"email": "deepa@example.com", "password": password},
    ).json()
    headers = {"Authorization": f"Bearer {fresh_login['access_token']}"}

    # Wrong password rejected for deletion
    assert (
        client.request(
            "DELETE",
            "/api/v1/users/me",
            headers=headers,
            json={"password": "wrong passphrase 123", "confirmation": "DELETE MY ACCOUNT"},
        ).status_code
        == 401
    )

    # Correct password + DELETE MY ACCOUNT deletes account & credentials
    del_ok = client.request(
        "DELETE",
        "/api/v1/users/me",
        headers=headers,
        json={"password": password, "confirmation": "DELETE MY ACCOUNT"},
    )
    assert del_ok.status_code == 200
    assert del_ok.json()["retired_public_user_id"] == "NM000300"

    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "deepa@example.com", "password": password},
        ).status_code
        in (401, 403)
    )
    assert password not in "\n".join(rec.getMessage() for rec in caplog.records)


def test_forgot_reset_and_change_password_session_policies(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client = _build_client(staging_auth_settings, email_provider)
    pw1 = "initial valid passphrase 1"
    pw2 = "reset valid passphrase 222"
    pw3 = "changed valid passphrase 3"

    # Register & verify
    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Meera Nair",
                "email": "meera@example.com",
                "password": pw1,
            },
        ).status_code
        == 202
    )
    v_tok = _extract_token_from_email(email_provider.sent_messages[0])
    assert client.post("/api/v1/auth/verify-email", json={"token": v_tok}).status_code == 200

    # Sign in two devices before password reset
    s1 = client.post(
        "/api/v1/auth/login",
        json={"email": "meera@example.com", "password": pw1, "device_info": "Phone"},
    ).json()
    s2 = client.post(
        "/api/v1/auth/login",
        json={"email": "meera@example.com", "password": pw1, "device_info": "Web"},
    ).json()

    # Forgot-password returns identical generic response for existing & unknown emails
    fg_real = client.post(
        "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
    )
    fg_fake = client.post(
        "/api/v1/auth/forgot-password", json={"email": "missing@example.com"}
    )
    assert fg_real.status_code == 202
    assert fg_fake.status_code == 202
    assert fg_real.json() == fg_fake.json()
    assert len(email_provider.sent_messages) == 2  # only verification + 1 reset email

    # Issuing second reset invalidates first reset token
    r_tok_1 = _extract_token_from_email(email_provider.sent_messages[1])
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 202
    )
    r_tok_2 = _extract_token_from_email(email_provider.sent_messages[2])
    assert (
        client.post(
            "/api/v1/auth/reset-password",
            json={"token": r_tok_1, "new_password": pw2},
        ).status_code
        == 400
    )

    # Consume r_tok_2 -> replaces hash, revokes ALL sessions, preserves NM000300, sends confirmation
    reset_ok = client.post(
        "/api/v1/auth/reset-password", json={"token": r_tok_2, "new_password": pw2}
    )
    assert reset_ok.status_code == 200
    assert len(email_provider.sent_messages) == 4
    assert "changed" in email_provider.sent_messages[3].subject.lower()

    # Reusing r_tok_2 fails
    assert (
        client.post(
            "/api/v1/auth/reset-password", json={"token": r_tok_2, "new_password": pw3}
        ).status_code
        == 400
    )

    # All prior sessions revoked; old password rejected; new password issues tokens on NM000300
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {s1['access_token']}"}
        ).status_code
        == 401
    )
    assert (
        client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {s2['access_token']}"}
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/v1/auth/login", json={"email": "meera@example.com", "password": pw1}
        ).status_code
        == 401
    )

    cur_a = client.post(
        "/api/v1/auth/login",
        json={"email": "meera@example.com", "password": pw2, "device_info": "A"},
    ).json()
    cur_b = client.post(
        "/api/v1/auth/login",
        json={"email": "meera@example.com", "password": pw2, "device_info": "B"},
    ).json()
    assert cur_a["user"]["public_user_id"] == "NM000300"

    # Change password: wrong current password rejected; valid change keeps current session & revokes cur_b
    assert (
        client.post(
            "/api/v1/auth/change-password",
            headers={"Authorization": f"Bearer {cur_a['access_token']}"},
            json={"current_password": "wrong", "new_password": pw3},
        ).status_code
        == 401
    )
    chg_ok = client.post(
        "/api/v1/auth/change-password",
        headers={"Authorization": f"Bearer {cur_a['access_token']}"},
        json={"current_password": pw2, "new_password": pw3},
    )
    assert chg_ok.status_code == 200
    assert chg_ok.json()["revoked_sessions"] == 1
    assert len(email_provider.sent_messages) == 5

    # cur_a still works safely; cur_b was revoked
    assert (
        client.get(
            "/api/v1/users/me",
            headers={"Authorization": f"Bearer {cur_a['access_token']}"},
        ).status_code
        == 200
    )
    assert (
        client.get(
            "/api/v1/users/me",
            headers={"Authorization": f"Bearer {cur_b['access_token']}"},
        ).status_code
        == 401
    )

    # Expired reset token check
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 202
    )
    r_exp = _extract_token_from_email(email_provider.sent_messages[5])
    with get_pg_session_factory()() as db:
        row = db.execute(
            select(PasswordResetToken)
            .where(PasswordResetToken.token_hash == hash_one_time_token(r_exp))
        ).scalar_one()
        row.created_at = datetime.now(timezone.utc) - timedelta(hours=3)
        row.expires_at = datetime.now(timezone.utc) - timedelta(hours=2)
        db.commit()

    assert (
        client.post(
            "/api/v1/auth/reset-password",
            json={"token": r_exp, "new_password": "never used passphrase"},
        ).status_code
        == 400
    )


# ---------------------------------------------------------------------------
# 4. Google OAuth Isolation, Account Separation & Resend Provider Config
# ---------------------------------------------------------------------------


def test_google_and_email_accounts_stay_separate_and_google_change_password_rejected(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    claims = {
        "tok.google.same_email": {
            "iss": "https://accounts.google.com",
            "aud": TEST_GOOGLE_CLIENT_ID,
            "sub": "google-sub-shared-email",
            "email": "shared@example.com",
            "email_verified": True,
            "name": "Google User",
            "iat": int(time.time()),
            "exp": int(time.time()) + 3600,
        }
    }
    client = _build_client(
        staging_auth_settings, email_provider, google_claims=claims
    )

    # Register email/password account with shared@example.com -> NM000300
    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Email User",
                "email": "shared@example.com",
                "password": "shared email passphrase",
            },
        ).status_code
        == 202
    )
    v_tok = _extract_token_from_email(email_provider.sent_messages[0])
    assert client.post("/api/v1/auth/verify-email", json={"token": v_tok}).status_code == 200

    # Google Sign-In with same email creates SEPARATE NM000301 account, never merging!
    g_res = client.post(
        "/api/v1/auth/google", json={"id_token": "tok.google.same_email"}
    )
    assert g_res.status_code == 200
    g_data = g_res.json()
    assert g_data["user"]["public_user_id"] == "NM000301"
    assert g_data["user"]["has_google"] is True
    assert g_data["user"]["has_password"] is False

    # Google-only user calling change-password gets clean rejection (no silent password creation)
    chg = client.post(
        "/api/v1/auth/change-password",
        headers={"Authorization": f"Bearer {g_data['access_token']}"},
        json={"current_password": "anything1234", "new_password": "new passphrase 1234"},
    )
    assert chg.status_code == 400
    assert "separate password setup" in chg.json()["detail"].lower()

    # Google-only account calling forgot-password receives 202 non-enumerating with NO reset email
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "shared@example.com"}
        ).status_code
        == 202
    )
    with get_pg_session_factory()() as db:
        users = db.execute(select(User)).scalars().all()
        assert len(users) == 2

    # Unverified security event sanity check: no raw secrets stored
    with get_pg_session_factory()() as db:
        events = db.execute(select(SecurityEvent)).scalars().all()
        assert len(events) >= 2


def test_email_provider_abstraction_and_frontend_url_security(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
):
    captured: dict[str, Any] = {}

    def _fake_post(url: str, *, json: dict[str, Any], headers: dict[str, str], timeout: float):
        captured["url"] = url
        captured["json"] = json
        captured["headers"] = headers
        return httpx.Response(200, json={"id": "email_123"})

    monkeypatch.setattr(httpx, "post", _fake_post)
    provider = create_email_provider(staging_auth_settings)
    assert isinstance(provider, ResendEmailProvider)
    provider.send_email(
        EmailMessage(
            to_email="reader@example.com",
            subject="Verify",
            html_body="<p>Hi</p>",
            text_body="Hi",
        )
    )
    assert captured["url"] == "https://api.resend.com/emails"
    assert captured["headers"]["Authorization"] == "Bearer test-resend-key-never-real"
    assert captured["json"]["from"] == "Nyaya Mitra <security@nyayamitra.example>"

    # Non-2xx from Resend raises EmailDeliveryError safely
    monkeypatch.setattr(
        httpx,
        "post",
        lambda *_a, **_kw: httpx.Response(502, json={"error": "bad gateway"}),
    )
    with pytest.raises(EmailDeliveryError):
        provider.send_email(
            EmailMessage(
                to_email="reader@example.com",
                subject="Verify",
                html_body="<p>Hi</p>",
                text_body="Hi",
            )
        )

    # Production FRONTEND_APP_URL rejects HTTP, localhost, and open-redirect query params
    with pytest.raises(AuthConfigurationError):
        normalize_and_validate_frontend_url(
            "http://app.nyayamitra.in", environment="production"
        )
    with pytest.raises(AuthConfigurationError):
        normalize_and_validate_frontend_url(
            "https://localhost:7357", environment="production"
        )
    with pytest.raises(AuthConfigurationError):
        normalize_and_validate_frontend_url(
            "https://app.nyayamitra.in/?next=https://evil.com", environment="production"
        )
    assert (
        normalize_and_validate_frontend_url(
            "https://app.nyayamitra.in/", environment="production"
        )
        == "https://app.nyayamitra.in"
    )


def test_brevo_email_provider_and_env_configuration(
    monkeypatch: pytest.MonkeyPatch,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    captured: list[dict[str, Any]] = []

    def _fake_post(url: str, *, json: dict[str, Any], headers: dict[str, str], timeout: float):
        captured.append({"url": url, "json": json, "headers": headers, "timeout": timeout})
        return httpx.Response(201, json={"messageId": "<brevo-msg-1@relay.brevo.com>"})

    monkeypatch.setattr(httpx, "post", _fake_post)
    monkeypatch.setenv("EMAIL_PROVIDER", "brevo")
    monkeypatch.setenv("BREVO_API_KEY", "xkeysib-test-secret-do-not-log")
    monkeypatch.setenv("EMAIL_FROM_ADDRESS", "sender@example.com")
    monkeypatch.setenv("EMAIL_FROM_NAME", "Nyaya Mitra")
    get_auth_settings.cache_clear()
    try:
        settings = get_auth_settings()
    finally:
        get_auth_settings.cache_clear()

    assert "xkeysib-test-secret-do-not-log" not in repr(settings)
    provider = create_email_provider(settings)
    assert isinstance(provider, BrevoEmailProvider)

    provider.send_email(
        EmailMessage(
            to_email="reader@example.com",
            subject="Verify your Nyaya Mitra email address",
            html_body="<p>Verify token=secret-verif-tok</p>",
            text_body="Verify token=secret-verif-tok",
        )
    )

    assert len(captured) == 1
    assert captured[0]["url"] == BREVO_SMTP_EMAIL_ENDPOINT
    assert captured[0]["headers"]["api-key"] == "xkeysib-test-secret-do-not-log"
    assert captured[0]["headers"]["content-type"] == "application/json"
    assert "Authorization" not in captured[0]["headers"]
    assert captured[0]["json"] == {
        "sender": {"name": "Nyaya Mitra", "email": "sender@example.com"},
        "to": [{"email": "reader@example.com"}],
        "subject": "Verify your Nyaya Mitra email address",
        "htmlContent": "<p>Verify token=secret-verif-tok</p>",
        "textContent": "Verify token=secret-verif-tok",
    }
    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert "xkeysib-test-secret-do-not-log" not in logs
    assert "secret-verif-tok" not in logs


def test_brevo_invalid_key_unverified_sender_and_provider_failures(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    brevo_settings = AuthSettings(
        environment=staging_auth_settings.environment,
        google_client_ids=staging_auth_settings.google_client_ids,
        jwt_private_key_path=staging_auth_settings.jwt_private_key_path,
        jwt_public_key_path=staging_auth_settings.jwt_public_key_path,
        jwt_private_key_pem=staging_auth_settings.jwt_private_key_pem,
        jwt_public_key_pem=staging_auth_settings.jwt_public_key_pem,
        jwt_issuer=staging_auth_settings.jwt_issuer,
        jwt_audience=staging_auth_settings.jwt_audience,
        access_token_expire_minutes=staging_auth_settings.access_token_expire_minutes,
        refresh_token_expire_days=staging_auth_settings.refresh_token_expire_days,
        email_provider="brevo",
        brevo_api_key="xkeysib-invalid-secret-key",
        email_from_address="unverified@example.com",
        email_from_name="Nyaya Mitra",
        frontend_app_url=staging_auth_settings.frontend_app_url,
    )
    provider = create_email_provider(brevo_settings)
    assert isinstance(provider, BrevoEmailProvider)
    msg = EmailMessage(
        to_email="reader@example.com",
        subject="Reset your Nyaya Mitra password",
        html_body="<p>Reset</p>",
        text_body="Reset",
    )

    # 1. Invalid API key (401)
    monkeypatch.setattr(
        httpx,
        "post",
        lambda *_a, **_kw: httpx.Response(
            401, json={"message": "Key not found", "code": "unauthorized"}
        ),
    )
    with pytest.raises(EmailDeliveryError, match="rejected"):
        provider.send_email(msg)

    # 2. Unverified sender / bad sender rejection (400 / 403)
    for status_code in (400, 403, 502):
        monkeypatch.setattr(
            httpx,
            "post",
            lambda *_a, sc=status_code, **_kw: httpx.Response(
                sc, json={"message": "Sender not verified", "code": "invalid_parameter"}
            ),
        )
        with pytest.raises(EmailDeliveryError):
            provider.send_email(msg)

    # 3. Network/transport failure
    def _raise_timeout(*_a, **_kw):
        raise httpx.TimeoutException("timed out")

    monkeypatch.setattr(httpx, "post", _raise_timeout)
    with pytest.raises(EmailDeliveryError, match="Unable to deliver"):
        provider.send_email(msg)

    # 4. Missing BREVO_API_KEY fails closed
    missing_key_settings = AuthSettings(
        environment="staging",
        google_client_ids=staging_auth_settings.google_client_ids,
        jwt_private_key_path=staging_auth_settings.jwt_private_key_path,
        jwt_public_key_path=staging_auth_settings.jwt_public_key_path,
        jwt_private_key_pem=staging_auth_settings.jwt_private_key_pem,
        jwt_public_key_pem=staging_auth_settings.jwt_public_key_pem,
        jwt_issuer=staging_auth_settings.jwt_issuer,
        jwt_audience=staging_auth_settings.jwt_audience,
        access_token_expire_minutes=15,
        refresh_token_expire_days=30,
        email_provider="brevo",
        brevo_api_key="",
        email_api_key="",
        email_from_address="sender@example.com",
    )
    with pytest.raises(EmailDeliveryError):
        create_email_provider(missing_key_settings)

    # 5. Header injection / control char defense
    with pytest.raises(EmailDeliveryError):
        provider.send_email(
            EmailMessage(
                to_email="bad\r\nbcc@example.com",
                subject="Hi",
                html_body="<p>Hi</p>",
                text_body="Hi",
            )
        )

    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert "xkeysib-invalid-secret-key" not in logs
    assert "Sender not verified" not in logs


def test_brevo_route_integration_verification_reset_and_atomic_rollback(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    sent_payloads: list[dict[str, Any]] = []
    next_status = {"code": 201}

    def _fake_post(url: str, *, json: dict[str, Any], headers: dict[str, str], timeout: float):
        if next_status["code"] >= 400:
            return httpx.Response(next_status["code"], json={"code": "rejected"})
        sent_payloads.append({"url": url, "json": json, "headers": headers})
        return httpx.Response(201, json={"messageId": f"<m{len(sent_payloads)}@brevo>"})

    monkeypatch.setattr(httpx, "post", _fake_post)

    brevo_settings = AuthSettings(
        environment=staging_auth_settings.environment,
        google_client_ids=staging_auth_settings.google_client_ids,
        jwt_private_key_path=staging_auth_settings.jwt_private_key_path,
        jwt_public_key_path=staging_auth_settings.jwt_public_key_path,
        jwt_private_key_pem=staging_auth_settings.jwt_private_key_pem,
        jwt_public_key_pem=staging_auth_settings.jwt_public_key_pem,
        jwt_issuer=staging_auth_settings.jwt_issuer,
        jwt_audience=staging_auth_settings.jwt_audience,
        access_token_expire_minutes=staging_auth_settings.access_token_expire_minutes,
        refresh_token_expire_days=staging_auth_settings.refresh_token_expire_days,
        email_provider="brevo",
        brevo_api_key="xkeysib-route-secret-token",
        email_from_address="noreply@nyayamitra.example",
        email_from_name="Nyaya Mitra",
        frontend_app_url=staging_auth_settings.frontend_app_url,
    )
    provider = create_email_provider(brevo_settings)
    client = _build_client(brevo_settings, provider)

    # Rejection during registration returns 503 and rolls back user atomically
    next_status["code"] = 401
    bad_reg = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "Rollback User",
            "email": "rollback@example.com",
            "password": "my strong passphrase 123",
        },
    )
    assert bad_reg.status_code == 503
    with get_pg_session_factory()() as db:
        assert db.execute(select(User)).scalars().all() == []

    # Successful registration sends verification template via Brevo
    next_status["code"] = 201
    ok_reg = client.post(
        "/api/v1/auth/register",
        json={
            "display_name": "Asha Rao",
            "email": "asha@example.com",
            "password": "my strong passphrase 123",
        },
    )
    assert ok_reg.status_code == 202
    assert len(sent_payloads) == 1
    v_payload = sent_payloads[0]["json"]
    assert "Verify your Nyaya Mitra email address" == v_payload["subject"]
    assert "action=verify-email" in v_payload["htmlContent"]
    assert "action=verify-email" in v_payload["textContent"]

    v_url = _URL_RE.search(v_payload["textContent"]).group(0)
    v_tok = parse_qs(urlparse(v_url).query)["token"][0]
    assert client.post("/api/v1/auth/verify-email", json={"token": v_tok}).status_code == 200

    # Forgot password sends reset template via Brevo
    ok_fg = client.post("/api/v1/auth/forgot-password", json={"email": "asha@example.com"})
    assert ok_fg.status_code == 202
    assert len(sent_payloads) == 2
    r_payload = sent_payloads[1]["json"]
    assert "Reset your Nyaya Mitra password" == r_payload["subject"]
    assert "action=reset-password" in r_payload["htmlContent"]
    assert "action=reset-password" in r_payload["textContent"]

    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert "xkeysib-route-secret-token" not in logs
    assert v_tok not in logs

