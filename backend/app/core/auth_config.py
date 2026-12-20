"""Authentication, JWT, email delivery, and OTP security configuration."""

from __future__ import annotations

import ipaddress
import os
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlparse

from app.db.pg_database import load_backend_env

_BACKEND_DIR = Path(__file__).resolve().parents[2]
_REPO_ROOT = _BACKEND_DIR.parent


class AuthConfigurationError(RuntimeError):
    """Raised when required authentication or signing settings are missing or invalid."""


def _resolve_existing_path(raw_path: str) -> Path:
    candidate = Path(raw_path.strip())
    if candidate.is_absolute():
        return candidate
    for base in (Path.cwd(), _REPO_ROOT, _BACKEND_DIR):
        resolved = (base / candidate).resolve()
        if resolved.exists():
            return resolved
    return (_REPO_ROOT / candidate).resolve()


def parse_bool_env(name: str, raw_value: str | None, *, default: bool = False) -> bool:
    if raw_value is None:
        return default
    cleaned = raw_value.strip().lower()
    if not cleaned:
        return default
    if cleaned in {"1", "true", "yes", "on"}:
        return True
    if cleaned in {"0", "false", "no", "off"}:
        return False
    raise AuthConfigurationError(f"{name} must be a boolean ('true' or 'false').")


def parse_trusted_proxy_networks(
    cidrs: tuple[str, ...],
) -> tuple[ipaddress.IPv4Network | ipaddress.IPv6Network, ...]:
    networks: list[ipaddress.IPv4Network | ipaddress.IPv6Network] = []
    for raw in cidrs:
        clean = (raw or "").strip()
        if not clean:
            continue
        try:
            networks.append(ipaddress.ip_network(clean, strict=False))
        except ValueError as exc:
            raise AuthConfigurationError(
                f"Invalid TRUSTED_PROXY_CIDRS entry: '{clean}'"
            ) from exc
    return tuple(networks)


def resolve_cors_settings(
    *,
    environment: str | None = None,
    raw_origins: str | None = None,
) -> tuple[list[str], bool]:
    """Resolve CORS origins after backend env loading."""
    load_backend_env()
    env = (
        (environment if environment is not None else os.getenv("ENVIRONMENT", "staging"))
        .strip()
        .lower()
        or "staging"
    )
    raw = (
        raw_origins
        if raw_origins is not None
        else os.getenv("ALLOWED_ORIGINS", "")
    ).strip()

    if not raw:
        if env == "production":
            raise AuthConfigurationError(
                "ALLOWED_ORIGINS must be explicitly configured with HTTPS origins in production "
                "(or set to 'none' for native/mobile-only deployments)."
            )
        return ["*"], False

    if raw.lower() == "none":
        return [], False

    origins = [origin.strip().rstrip("/") for origin in raw.split(",") if origin.strip()]
    if not origins:
        if env == "production":
            raise AuthConfigurationError(
                "ALLOWED_ORIGINS must contain at least one explicit origin in production."
            )
        return ["*"], False

    has_wildcard = any("*" in origin for origin in origins)
    if env == "production" and has_wildcard:
        raise AuthConfigurationError(
            "ALLOWED_ORIGINS cannot contain wildcard '*' in production."
        )

    for origin in origins:
        if origin == "*":
            continue
        parsed = urlparse(origin)
        if not parsed.scheme or not parsed.netloc or parsed.path not in {"", "/"}:
            raise AuthConfigurationError(
                f"Invalid CORS origin in ALLOWED_ORIGINS: '{origin}'"
            )
        if env == "production" and parsed.scheme.lower() != "https":
            raise AuthConfigurationError(
                f"Production ALLOWED_ORIGINS must use HTTPS: '{origin}'"
            )

    if has_wildcard:
        return ["*"], False

    return origins, True


@dataclass(frozen=True)
class AuthSettings:
    environment: str
    google_client_ids: tuple[str, ...]
    jwt_private_key_path: str
    jwt_public_key_path: str
    jwt_private_key_pem: str = field(repr=False)
    jwt_public_key_pem: str = field(repr=False)
    jwt_issuer: str
    jwt_audience: str
    access_token_expire_minutes: int
    refresh_token_expire_days: int
    deletion_reauth_max_age_seconds: int = 300
    email_provider: str = ""
    email_api_key: str = field(default="", repr=False)
    brevo_api_key: str = field(default="", repr=False)
    email_from_address: str = ""
    email_from_name: str = "Nyaya Mitra"
    otp_expire_minutes: int = 5
    otp_max_attempts: int = 5
    otp_resend_cooldown_seconds: int = 60
    password_reset_session_expire_minutes: int = 10
    trust_proxy_headers: bool = False
    trusted_proxy_cidrs: tuple[str, ...] = ()
    rate_limit_hash_secret: str = field(default="", repr=False)

    def require_google_client_ids(self) -> tuple[str, ...]:
        if not self.google_client_ids:
            raise AuthConfigurationError(
                "GOOGLE_CLIENT_ID is not configured on the backend."
            )
        return self.google_client_ids

    def load_private_key_pem(self) -> str:
        if self.jwt_private_key_pem.strip():
            return self.jwt_private_key_pem
        if not self.jwt_private_key_path.strip():
            raise AuthConfigurationError(
                "JWT_PRIVATE_KEY_PATH is not configured on the backend."
            )
        resolved = _resolve_existing_path(self.jwt_private_key_path)
        if not resolved.is_file():
            raise AuthConfigurationError(
                f"JWT private key file does not exist: {self.jwt_private_key_path}"
            )
        return resolved.read_text(encoding="utf-8")

    def load_public_key_pem(self) -> str:
        if self.jwt_public_key_pem.strip():
            return self.jwt_public_key_pem
        if not self.jwt_public_key_path.strip():
            raise AuthConfigurationError(
                "JWT_PUBLIC_KEY_PATH is not configured on the backend."
            )
        resolved = _resolve_existing_path(self.jwt_public_key_path)
        if not resolved.is_file():
            raise AuthConfigurationError(
                f"JWT public key file does not exist: {self.jwt_public_key_path}"
            )
        return resolved.read_text(encoding="utf-8")


