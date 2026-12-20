"""Backend security verification tests for CORS fail-closed config, trusted proxy IP validation,
and PostgreSQL-backed concurrency-safe shared authentication rate limiting.
"""

from __future__ import annotations

import sys
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from pathlib import Path
from typing import Any

import pytest
from fastapi import HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.testclient import TestClient
from sqlalchemy import select
from starlette.requests import Request

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.auth_config import (  # noqa: E402
    AuthConfigurationError,
    AuthSettings,
    get_auth_settings,
    resolve_cors_settings,
)
from app.db.account_models import AuthRateLimit, SecurityEvent  # noqa: E402
from app.db.pg_database import get_pg_session_factory  # noqa: E402
from app.routes.api_v1_routes import (  # noqa: E402
    AuthRateLimiter,
    get_email_provider_dependency,
    get_rate_limiter,
    resolve_client_ip,
)
from conftest import FakeEmailProvider, TEST_GOOGLE_CLIENT_ID  # noqa: E402
from main import app, create_app  # noqa: E402


class _ManualClock:
    def __init__(self, initial: float = 20_000.0) -> None:
        self.now = initial

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


def _make_scope_request(
    *,
    peer_host: str,
    headers: dict[str, str] | None = None,
) -> Request:
    raw_headers = [
        (k.lower().encode("latin-1"), v.encode("latin-1"))
        for k, v in (headers or {}).items()
    ]
    scope: dict[str, Any] = {
        "type": "http",
        "method": "POST",
        "path": "/api/v1/auth/login",
        "headers": raw_headers,
        "client": (peer_host, 54321),
        "scheme": "http",
        "server": ("api.local", 80),
        "query_string": b"",
    }
    return Request(scope)


def _settings_with_proxy(
    base: AuthSettings,
    *,
    trust_proxy_headers: bool,
    trusted_proxy_cidrs: tuple[str, ...],
) -> AuthSettings:
    return AuthSettings(
        environment=base.environment,
        google_client_ids=(TEST_GOOGLE_CLIENT_ID,),
        jwt_private_key_path=base.jwt_private_key_path,
        jwt_public_key_path=base.jwt_public_key_path,
        jwt_private_key_pem=base.jwt_private_key_pem,
        jwt_public_key_pem=base.jwt_public_key_pem,
        jwt_issuer=base.jwt_issuer,
        jwt_audience=base.jwt_audience,
        access_token_expire_minutes=base.access_token_expire_minutes,
        refresh_token_expire_days=base.refresh_token_expire_days,
        deletion_reauth_max_age_seconds=base.deletion_reauth_max_age_seconds,
        email_provider=base.email_provider,
        email_api_key=base.email_api_key,
        email_from_address=base.email_from_address,
        email_from_name=base.email_from_name,
        otp_expire_minutes=base.otp_expire_minutes,
        otp_max_attempts=base.otp_max_attempts,
        otp_resend_cooldown_seconds=base.otp_resend_cooldown_seconds,
        password_reset_session_expire_minutes=base.password_reset_session_expire_minutes,
        trust_proxy_headers=trust_proxy_headers,
        trusted_proxy_cidrs=trusted_proxy_cidrs,
        rate_limit_hash_secret="test-rate-limit-hash-secret",
    )


# ---------------------------------------------------------------------------
# 1. CORS Configuration & Startup Env Tests
# ---------------------------------------------------------------------------


def test_cors_production_fails_closed_on_missing_empty_wildcard_or_http():
    for bad_origins in (
        None,
        "",
        "   ",
        "*",
        "https://app.nyayamitra.in,*",
        "http://app.nyayamitra.in",
        "not-a-url",
        "none,https://app.nyayamitra.in",
    ):
        with pytest.raises(AuthConfigurationError):
            resolve_cors_settings(environment="production", raw_origins=bad_origins)


