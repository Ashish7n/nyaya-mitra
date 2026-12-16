"""Google ID-token verification using Google's official JWKS/public-key verification."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable

from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token

from app.core.auth_config import AuthSettings

_GOOGLE_ISSUERS = {"accounts.google.com", "https://accounts.google.com"}


class GoogleTokenVerificationError(ValueError):
    """Raised when a Google ID token fails signature, issuer, audience, or claim validation."""


@dataclass(frozen=True)
class VerifiedGoogleIdentity:
    subject: str
    email: str
    email_verified: bool
    display_name: str
    issued_at: int | None = None
    auth_time: int | None = None


_cached_google_request: google_requests.Request | None = None


def _get_google_request() -> google_requests.Request:
    global _cached_google_request
    if _cached_google_request is None:
        _cached_google_request = google_requests.Request()
    return _cached_google_request


VerifyTokenFn = Callable[[str, Any, Any], dict[str, Any]]


def verify_google_id_token(
    raw_id_token: str,
    settings: AuthSettings,
    *,
    verify_fn: VerifyTokenFn | None = None,
    transport_request: Any | None = None,
) -> VerifiedGoogleIdentity:
    """Verify a Google ID token independently against Google's published keys.

    Validates cryptographic signature, issuer, configured audience(s), expiry,
    non-empty `sub`, verified email status, and extracts display name safely.
    """
    token = (raw_id_token or "").strip()
    if not token or token.count(".") != 2:
        raise GoogleTokenVerificationError("Malformed Google ID token.")

    allowed_audiences = settings.require_google_client_ids()
    verifier = verify_fn or google_id_token.verify_oauth2_token
    request_adapter = transport_request or _get_google_request()

    last_error: Exception | None = None
    claims: dict[str, Any] | None = None

    # Validate signature, exp, iat, and audience strictly against allowed client IDs.
    for audience in allowed_audiences:
        try:
            claims = verifier(token, request_adapter, audience)
            break
        except ValueError as exc:
            last_error = exc
        except Exception as exc:
            last_error = exc

    if claims is None:
        raise GoogleTokenVerificationError(
            "Invalid, expired, or wrong-audience Google ID token."
        ) from last_error

    issuer = str(claims.get("iss") or "").strip()
    if issuer not in _GOOGLE_ISSUERS:
        raise GoogleTokenVerificationError("Invalid Google token issuer.")

    aud = claims.get("aud")
    if isinstance(aud, str):
        aud_valid = aud in allowed_audiences
    elif isinstance(aud, list):
        aud_valid = any(str(item) in allowed_audiences for item in aud)
    else:
        aud_valid = False
    if not aud_valid:
        raise GoogleTokenVerificationError("Google token audience mismatch.")

    subject = str(claims.get("sub") or "").strip()
    if not subject:
        raise GoogleTokenVerificationError("Google ID token is missing subject (sub).")

    if claims.get("email_verified") is not True:
        raise GoogleTokenVerificationError("Google account email is not verified.")

    email = str(claims.get("email") or "").strip().lower()
    if not email or "@" not in email:
        raise GoogleTokenVerificationError("Google ID token is missing a valid email.")

    raw_name = str(claims.get("name") or "").strip()
    fallback_name = email.split("@", 1)[0][:100]
    display_name = (raw_name or fallback_name or "Nyaya Mitra User")[:100].strip()

    raw_iat = claims.get("iat")
    raw_auth_time = claims.get("auth_time")
    issued_at = int(raw_iat) if isinstance(raw_iat, (int, float)) else None
    auth_time = int(raw_auth_time) if isinstance(raw_auth_time, (int, float)) else None

    return VerifiedGoogleIdentity(
        subject=subject,
        email=email,
        email_verified=True,
        display_name=display_name,
        issued_at=issued_at,
        auth_time=auth_time,
    )
