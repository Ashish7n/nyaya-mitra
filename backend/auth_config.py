"""Authentication, JWT, email delivery, and verification-link configuration."""

from __future__ import annotations

import ipaddress
import os
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path
from urllib.parse import urlencode, urlparse

from pg_database import load_backend_env

_BACKEND_DIR = Path(__file__).resolve().parent
_REPO_ROOT = _BACKEND_DIR.parent
_LOCAL_FRONTEND_HOSTS = {"localhost", "127.0.0.1", "::1"}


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


def normalize_and_validate_frontend_url(raw_url: str, *, environment: str) -> str:
    """Validate controlled FRONTEND_APP_URL without accepting arbitrary redirects."""
    cleaned = (raw_url or "").strip().rstrip("/")
    if not cleaned:
        return ""

    parsed = urlparse(cleaned)
    scheme = (parsed.scheme or "").lower()
    host = (parsed.hostname or "").strip().lower()

    if scheme not in {"http", "https"} or not host:
        raise AuthConfigurationError(
            "FRONTEND_APP_URL must be an explicit http(s) origin."
        )
    if parsed.query or parsed.fragment or parsed.username or parsed.password:
        raise AuthConfigurationError(
            "FRONTEND_APP_URL must not contain query parameters, fragments, or credentials."
        )

    if environment == "production":
        if scheme != "https":
            raise AuthConfigurationError(
                "Production FRONTEND_APP_URL must use HTTPS."
            )
        if host in _LOCAL_FRONTEND_HOSTS or host == "10.0.2.2":
            raise AuthConfigurationError(
                "Production FRONTEND_APP_URL cannot point to localhost or local addresses."
            )
        try:
            ip = ipaddress.ip_address(host)
            if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved:
                raise AuthConfigurationError(
                    "Production FRONTEND_APP_URL cannot point to private IP ranges."
                )
        except ValueError:
            pass

    return cleaned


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
    frontend_app_url: str = ""
    verification_token_expire_hours: int = 24
    password_reset_token_expire_minutes: int = 60

    def require_google_client_ids(self) -> tuple[str, ...]:
        if not self.google_client_ids:
            raise AuthConfigurationError(
                "GOOGLE_CLIENT_ID is not configured on the backend."
            )
        return self.google_client_ids

    def require_frontend_app_url(self) -> str:
        validated = normalize_and_validate_frontend_url(
            self.frontend_app_url, environment=self.environment
        )
        if not validated:
            raise AuthConfigurationError(
                "FRONTEND_APP_URL is not configured on the backend."
            )
        return validated

    def build_verification_link(self, raw_token: str) -> str:
        base = self.require_frontend_app_url()
        query = urlencode({"action": "verify-email", "token": raw_token})
        if base.endswith("/action"):
            return f"{base}?{query}"
        return f"{base}/?{query}"

    def build_password_reset_link(self, raw_token: str) -> str:
        base = self.require_frontend_app_url()
        query = urlencode({"action": "reset-password", "token": raw_token})
        if base.endswith("/action"):
            return f"{base}?{query}"
        return f"{base}/?{query}"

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
    verify_hours = int(os.getenv("EMAIL_VERIFICATION_EXPIRE_HOURS", "24"))
    reset_mins = int(os.getenv("PASSWORD_RESET_EXPIRE_MINUTES", "60"))
    if access_mins <= 0 or refresh_days <= 0 or verify_hours <= 0 or reset_mins <= 0:
        raise AuthConfigurationError(
            "Token expiration values must be positive integers."
        )

    frontend_url = os.getenv("FRONTEND_APP_URL", "").strip()
    if frontend_url:
        frontend_url = normalize_and_validate_frontend_url(
            frontend_url, environment=environment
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
        frontend_app_url=frontend_url,
        verification_token_expire_hours=verify_hours,
        password_reset_token_expire_minutes=reset_mins,
    )