def test_cors_production_none_allows_native_clients_and_blocks_browsers():
    for raw in ("none", "NONE", "  None  "):
        origins, creds = resolve_cors_settings(
            environment="production",
            raw_origins=raw,
        )
        assert origins == []
        assert creds is False

    prod_app = create_app(
        environment="production",
        allowed_origins_raw="none",
    )
    cors_layers = [m for m in prod_app.user_middleware if m.cls is CORSMiddleware]
    assert len(cors_layers) == 1
    assert cors_layers[0].kwargs["allow_origins"] == []
    assert cors_layers[0].kwargs["allow_credentials"] is False

    client = TestClient(prod_app)

    # Origin-less native Android GET request succeeds with no permissive CORS headers.
    get_res = client.get("/")
    assert get_res.status_code == 200
    assert "access-control-allow-origin" not in get_res.headers
    assert "access-control-allow-credentials" not in get_res.headers

    # Origin-less native Android POST request is not blocked by CORS (reaches validation/route).
    post_res = client.post("/api/v1/auth/login", json={})
    assert post_res.status_code != 400 or "cors" not in post_res.text.lower()
    assert "access-control-allow-origin" not in post_res.headers

    # Cross-origin browser OPTIONS preflight is rejected with no permissive CORS headers.
    preflight = client.options(
        "/sections/?page=1&page_size=1",
        headers={
            "Origin": "https://evil.example.com",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert preflight.status_code == 400
    assert "access-control-allow-origin" not in preflight.headers
    assert "access-control-allow-credentials" not in preflight.headers

    # Cross-origin browser GET receives no permissive CORS headers.
    browser_get = client.get(
        "/",
        headers={"Origin": "https://evil.example.com"},
    )
    assert "access-control-allow-origin" not in browser_get.headers
    assert "access-control-allow-credentials" not in browser_get.headers


def test_cors_production_and_staging_explicit_web_origins():
    prod_origins, prod_creds = resolve_cors_settings(
        environment="production",
        raw_origins="https://app.nyayamitra.in/, https://admin.nyayamitra.in",
    )
    assert prod_origins == ["https://app.nyayamitra.in", "https://admin.nyayamitra.in"]
    assert prod_creds is True

    prod_app = create_app(
        environment="production",
        allowed_origins_raw="https://app.nyayamitra.in",
    )
    cors_layers = [m for m in prod_app.user_middleware if m.cls is CORSMiddleware]
    assert len(cors_layers) == 1
    assert cors_layers[0].kwargs["allow_origins"] == ["https://app.nyayamitra.in"]
    assert cors_layers[0].kwargs["allow_credentials"] is True

    # Non-production preserves local Flutter Web dev origins explicitly and via wildcard fallback.
    dev_origins, dev_creds = resolve_cors_settings(
        environment="staging",
        raw_origins="http://localhost:7357, http://127.0.0.1:7357",
    )
    assert dev_origins == ["http://localhost:7357", "http://127.0.0.1:7357"]
    assert dev_creds is True

    fallback_origins, fallback_creds = resolve_cors_settings(
        environment="staging",
        raw_origins="",
    )
    assert fallback_origins == ["*"]
    assert fallback_creds is False


def test_create_app_loads_backend_env_before_reading_cors(
    monkeypatch: pytest.MonkeyPatch,
):
    calls: list[str] = []
    monkeypatch.delenv("ALLOWED_ORIGINS", raising=False)

    def _fake_load_backend_env() -> None:
        calls.append("loaded")
        monkeypatch.setenv("ALLOWED_ORIGINS", "https://loaded-from-env.nyayamitra.in")

    monkeypatch.setattr("main.load_backend_env", _fake_load_backend_env)
    monkeypatch.setattr("app.core.auth_config.load_backend_env", _fake_load_backend_env)

    test_app = create_app(environment="production")
    assert calls, "Expected load_backend_env() before resolving CORS"
    cors_layers = [m for m in test_app.user_middleware if m.cls is CORSMiddleware]
    assert cors_layers[0].kwargs["allow_origins"] == [
        "https://loaded-from-env.nyayamitra.in"
    ]


# ---------------------------------------------------------------------------
# 2. Trusted Proxy & Spoofed Forwarded Header Tests
# ---------------------------------------------------------------------------


def test_forwarded_ip_rejected_when_disabled_or_untrusted_peer(
    staging_auth_settings: AuthSettings,
):
    disabled_settings = _settings_with_proxy(
        staging_auth_settings,
        trust_proxy_headers=False,
        trusted_proxy_cidrs=("10.0.0.0/8",),
    )
    req_from_proxy = _make_scope_request(
        peer_host="10.0.0.5",
        headers={"X-Forwarded-For": "203.0.113.99"},
    )
    assert resolve_client_ip(req_from_proxy, disabled_settings) == "10.0.0.5"

    enabled_settings = _settings_with_proxy(
        staging_auth_settings,
        trust_proxy_headers=True,
        trusted_proxy_cidrs=("10.0.0.0/8",),
    )
    req_spoofed_direct = _make_scope_request(
        peer_host="198.51.100.7",
        headers={"X-Forwarded-For": "203.0.113.99"},
    )
    assert resolve_client_ip(req_spoofed_direct, enabled_settings) == "198.51.100.7"


def test_forwarded_ip_walks_rightmost_untrusted_and_rejects_malformed(
    staging_auth_settings: AuthSettings,
):
    enabled_settings = _settings_with_proxy(
        staging_auth_settings,
        trust_proxy_headers=True,
        trusted_proxy_cidrs=("10.0.0.0/8", "127.0.0.1/32"),
    )

    # Spoofed left-most entry is bypassed when walking right-to-left past trusted proxies.
    multi_hop = _make_scope_request(
        peer_host="10.1.2.3",
        headers={"X-Forwarded-For": "1.1.1.1, 198.51.100.44, 10.9.8.7"},
    )
    assert resolve_client_ip(multi_hop, enabled_settings) == "198.51.100.44"

    # Malformed X-Forwarded-For fails closed to peer IP.
    malformed = _make_scope_request(
        peer_host="10.1.2.3",
        headers={"X-Forwarded-For": "203.0.113.10, bad-host;drop"},
    )
    assert resolve_client_ip(malformed, enabled_settings) == "10.1.2.3"


def test_proxy_settings_validation_and_spoofed_header_rate_limit_integration(
    monkeypatch: pytest.MonkeyPatch,
    staging_auth_settings: AuthSettings,
):
    monkeypatch.setenv("TRUST_PROXY_HEADERS", "true")
    monkeypatch.delenv("TRUSTED_PROXY_CIDRS", raising=False)
    get_auth_settings.cache_clear()
    try:
        with pytest.raises(AuthConfigurationError):
            get_auth_settings()
    finally:
        monkeypatch.delenv("TRUST_PROXY_HEADERS", raising=False)
        get_auth_settings.cache_clear()

    # Over HTTP routes, spoofed X-Forwarded-For cannot bypass rate limits or poison security_events.
    disabled_settings = _settings_with_proxy(
        staging_auth_settings,
        trust_proxy_headers=False,
        trusted_proxy_cidrs=("10.0.0.0/8",),
    )
    email_provider = FakeEmailProvider()
    limiter = AuthRateLimiter(
        max_requests=2,
        window_seconds=300,
        enforce_route_limits=True,
    )
    app.dependency_overrides[get_auth_settings] = lambda: disabled_settings
    app.dependency_overrides[get_email_provider_dependency] = lambda: email_provider
    app.dependency_overrides[get_rate_limiter] = lambda: limiter
    client = TestClient(app, client=("198.51.100.77", 40000))

    assert (
        client.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-For": "203.0.113.1"},
            json={"email": "spoof@example.com", "password": "wrong password attempt"},
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-For": "203.0.113.2"},
            json={"email": "spoof@example.com", "password": "wrong password attempt"},
        ).status_code
        == 401
    )
    # 3rd request even with a new spoofed header shares the real peer IP bucket -> 429!
    assert (
        client.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-For": "203.0.113.3"},
            json={"email": "spoof@example.com", "password": "wrong password attempt"},
        ).status_code
        == 429
    )

    with get_pg_session_factory()() as db:
        events = db.execute(select(SecurityEvent)).scalars().all()
        assert events
        assert all(ev.ip_address == "198.51.100.77" for ev in events)


