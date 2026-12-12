"""Authentication and JWT configuration for Nyaya Mitra.

Fails closed when required Google OAuth or RS256 key configuration is absent
or invalid. Never invents fallback secrets or OAuth client IDs.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from pg_database import load_backend_env

_BACKEND_DIR = Path(__file__).resolve().parent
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


@dataclass(frozen=True)
class AuthSettings:
    environment: str
    google_client_ids: tuple[str, ...]
    jwt_private_key_path: str
    jwt_public_key_path: str
    jwt_private_key_pem: str
    jwt_public_key_pem: str
    jwt_issuer: str
    jwt_audience: str
    access_token_expire_minutes: int
    refresh_token_expire_days: int
    deletion_reauth_max_age_seconds: int = 300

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
    if access_mins <= 0 or refresh_days <= 0:
        raise AuthConfigurationError(
            "Token expiration values must be positive integers."
        )

    return AuthSettings(
        environment=(os.getenv("ENVIRONMENT", "staging").strip() or "staging").lower(),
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
    )
