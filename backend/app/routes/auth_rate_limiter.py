"""PostgreSQL-backed shared authentication rate limiter and trusted-proxy client IP resolver."""

from __future__ import annotations

import hashlib
import hmac
import ipaddress
import os
import threading
from collections.abc import Callable
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, Request, status
from sqlalchemy import case, delete, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session, sessionmaker

from app.core.auth_config import (
    AuthConfigurationError,
    AuthSettings,
    get_auth_settings,
    parse_trusted_proxy_networks,
)
from app.db.account_models import AuthRateLimit
from app.db.pg_database import get_pg_session_factory


class AuthRateLimiter:
    """PostgreSQL-backed, concurrency-safe authentication rate limiter & lockout tracker.

    Shares fixed-window counters, failed-login lockouts, and OTP resend cooldowns
    across all workers and server restarts using atomic ``INSERT ... ON CONFLICT DO UPDATE``
    row locks. Sensitive identifiers are stored strictly as keyed HMAC-SHA256 digests.
    """

    def __init__(
        self,
        *,
        max_requests: int = 30,
        window_seconds: int = 60,
        enforce_route_limits: bool = True,
        max_login_failures: int = 8,
        login_failure_window_seconds: int = 300,
        time_fn: Callable[[], float] | None = None,
        session_factory: Callable[[], sessionmaker[Session]] | None = None,
        hash_key: bytes | None = None,
        cleanup_interval: int = 50,
    ) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self.enforce_route_limits = enforce_route_limits
        self.max_login_failures = max_login_failures
        self.login_failure_window_seconds = login_failure_window_seconds
        self._time_fn = time_fn
        self._session_factory_provider = session_factory or get_pg_session_factory
        self._cached_hash_key: bytes | None = hash_key
        self._cleanup_interval = max(1, cleanup_interval)
        self._write_counter = 0
        self._lock = threading.Lock()

    def _now_utc(self) -> datetime:
        if self._time_fn is not None:
            return datetime.fromtimestamp(float(self._time_fn()), tz=timezone.utc)
        return datetime.now(timezone.utc)

    def _resolve_hash_key(self) -> bytes:
        if self._cached_hash_key is not None:
            return self._cached_hash_key
        with self._lock:
            if self._cached_hash_key is not None:
                return self._cached_hash_key
            raw_secret = os.getenv("RATE_LIMIT_HASH_SECRET", "").strip()
            if not raw_secret:
                try:
                    settings = get_auth_settings()
                    raw_secret = settings.rate_limit_hash_secret
                    if not raw_secret:
                        try:
                            raw_secret = settings.load_public_key_pem()
                        except AuthConfigurationError:
                            raw_secret = (
                                f"{settings.jwt_issuer}:{settings.jwt_audience}"
                            )
                except Exception:
                    raw_secret = "nyaya-mitra-rate-limit-fallback"
            self._cached_hash_key = hashlib.sha256(
                f"nyaya-mitra-rl:{raw_secret}".encode("utf-8")
            ).digest()
            return self._cached_hash_key

    def bucket_key_for(self, scope: str, identifier: str) -> str:
        """Compute deterministic keyed HMAC-SHA256 storage key (no plaintext PII/IP)."""
        msg = f"{scope}:{identifier}".encode("utf-8")
        return hmac.new(self._resolve_hash_key(), msg, hashlib.sha256).hexdigest()

    def _get_session(self) -> Session:
        return self._session_factory_provider()()

    def _maybe_cleanup_expired(self, db: Session, now: datetime) -> None:
        with self._lock:
            self._write_counter += 1
            should_clean = (self._write_counter % self._cleanup_interval) == 0
        if should_clean:
            db.execute(delete(AuthRateLimit).where(AuthRateLimit.expires_at <= now))

    def _atomic_increment_bucket(
        self,
        *,
        scope: str,
        raw_key: str,
        window_seconds: int,
    ) -> int:
        now = self._now_utc()
        new_expires_at = now + timedelta(seconds=window_seconds)
        bucket_key = self.bucket_key_for(scope, raw_key)

        with self._get_session() as db:
            stmt = (
                pg_insert(AuthRateLimit)
                .values(
                    bucket_key=bucket_key,
                    scope=scope,
                    attempt_count=1,
                    window_started_at=now,
                    expires_at=new_expires_at,
                    updated_at=now,
                )
                .on_conflict_do_update(
                    index_elements=[AuthRateLimit.bucket_key],
                    set_={
                        "scope": scope,
                        "window_started_at": case(
                            (AuthRateLimit.expires_at <= now, now),
                            else_=AuthRateLimit.window_started_at,
                        ),
                        "expires_at": case(
                            (AuthRateLimit.expires_at <= now, new_expires_at),
                            else_=AuthRateLimit.expires_at,
                        ),
                        "attempt_count": case(
                            (AuthRateLimit.expires_at <= now, 1),
                            else_=AuthRateLimit.attempt_count + 1,
                        ),
                        "updated_at": now,
                    },
                )
                .returning(AuthRateLimit.attempt_count)
            )
            count = int(db.execute(stmt).scalar_one())
            self._maybe_cleanup_expired(db, now)
            db.commit()
            return count

    def check(
        self,
        key: str,
        *,
        max_requests: int | None = None,
        window_seconds: int | None = None,
        scope: str = "route",
    ) -> None:
        effective_window = max(
            1,
            int(
                window_seconds
                if (self.enforce_route_limits and window_seconds is not None)
                else self.window_seconds
            ),
        )
        effective_max = max(
            1,
            int(
                min(self.max_requests, max_requests)
                if (self.enforce_route_limits and max_requests is not None)
                else self.max_requests
            ),
        )
        attempt_count = self._atomic_increment_bucket(
            scope=scope,
            raw_key=key,
            window_seconds=effective_window,
        )
        if attempt_count > effective_max:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many authentication requests. Please wait and try again.",
            )

    def check_otp_cooldown(
        self,
        *,
        purpose: str,
        normalized_email: str,
        cooldown_seconds: int = 60,
    ) -> None:
        if cooldown_seconds <= 0:
            return
        now = self._now_utc()
        bucket_key = self.bucket_key_for(
            "otp_cooldown", f"{purpose}:{normalized_email}"
        )
        with self._get_session() as db:
            expires_at = db.execute(
                select(AuthRateLimit.expires_at).where(
                    AuthRateLimit.bucket_key == bucket_key,
                    AuthRateLimit.expires_at > now,
                )
            ).scalar_one_or_none()
        if expires_at is not None:
            remaining = max(1, int((expires_at - now).total_seconds() + 0.999))
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Please wait {remaining} seconds before requesting a new verification code.",
            )

    def record_otp_sent(
        self,
        *,
        purpose: str,
        normalized_email: str,
        cooldown_seconds: int = 60,
    ) -> None:
        effective_cooldown = max(1, int(cooldown_seconds))
        now = self._now_utc()
        expires_at = now + timedelta(seconds=effective_cooldown)
        bucket_key = self.bucket_key_for(
            "otp_cooldown", f"{purpose}:{normalized_email}"
        )
        with self._get_session() as db:
            stmt = (
                pg_insert(AuthRateLimit)
                .values(
                    bucket_key=bucket_key,
                    scope="otp_cooldown",
                    attempt_count=1,
                    window_started_at=now,
                    expires_at=expires_at,
                    updated_at=now,
                )
                .on_conflict_do_update(
                    index_elements=[AuthRateLimit.bucket_key],
                    set_={
                        "scope": "otp_cooldown",
                        "attempt_count": 1,
                        "window_started_at": now,
                        "expires_at": expires_at,
                        "updated_at": now,
                    },
                )
            )
            db.execute(stmt)
            self._maybe_cleanup_expired(db, now)
            db.commit()

    def clear_otp_cooldown(self, *, purpose: str, normalized_email: str) -> None:
        bucket_key = self.bucket_key_for(
            "otp_cooldown", f"{purpose}:{normalized_email}"
        )
        with self._get_session() as db:
            db.execute(
                delete(AuthRateLimit).where(AuthRateLimit.bucket_key == bucket_key)
            )
            db.commit()

    def check_login_lockout(self, normalized_email: str) -> None:
        now = self._now_utc()
        bucket_key = self.bucket_key_for("login_fail", normalized_email)
        with self._get_session() as db:
            attempt_count = db.execute(
                select(AuthRateLimit.attempt_count).where(
                    AuthRateLimit.bucket_key == bucket_key,
                    AuthRateLimit.expires_at > now,
                )
            ).scalar_one_or_none()
        if attempt_count is not None and attempt_count >= self.max_login_failures:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many failed login attempts. Please wait before trying again.",
            )

    def record_login_failure(self, normalized_email: str) -> None:
        self._atomic_increment_bucket(
            scope="login_fail",
            raw_key=normalized_email,
            window_seconds=max(1, int(self.login_failure_window_seconds)),
        )

    def clear_login_failures(self, normalized_email: str) -> None:
        bucket_key = self.bucket_key_for("login_fail", normalized_email)
        with self._get_session() as db:
            db.execute(
                delete(AuthRateLimit).where(AuthRateLimit.bucket_key == bucket_key)
            )
            db.commit()

    def cleanup_expired(self, *, now: datetime | None = None) -> int:
        cutoff = now or self._now_utc()
        with self._get_session() as db:
            result = db.execute(
                delete(AuthRateLimit).where(AuthRateLimit.expires_at <= cutoff)
            )
            db.commit()
            return int(result.rowcount or 0)

    def reset(self) -> None:
        with self._get_session() as db:
            db.execute(delete(AuthRateLimit))
            db.commit()