# ---------------------------------------------------------------------------
# 3. PostgreSQL Shared Rate Limiter (Multi-Worker, Concurrency, Expiry, Privacy)
# ---------------------------------------------------------------------------


def test_pg_shared_rate_limiter_persists_across_workers_hashes_keys_and_cleans_expiry():
    clock = _ManualClock(30_000.0)
    secret = b"shared-worker-hmac-key"
    worker_a = AuthRateLimiter(
        max_requests=3,
        window_seconds=120,
        enforce_route_limits=True,
        max_login_failures=2,
        login_failure_window_seconds=300,
        time_fn=clock,
        hash_key=secret,
    )
    # Simulated second Uvicorn worker / process restart (fresh object, no shared memory).
    worker_b = AuthRateLimiter(
        max_requests=3,
        window_seconds=120,
        enforce_route_limits=True,
        max_login_failures=2,
        login_failure_window_seconds=300,
        time_fn=clock,
        hash_key=secret,
    )

    sensitive_email = f"privacy-{uuid.uuid4().hex[:8]}@example.com"
    sensitive_ip = "203.0.113.88"

    worker_a.check(f"/api/v1/auth/login:{sensitive_ip}", scope="route")
    worker_a.check(f"/api/v1/auth/login:{sensitive_ip}", scope="route")
    worker_b.check(f"/api/v1/auth/login:{sensitive_ip}", scope="route")
    with pytest.raises(HTTPException) as blocked:
        worker_b.check(f"/api/v1/auth/login:{sensitive_ip}", scope="route")
    assert blocked.value.status_code == 429

    # Shared login failure lockout & OTP cooldown across independent limiter instances.
    worker_a.record_login_failure(sensitive_email)
    worker_b.record_login_failure(sensitive_email)
    with pytest.raises(HTTPException) as lockout:
        worker_a.check_login_lockout(sensitive_email)
    assert lockout.value.status_code == 429

    worker_a.record_otp_sent(
        purpose="email_verification",
        normalized_email=sensitive_email,
        cooldown_seconds=60,
    )
    with pytest.raises(HTTPException) as cooldown:
        worker_b.check_otp_cooldown(
            purpose="email_verification",
            normalized_email=sensitive_email,
            cooldown_seconds=60,
        )
    assert cooldown.value.status_code == 429

    # Verify keyed hashes never store raw email or raw IP in PostgreSQL.
    with get_pg_session_factory()() as db:
        rows = db.execute(select(AuthRateLimit)).scalars().all()
        assert len(rows) == 3
        for row in rows:
            assert sensitive_email not in row.bucket_key
            assert sensitive_ip not in row.bucket_key
            assert len(row.bucket_key) == 64

    # Advancing clock past expiry removes only expired rows on partial expiry, then all remaining.
    clock.advance(200)
    assert worker_b.cleanup_expired() == 2
    clock.advance(101)
    deleted = worker_b.cleanup_expired()
    assert deleted == 1
    with get_pg_session_factory()() as db:
        assert db.execute(select(AuthRateLimit)).scalars().all() == []