@lru_cache(maxsize=1)
def get_auth_settings() -> AuthSettings:
    """Load and validate authentication settings from backend/.env and environment."""
    load_backend_env()

    environment = (os.getenv("ENVIRONMENT", "staging").strip() or "staging").lower()

    raw_clients = os.getenv("GOOGLE_CLIENT_ID", "").strip()
    extra_clients = os.getenv("GOOGLE_ALLOWED_CLIENT_IDS", "").strip()
    client_list: list[str] = []
    for raw in (raw_clients, extra_clients):
        if not raw:
            continue
        for item in raw.split(","):
            clean = item.strip()
            if clean and clean not in client_list:
                client_list.append(clean)

    access_mins = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "15"))
    refresh_days = int(os.getenv("REFRESH_TOKEN_EXPIRE_DAYS", "30"))
    otp_expire_mins = int(os.getenv("OTP_EXPIRE_MINUTES", "5"))
    otp_max_attempts = int(os.getenv("OTP_MAX_ATTEMPTS", "5"))
    otp_resend_cooldown_secs = int(os.getenv("OTP_RESEND_COOLDOWN_SECONDS", "60"))
    reset_session_mins = int(
        os.getenv("PASSWORD_RESET_SESSION_EXPIRE_MINUTES", "10")
    )
    trust_proxy_headers = parse_bool_env(
        "TRUST_PROXY_HEADERS", os.getenv("TRUST_PROXY_HEADERS"), default=False
    )
    raw_cidrs = os.getenv("TRUSTED_PROXY_CIDRS", "").strip()
    trusted_proxy_cidrs = tuple(c.strip() for c in raw_cidrs.split(",") if c.strip())
    parse_trusted_proxy_networks(trusted_proxy_cidrs)
    if trust_proxy_headers and not trusted_proxy_cidrs:
        raise AuthConfigurationError(
            "TRUSTED_PROXY_CIDRS must be configured when TRUST_PROXY_HEADERS=true."
        )
    rate_limit_hash_secret = os.getenv("RATE_LIMIT_HASH_SECRET", "").strip()
    if (
        access_mins <= 0
        or refresh_days <= 0
        or otp_expire_mins <= 0
        or otp_max_attempts <= 0
        or otp_resend_cooldown_secs <= 0
        or reset_session_mins <= 0
    ):
        raise AuthConfigurationError(
            "Token and OTP expiration/attempt/cooldown values must be positive integers."
        )

    return AuthSettings(
        environment=environment,
        google_client_ids=tuple(client_list),
        jwt_private_key_path=os.getenv("JWT_PRIVATE_KEY_PATH", "").strip(),
        jwt_public_key_path=os.getenv("JWT_PUBLIC_KEY_PATH", "").strip(),
        jwt_private_key_pem=os.getenv("JWT_PRIVATE_KEY_PEM", ""),
        jwt_public_key_pem=os.getenv("JWT_PUBLIC_KEY_PEM", ""),
        jwt_issuer=os.getenv("JWT_ISSUER", "nyaya-mitra-api").strip()
        or "nyaya-mitra-api",
        jwt_audience=os.getenv("JWT_AUDIENCE", "nyaya-mitra-app").strip()
        or "nyaya-mitra-app",
        access_token_expire_minutes=access_mins,
        refresh_token_expire_days=refresh_days,
        email_provider=os.getenv("EMAIL_PROVIDER", "").strip().lower(),
        email_api_key=os.getenv("EMAIL_API_KEY", "").strip(),
        brevo_api_key=os.getenv("BREVO_API_KEY", "").strip(),
        email_from_address=os.getenv("EMAIL_FROM_ADDRESS", "").strip(),
        email_from_name=os.getenv("EMAIL_FROM_NAME", "Nyaya Mitra").strip()
        or "Nyaya Mitra",
        otp_expire_minutes=otp_expire_mins,
        otp_max_attempts=otp_max_attempts,
        otp_resend_cooldown_seconds=otp_resend_cooldown_secs,
        password_reset_session_expire_minutes=reset_session_mins,
        trust_proxy_headers=trust_proxy_headers,
        trusted_proxy_cidrs=trusted_proxy_cidrs,
        rate_limit_hash_secret=rate_limit_hash_secret,
    )