def resolve_client_ip(request: Request, settings: AuthSettings) -> str:
    """Resolve the client IP securely, trusting X-Forwarded-For only behind trusted proxies."""
    peer_raw = (request.client.host if request.client else "").strip()
    try:
        peer_ip = ipaddress.ip_address(peer_raw) if peer_raw else None
    except ValueError:
        peer_ip = None

    peer_fallback = str(peer_ip) if peer_ip is not None else (peer_raw or "unknown")

    if (
        not settings.trust_proxy_headers
        or peer_ip is None
        or not settings.trusted_proxy_cidrs
    ):
        return peer_fallback

    trusted_nets = parse_trusted_proxy_networks(settings.trusted_proxy_cidrs)
    if not any(peer_ip in net for net in trusted_nets):
        return str(peer_ip)

    raw_xff = request.headers.get("x-forwarded-for", "").strip()
    if not raw_xff:
        return str(peer_ip)

    parts = [part.strip() for part in raw_xff.split(",") if part.strip()]
    if not parts:
        return str(peer_ip)

    parsed_hops: list[ipaddress.IPv4Address | ipaddress.IPv6Address] = []
    for part in parts:
        try:
            parsed_hops.append(ipaddress.ip_address(part))
        except ValueError:
            # Fail safely on any malformed forwarded entry instead of trusting spoofed input.
            return str(peer_ip)

    for hop in reversed(parsed_hops):
        if not any(hop in net for net in trusted_nets):
            return str(hop)

    return str(parsed_hops[0])


def _client_ip(request: Request, settings: AuthSettings) -> str:
    return resolve_client_ip(request, settings)

