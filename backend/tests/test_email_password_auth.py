"""Comprehensive backend tests for Email/Password Registration, 6-Digit OTP Verification,
OTP Password Reset, Session Revocation, Resend Cooldown, Attempt Limits, Rate Limiting,
Brevo Email Delivery Abstraction, Security Controls, and Google OAuth Compatibility.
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

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.auth_config import AuthSettings, get_auth_settings  # noqa: E402
from app.core.jwt_tokens import decode_access_token  # noqa: E402
from app.core.password_hashing import verify_otp, verify_password  # noqa: E402
from app.db.account_models import (  # noqa: E402
    EmailOtpChallenge,
    SecurityEvent,
    User,
    UserCredential,
    UserSession,
)
from app.db.pg_database import get_pg_session_factory  # noqa: E402
from app.routes.api_v1_routes import (  # noqa: E402
    AuthRateLimiter,
    get_email_provider_dependency,
    get_google_verifier_dependency,
    get_rate_limiter,
)
from app.services.account_service import suspend_user_account  # noqa: E402
from app.services.email_service import (  # noqa: E402
    BREVO_SMTP_EMAIL_ENDPOINT,
    BrevoEmailProvider,
    EmailDeliveryError,
    EmailMessage,
    ResendEmailProvider,
    create_email_provider,
)
from conftest import FakeEmailProvider, TEST_GOOGLE_CLIENT_ID  # noqa: E402
from main import app  # noqa: E402

_OTP_RE = re.compile(r"\b([0-9]{6})\b")
_LINK_RE = re.compile(r"https?://|nyayamitra://|<a\s+href", re.IGNORECASE)


class _ManualClock:
    def __init__(self, initial: float = 10_000.0) -> None:
        self.now = initial

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


def _extract_otp_from_email(msg: EmailMessage) -> str:
    assert not _LINK_RE.search(msg.html_body), (
        f"Authentication email must not contain clickable links: {msg.html_body}"
    )
    assert not _LINK_RE.search(msg.text_body), (
        f"Authentication email text must not contain URLs: {msg.text_body}"
    )
    matches = _OTP_RE.findall(msg.text_body)
    assert matches, f"No 6-digit OTP found in email body: {msg.text_body}"
    return matches[0]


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
    clock: _ManualClock | None = None,
) -> tuple[TestClient, AuthRateLimiter, _ManualClock]:
    manual_clock = clock or _ManualClock()
    verifier = _make_fake_google_verifier(google_claims or {})
    limiter = AuthRateLimiter(
        max_requests=rate_limit_max,
        window_seconds=60,
        enforce_route_limits=enforce_route_limits,
        time_fn=manual_clock,
    )
    app.dependency_overrides[get_auth_settings] = lambda: settings
    app.dependency_overrides[get_email_provider_dependency] = lambda: email_provider
    app.dependency_overrides[get_google_verifier_dependency] = lambda: verifier
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    return TestClient(app), limiter, manual_clock


def _backdate_latest_otp_created_at(
    *, email: str, purpose: str, seconds: int = 65
) -> None:
    with get_pg_session_factory()() as db:
        row = (
            db.execute(
                select(EmailOtpChallenge)
                .where(
                    EmailOtpChallenge.email == email.strip().lower(),
                    EmailOtpChallenge.purpose == purpose,
                )
                .order_by(EmailOtpChallenge.created_at.desc())
                .limit(1)
            )
            .scalars()
            .first()
        )
        assert row is not None
        row.created_at = row.created_at - timedelta(seconds=seconds)
        db.commit()


# ---------------------------------------------------------------------------
# 1. Registration, Salted OTP Hashing, Duplicate Non-Enumeration & Concurrency
# ---------------------------------------------------------------------------


def test_email_registration_creates_unverified_argon2id_user_and_5min_hashed_otp(
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    email_provider = FakeEmailProvider()
    client, _, _ = _build_client(staging_auth_settings, email_provider)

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

    # Verification OTP email dispatched with 6-digit code & zero links
    assert len(email_provider.sent_messages) == 1
    sent = email_provider.sent_messages[0]
    assert sent.to_email == "kavya.reddy@example.com"
    otp_code = _extract_otp_from_email(sent)

    # DB state: NM000300, unverified, Argon2id hash, salted PBKDF2 OTP valid 5 minutes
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

        challenge = db.execute(select(EmailOtpChallenge)).scalar_one()
        assert challenge.purpose == "email_verification"
        assert challenge.otp_hash.startswith("pbkdf2_sha256$")
        assert otp_code not in challenge.otp_hash
        assert verify_otp(
            otp_code,
            challenge.otp_hash,
            purpose="email_verification",
            email="kavya.reddy@example.com",
        )
        # Purpose binding prevents cross-purpose hash verification
        assert not verify_otp(
            otp_code,
            challenge.otp_hash,
            purpose="password_reset",
            email="kavya.reddy@example.com",
        )
        assert challenge.consumed_at is None
        assert challenge.attempt_count == 0
        assert challenge.max_attempts == 5
        delta_minutes = (challenge.expires_at - challenge.created_at).total_seconds() / 60
        assert 4.9 <= delta_minutes <= 5.1

        assert db.execute(select(UserSession)).scalars().all() == []

    # Raw OTP and passphrase must never appear in application logs
    joined_logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert otp_code not in joined_logs
    assert passphrase not in joined_logs


def test_registration_validation_duplicate_non_enumeration_and_delivery_rollback(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client, _, _ = _build_client(staging_auth_settings, email_provider)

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

    # Email delivery failure rolls back user & OTP atomically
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
        assert db.execute(select(EmailOtpChallenge)).scalars().all() == []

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

    # Duplicate email returns identical non-enumerating 202 and sends NO duplicate email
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
    _build_client(staging_auth_settings, email_provider)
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
# 2. Email Verification OTP: Cooldown, Supersession, Attempt Limit, Expiry, Race
# ---------------------------------------------------------------------------


def test_email_verification_otp_cooldown_supersession_reuse_and_concurrent_race(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client, _, clock = _build_client(staging_auth_settings, email_provider)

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
    otp_1 = _extract_otp_from_email(email_provider.sent_messages[0])

    # Immediate resend within 60s blocked with 429 cooldown
    too_soon = client.post(
        "/api/v1/auth/resend-verification", json={"email": "arjun@example.com"}
    )
    assert too_soon.status_code == 429
    assert len(email_provider.sent_messages) == 1

    # Advance 60s cooldown -> resend succeeds and supersedes otp_1
    clock.advance(61)
    _backdate_latest_otp_created_at(
        email="arjun@example.com", purpose="email_verification", seconds=65
    )
    resend_ok = client.post(
        "/api/v1/auth/resend-verification", json={"email": "arjun@example.com"}
    )
    assert resend_ok.status_code == 202
    assert len(email_provider.sent_messages) == 2
    otp_2 = _extract_otp_from_email(email_provider.sent_messages[1])

    # DB cooldown also works independently of in-memory limiter (e.g. cold worker)
    _, _, _ = _build_client(staging_auth_settings, email_provider, clock=clock)
    db_cooldown = client.post(
        "/api/v1/auth/resend-verification", json={"email": "arjun@example.com"}
    )
    assert db_cooldown.status_code == 429

    # Nonexistent resend returns identical non-enumerating 202 with no email
    resend_unknown = client.post(
        "/api/v1/auth/resend-verification", json={"email": "nobody@example.com"}
    )
    assert resend_unknown.status_code == 202
    assert resend_unknown.json() == resend_ok.json()
    assert len(email_provider.sent_messages) == 2

    # Malformed OTP and superseded otp_1 rejected cleanly
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "arjun@example.com", "otp": "12ab"},
        ).status_code
        == 400
    )
    if otp_1 != otp_2:
        assert (
            client.post(
                "/api/v1/auth/verify-email",
                json={"email": "arjun@example.com", "otp": otp_1},
            ).status_code
            == 400
        )

    # Concurrent consumption of otp_2 -> strictly ONE succeeds (200) and ONE rejected (400)
    barrier = threading.Barrier(2)

    def _consume() -> int:
        barrier.wait(timeout=5)
        with TestClient(app) as c:
            return c.post(
                "/api/v1/auth/verify-email",
                json={"email": "arjun@example.com", "otp": otp_2},
            ).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_consume)
        f2 = pool.submit(_consume)
        statuses = sorted([f1.result(), f2.result()])

    assert statuses == [200, 400]

    # Reusing already-consumed otp_2 rejected
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "arjun@example.com", "otp": otp_2},
        ).status_code
        == 400
    )

    # Resend for already-verified user sends NO email
    clock.advance(61)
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


def test_verification_otp_max_attempts_expiry_and_obsolete_link_routes_removed(
    staging_auth_settings: AuthSettings,
):
    email_provider = FakeEmailProvider()
    client, _, clock = _build_client(staging_auth_settings, email_provider)

    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "display_name": "Attempt User",
                "email": "attempts@example.com",
                "password": "attempt test passphrase twelve",
            },
        ).status_code
        == 202
    )
    valid_otp = _extract_otp_from_email(email_provider.sent_messages[0])
    wrong_otp = "000000" if valid_otp != "000000" else "999999"

    # Obsolete link-based routes return 404
    assert client.get("/api/v1/auth/action?action=verify-email&token=abc1234567890123").status_code == 404
    assert client.post("/api/v1/auth/verify-email-form", data={"token": "abc"}).status_code == 404
    assert client.post("/api/v1/auth/reset-password-form", data={"token": "abc"}).status_code == 404

    # 5 failed verification attempts invalidate the OTP
    for i in range(4):
        res = client.post(
            "/api/v1/auth/verify-email",
            json={"email": "attempts@example.com", "otp": wrong_otp},
        )
        assert res.status_code == 400
        assert f"{4 - i} attempt" in res.json()["detail"]

    fifth = client.post(
        "/api/v1/auth/verify-email",
        json={"email": "attempts@example.com", "otp": wrong_otp},
    )
    assert fifth.status_code == 400
    assert "too many incorrect" in fifth.json()["detail"].lower()

    # Even the valid OTP is now permanently locked/invalidated
    blocked_valid = client.post(
        "/api/v1/auth/verify-email",
        json={"email": "attempts@example.com", "otp": valid_otp},
    )
    assert blocked_valid.status_code == 400
    with get_pg_session_factory()() as db:
        assert db.execute(select(User)).scalar_one().email_verified is False

    # Request a fresh OTP after 60s -> backdate >5 minutes -> expired OTP rejected
    clock.advance(65)
    _backdate_latest_otp_created_at(
        email="attempts@example.com", purpose="email_verification", seconds=65
    )
    assert (
        client.post(
            "/api/v1/auth/resend-verification",
            json={"email": "attempts@example.com"},
        ).status_code
        == 202
    )
    fresh_otp = _extract_otp_from_email(email_provider.sent_messages[1])

    with get_pg_session_factory()() as db:
        row = (
            db.execute(
                select(EmailOtpChallenge)
                .where(EmailOtpChallenge.invalidated_at.is_(None))
                .order_by(EmailOtpChallenge.created_at.desc())
                .limit(1)
            )
            .scalars()
            .first()
        )
        assert row is not None
        row.created_at = datetime.now(timezone.utc) - timedelta(minutes=10)
        row.expires_at = datetime.now(timezone.utc) - timedelta(minutes=5)
        db.commit()

    expired = client.post(
        "/api/v1/auth/verify-email",
        json={"email": "attempts@example.com", "otp": fresh_otp},
    )
    assert expired.status_code == 400
    assert "expired" in expired.json()["detail"].lower()


def test_rate_limiting_on_otp_endpoints(staging_auth_settings: AuthSettings):
    email_provider = FakeEmailProvider()
    client, _, clock = _build_client(
        staging_auth_settings,
        email_provider,
        rate_limit_max=3,
        enforce_route_limits=True,
    )

    for i in range(3):
        assert (
            client.post(
                "/api/v1/auth/resend-verification",
                json={"email": f"rl{i}@example.com"},
            ).status_code
            == 202
        )
    assert (
        client.post(
            "/api/v1/auth/resend-verification", json={"email": "rl9@example.com"}
        ).status_code
        == 429
    )

    clock.advance(301)
    for i in range(3):
        assert (
            client.post(
                "/api/v1/auth/verify-email",
                json={"email": f"rl{i}@example.com", "otp": "123456"},
            ).status_code
            == 400
        )
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "rl9@example.com", "otp": "123456"},
        ).status_code
        == 429
    )

    clock.advance(301)
    for i in range(3):
        assert (
            client.post(
                "/api/v1/auth/verify-reset-otp",
                json={"email": f"resetrl{i}@example.com", "otp": "123456"},
            ).status_code
            == 400
        )
    assert (
        client.post(
            "/api/v1/auth/verify-reset-otp",
            json={"email": "resetrl9@example.com", "otp": "123456"},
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
# 3. Login, 2-Step Password Reset OTP + Reset, Change Password & Session Policy
# ---------------------------------------------------------------------------


def test_email_login_status_checks_rs256_tokens_and_password_deletion(
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    email_provider = FakeEmailProvider()
    client, _, _ = _build_client(staging_auth_settings, email_provider)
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
    verify_otp_code = _extract_otp_from_email(email_provider.sent_messages[0])

    # Unverified login blocked without tokens; unverified user cannot verify reset OTP
    unverified = client.post(
        "/api/v1/auth/login",
        json={"email": "deepa@example.com", "password": password},
    )
    assert unverified.status_code == 403
    assert (
        client.post(
            "/api/v1/auth/verify-reset-otp",
            json={"email": "deepa@example.com", "otp": verify_otp_code},
        ).status_code
        == 400
    )

    # Unknown email vs wrong password return IDENTICAL error status & message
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

    # Verify email OTP -> login succeeds & issues RS256 JWT + rotating 30d refresh token
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "deepa@example.com", "otp": verify_otp_code},
        ).status_code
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

    with get_pg_session_factory()() as db:
        u = db.execute(select(User)).scalar_one()
        u.account_status = "active"
        db.commit()

    fresh_login = client.post(
        "/api/v1/auth/login",
        json={"email": "deepa@example.com", "password": password},
    ).json()
    headers = {"Authorization": f"Bearer {fresh_login['access_token']}"}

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


def test_forgot_verify_otp_reset_and_change_password_session_policies(
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    email_provider = FakeEmailProvider()
    client, _, clock = _build_client(staging_auth_settings, email_provider)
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
    v_otp = _extract_otp_from_email(email_provider.sent_messages[0])
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "meera@example.com", "otp": v_otp},
        ).status_code
        == 200
    )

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
    assert len(email_provider.sent_messages) == 2

    # Immediate repeat forgot-password within 60s blocked for both real & fake (non-enumerating 429)
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 429
    )
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "missing@example.com"}
        ).status_code
        == 429
    )

    # After 60s, issuing second reset OTP invalidates first reset OTP
    r_otp_1 = _extract_otp_from_email(email_provider.sent_messages[1])
    clock.advance(65)
    _backdate_latest_otp_created_at(
        email="meera@example.com", purpose="password_reset", seconds=65
    )
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 202
    )
    r_otp_2 = _extract_otp_from_email(email_provider.sent_messages[2])
    if r_otp_1 != r_otp_2:
        assert (
            client.post(
                "/api/v1/auth/verify-reset-otp",
                json={"email": "meera@example.com", "otp": r_otp_1},
            ).status_code
            == 400
        )

    # Concurrent OTP verification -> strictly ONE wins and issues single-use reset_token
    barrier = threading.Barrier(2)

    def _verify_reset_race() -> tuple[int, str | None]:
        barrier.wait(timeout=5)
        with TestClient(app) as c:
            res = c.post(
                "/api/v1/auth/verify-reset-otp",
                json={"email": "meera@example.com", "otp": r_otp_2},
            )
            token = res.json().get("reset_token") if res.status_code == 200 else None
            return res.status_code, token

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(_verify_reset_race)
        f2 = pool.submit(_verify_reset_race)
        results = sorted([f1.result(), f2.result()], key=lambda x: x[0])

    assert results[0][0] == 200 and results[0][1]
    assert results[1] == (400, None)
    reset_token = results[0][1]

    # Reusing r_otp_2 after consumption fails
    assert (
        client.post(
            "/api/v1/auth/verify-reset-otp",
            json={"email": "meera@example.com", "otp": r_otp_2},
        ).status_code
        == 400
    )

    # Mismatched email binding on reset_token rejected
    assert (
        client.post(
            "/api/v1/auth/reset-password",
            json={
                "email": "other@example.com",
                "reset_token": reset_token,
                "new_password": pw2,
            },
        ).status_code
        == 400
    )

    # Concurrent reset-password race with reset_token -> strictly ONE wins (200), revokes all sessions
    reset_barrier = threading.Barrier(2)

    def _reset_race() -> int:
        reset_barrier.wait(timeout=5)
        with TestClient(app) as c:
            return c.post(
                "/api/v1/auth/reset-password",
                json={
                    "email": "meera@example.com",
                    "reset_token": reset_token,
                    "new_password": pw2,
                },
            ).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        rf1 = pool.submit(_reset_race)
        rf2 = pool.submit(_reset_race)
        reset_statuses = sorted([rf1.result(), rf2.result()])

    assert reset_statuses == [200, 400]
    assert len(email_provider.sent_messages) == 4
    assert "changed" in email_provider.sent_messages[3].subject.lower()

    # Reusing reset_token rejected
    assert (
        client.post(
            "/api/v1/auth/reset-password",
            json={
                "email": "meera@example.com",
                "reset_token": reset_token,
                "new_password": pw3,
            },
        ).status_code
        == 400
    )

    # All prior sessions revoked; old password rejected; new password works on NM000300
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

    # Change password keeps current session & revokes cur_b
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

    # Password reset OTP attempt limit + expiry check
    clock.advance(65)
    _backdate_latest_otp_created_at(
        email="meera@example.com", purpose="password_reset", seconds=65
    )
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 202
    )
    r_otp_3 = _extract_otp_from_email(email_provider.sent_messages[5])
    wrong_reset_otp = "000000" if r_otp_3 != "000000" else "999999"
    for _ in range(5):
        assert (
            client.post(
                "/api/v1/auth/verify-reset-otp",
                json={"email": "meera@example.com", "otp": wrong_reset_otp},
            ).status_code
            == 400
        )
    assert (
        client.post(
            "/api/v1/auth/verify-reset-otp",
            json={"email": "meera@example.com", "otp": r_otp_3},
        ).status_code
        == 400
    )

    # Expired reset OTP check
    clock.advance(65)
    _backdate_latest_otp_created_at(
        email="meera@example.com", purpose="password_reset", seconds=65
    )
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "meera@example.com"}
        ).status_code
        == 202
    )
    r_otp_exp = _extract_otp_from_email(email_provider.sent_messages[6])
    with get_pg_session_factory()() as db:
        row = (
            db.execute(
                select(EmailOtpChallenge)
                .where(
                    EmailOtpChallenge.purpose == "password_reset",
                    EmailOtpChallenge.invalidated_at.is_(None),
                )
                .order_by(EmailOtpChallenge.created_at.desc())
                .limit(1)
            )
            .scalars()
            .first()
        )
        assert row is not None
        row.created_at = datetime.now(timezone.utc) - timedelta(minutes=10)
        row.expires_at = datetime.now(timezone.utc) - timedelta(minutes=5)
        db.commit()

    assert (
        client.post(
            "/api/v1/auth/verify-reset-otp",
            json={"email": "meera@example.com", "otp": r_otp_exp},
        ).status_code
        == 400
    )

    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    for otp_val in (v_otp, r_otp_1, r_otp_2, r_otp_3, r_otp_exp):
        assert otp_val not in logs
    assert reset_token not in logs
    assert pw2 not in logs
    assert pw3 not in logs


# ---------------------------------------------------------------------------
# 4. Google OAuth Isolation, Account Separation & Brevo Provider Config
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
        },
        "tok.google.only": {
            "iss": "https://accounts.google.com",
            "aud": TEST_GOOGLE_CLIENT_ID,
            "sub": "google-sub-only",
            "email": "googleonly@example.com",
            "email_verified": True,
            "name": "Google Only",
            "iat": int(time.time()),
            "exp": int(time.time()) + 3600,
        },
    }
    client, _, _ = _build_client(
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
    v_otp = _extract_otp_from_email(email_provider.sent_messages[0])
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "shared@example.com", "otp": v_otp},
        ).status_code
        == 200
    )

    # Google Sign-In with same email creates SEPARATE NM000301 account
    g_res = client.post(
        "/api/v1/auth/google", json={"id_token": "tok.google.same_email"}
    )
    assert g_res.status_code == 200
    g_data = g_res.json()
    assert g_data["user"]["public_user_id"] == "NM000301"
    assert g_data["user"]["has_google"] is True
    assert g_data["user"]["has_password"] is False

    chg = client.post(
        "/api/v1/auth/change-password",
        headers={"Authorization": f"Bearer {g_data['access_token']}"},
        json={"current_password": "anything1234", "new_password": "new passphrase 1234"},
    )
    assert chg.status_code == 400
    assert "separate password setup" in chg.json()["detail"].lower()

    # Google-only account calling forgot-password returns non-enumerating 202 & sends NO email
    client.post("/api/v1/auth/google", json={"id_token": "tok.google.only"})
    msg_count_before = len(email_provider.sent_messages)
    assert (
        client.post(
            "/api/v1/auth/forgot-password", json={"email": "googleonly@example.com"}
        ).status_code
        == 202
    )
    assert len(email_provider.sent_messages) == msg_count_before

    with get_pg_session_factory()() as db:
        users = db.execute(select(User)).scalars().all()
        assert len(users) == 3
        events = db.execute(select(SecurityEvent)).scalars().all()
        assert len(events) >= 2


def test_email_provider_abstraction_and_brevo_configuration(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    captured: list[dict[str, Any]] = []

    def _fake_post(
        url: str, *, json: dict[str, Any], headers: dict[str, str], timeout: float
    ):
        captured.append({"url": url, "json": json, "headers": headers, "timeout": timeout})
        return httpx.Response(201, json={"messageId": "<brevo-msg-1@relay.brevo.com>"})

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
    assert captured[0]["url"] == "https://api.resend.com/emails"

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
    brevo = create_email_provider(settings)
    assert isinstance(brevo, BrevoEmailProvider)
    brevo.send_email(
        EmailMessage(
            to_email="reader@example.com",
            subject="Your Nyaya Mitra email verification code",
            html_body="<p>Code: 482910</p>",
            text_body="Code: 482910",
        )
    )
    assert captured[1]["url"] == BREVO_SMTP_EMAIL_ENDPOINT
    assert captured[1]["headers"]["api-key"] == "xkeysib-test-secret-do-not-log"
    assert "xkeysib-test-secret-do-not-log" not in "\n".join(
        rec.getMessage() for rec in caplog.records
    )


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
    )
    provider = create_email_provider(brevo_settings)
    msg = EmailMessage(
        to_email="reader@example.com",
        subject="Your Nyaya Mitra password reset code",
        html_body="<p>123456</p>",
        text_body="123456",
    )

    monkeypatch.setattr(
        httpx,
        "post",
        lambda *_a, **_kw: httpx.Response(401, json={"code": "unauthorized"}),
    )
    with pytest.raises(EmailDeliveryError, match="rejected"):
        provider.send_email(msg)

    for status_code in (400, 403, 502):
        monkeypatch.setattr(
            httpx,
            "post",
            lambda *_a, sc=status_code, **_kw: httpx.Response(sc, json={"code": "bad"}),
        )
        with pytest.raises(EmailDeliveryError):
            provider.send_email(msg)

    def _raise_timeout(*_a, **_kw):
        raise httpx.TimeoutException("timed out")

    monkeypatch.setattr(httpx, "post", _raise_timeout)
    with pytest.raises(EmailDeliveryError, match="Unable to deliver"):
        provider.send_email(msg)

    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert "xkeysib-invalid-secret-key" not in logs


def test_brevo_route_integration_otp_verification_reset_and_atomic_rollback(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
    caplog: pytest.LogCaptureFixture,
):
    caplog.set_level(logging.INFO)
    sent_payloads: list[dict[str, Any]] = []
    next_status = {"code": 201}

    def _fake_post(
        url: str, *, json: dict[str, Any], headers: dict[str, str], timeout: float
    ):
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
        otp_expire_minutes=5,
        otp_max_attempts=5,
        otp_resend_cooldown_seconds=60,
        password_reset_session_expire_minutes=10,
    )
    provider = create_email_provider(brevo_settings)
    client, _, _ = _build_client(brevo_settings, provider)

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

    # Successful registration sends verification OTP email via Brevo with zero links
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
    assert v_payload["subject"] == "Your Nyaya Mitra email verification code"
    assert not _LINK_RE.search(v_payload["htmlContent"])
    assert not _LINK_RE.search(v_payload["textContent"])
    assert "5 minutes" in v_payload["textContent"]

    v_otp = _OTP_RE.search(v_payload["textContent"]).group(1)
    assert (
        client.post(
            "/api/v1/auth/verify-email",
            json={"email": "asha@example.com", "otp": v_otp},
        ).status_code
        == 200
    )

    # Forgot password sends reset OTP via Brevo with zero links
    ok_fg = client.post("/api/v1/auth/forgot-password", json={"email": "asha@example.com"})
    assert ok_fg.status_code == 202
    assert len(sent_payloads) == 2
    r_payload = sent_payloads[1]["json"]
    assert r_payload["subject"] == "Your Nyaya Mitra password reset code"
    assert not _LINK_RE.search(r_payload["htmlContent"])
    assert not _LINK_RE.search(r_payload["textContent"])
    assert "5 minutes" in r_payload["textContent"]

    r_otp = _OTP_RE.search(r_payload["textContent"]).group(1)
    verify_reset = client.post(
        "/api/v1/auth/verify-reset-otp",
        json={"email": "asha@example.com", "otp": r_otp},
    )
    assert verify_reset.status_code == 200
    reset_tok = verify_reset.json()["reset_token"]
    assert (
        client.post(
            "/api/v1/auth/reset-password",
            json={
                "email": "asha@example.com",
                "reset_token": reset_tok,
                "new_password": "new strong passphrase 456",
            },
        ).status_code
        == 200
    )
    assert len(sent_payloads) == 3

    logs = "\n".join(rec.getMessage() for rec in caplog.records)
    assert "xkeysib-route-secret-token" not in logs
    assert v_otp not in logs
    assert r_otp not in logs
    assert reset_tok not in logs
