"""RS256 access tokens and high-entropy refresh-token utilities for Nyaya Mitra."""

from __future__ import annotations

import hashlib
import secrets
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

import jwt
from jwt import InvalidTokenError as PyJWTInvalidTokenError

from app.core.auth_config import AuthSettings


class TokenValidationError(ValueError):
    """Raised when an access token fails signature, algorithm, claim, or expiry checks."""


@dataclass(frozen=True)
class AccessTokenClaims:
    user_id: uuid.UUID
    session_id: uuid.UUID
    role: str
    jti: str
    issued_at: datetime
    expires_at: datetime


def create_access_token(
    *,
    user_id: uuid.UUID,
    session_id: uuid.UUID,
    role: str,
    settings: AuthSettings,
    now: datetime | None = None,
) -> tuple[str, int]:
    """Mint a short-lived (15 min default) RS256 access JWT.

    Returns (encoded_jwt, expires_in_seconds).
    """
    issued_at = now or datetime.now(timezone.utc)
    expires_delta = timedelta(minutes=settings.access_token_expire_minutes)
    expires_at = issued_at + expires_delta

    payload = {
        "iss": settings.jwt_issuer,
        "aud": settings.jwt_audience,
        "sub": str(user_id),
        "sid": str(session_id),
        "role": role,
        "type": "access",
        "jti": str(uuid.uuid4()),
        "iat": int(issued_at.timestamp()),
        "exp": int(expires_at.timestamp()),
    }
    private_pem = settings.load_private_key_pem()
    encoded = jwt.encode(payload, private_pem, algorithm="RS256")
    return encoded, int(expires_delta.total_seconds())


def decode_access_token(
    token: str,
    settings: AuthSettings,
) -> AccessTokenClaims:
    """Strictly verify an RS256 Nyaya Mitra access token and return parsed claims."""
    raw = (token or "").strip()
    if not raw or raw.count(".") != 2:
        raise TokenValidationError("Invalid access token format.")

    try:
        header = jwt.get_unverified_header(raw)
    except PyJWTInvalidTokenError as exc:
        raise TokenValidationError("Malformed access token header.") from exc

    if header.get("alg") != "RS256":
        raise TokenValidationError("Unsupported token signing algorithm.")

    public_pem = settings.load_public_key_pem()
    try:
        payload = jwt.decode(
            raw,
            public_pem,
            algorithms=["RS256"],
            issuer=settings.jwt_issuer,
            audience=settings.jwt_audience,
            options={
                "require": ["exp", "iat", "iss", "aud", "sub", "sid", "jti", "type"],
                "verify_signature": True,
                "verify_exp": True,
                "verify_iat": True,
                "verify_iss": True,
                "verify_aud": True,
            },
        )
    except PyJWTInvalidTokenError as exc:
        raise TokenValidationError("Invalid or expired access token.") from exc

    if payload.get("type") != "access":
        raise TokenValidationError("Invalid token type.")

    try:
        user_id = uuid.UUID(str(payload["sub"]))
        session_id = uuid.UUID(str(payload["sid"]))
    except (ValueError, KeyError, TypeError) as exc:
        raise TokenValidationError("Token contains invalid subject or session identifier.") from exc

    role = str(payload.get("role") or "").strip()
    jti = str(payload.get("jti") or "").strip()
    if not role or not jti:
        raise TokenValidationError("Token missing required claims.")

    return AccessTokenClaims(
        user_id=user_id,
        session_id=session_id,
        role=role,
        jti=jti,
        issued_at=datetime.fromtimestamp(int(payload["iat"]), tz=timezone.utc),
        expires_at=datetime.fromtimestamp(int(payload["exp"]), tz=timezone.utc),
    )


def generate_refresh_token() -> str:
    """Generate a high-entropy opaque refresh token (~384 bits)."""
    return secrets.token_urlsafe(48)


def hash_refresh_token(raw_token: str) -> str:
    """Hash a raw refresh token deterministically with SHA-256 for DB storage."""
    clean = (raw_token or "").strip()
    if not clean:
        raise ValueError("Refresh token cannot be empty.")
    return hashlib.sha256(clean.encode("utf-8")).hexdigest()