def test_pg_shared_rate_limiter_atomic_concurrency():
    clock = _ManualClock(40_000.0)
    secret = b"concurrent-hmac-key"
    shared_key = f"/api/v1/auth/register:conc-{uuid.uuid4().hex[:6]}"

    def _hit(_idx: int) -> int:
        # Each worker thread constructs an isolated instance sharing only PostgreSQL.
        worker = AuthRateLimiter(
            max_requests=4,
            window_seconds=120,
            enforce_route_limits=True,
            time_fn=clock,
            hash_key=secret,
        )
        try:
            worker.check(shared_key, max_requests=4, window_seconds=120, scope="route")
            return 200
        except HTTPException as exc:
            return exc.status_code

    with ThreadPoolExecutor(max_workers=8) as pool:
        statuses = list(pool.map(_hit, range(10)))

    assert statuses.count(200) == 4
    assert statuses.count(429) == 6


def test_legal_endpoints_do_not_query_postgres(monkeypatch: pytest.MonkeyPatch):
    def _fail_pg(*_args, **_kwargs):
        raise AssertionError("SQLite legal endpoint must not touch PostgreSQL")

    monkeypatch.setattr("app.routes.api_v1_routes.get_pg_session", _fail_pg)
    monkeypatch.setattr("app.db.pg_database.get_pg_session_factory", _fail_pg)
    client = TestClient(app)

    assert client.get("/").status_code == 200
    assert client.get("/chapters/?act=bns").status_code == 200
    assert client.get("/sections/42?act=bns").status_code == 200
    assert client.get("/sections/42/language/te?act=bns").status_code == 200
