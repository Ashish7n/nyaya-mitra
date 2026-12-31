"""Shared isolated PostgreSQL schema & dependency fixtures for Nyaya Mitra account tests."""

from __future__ import annotations

import os
import sys
import uuid
from dataclasses import dataclass, field
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from sqlalchemy import text
from sqlalchemy.engine import make_url
from sqlalchemy.exc import ArgumentError

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

# Never fall back to a developer or deployment database for destructive tests.
test_database_url = os.getenv("TEST_DATABASE_URL", "")
try:
    test_database = make_url(test_database_url)
except (ArgumentError, ValueError):
    raise pytest.UsageError("Set TEST_DATABASE_URL to a disposable local PostgreSQL database.") from None
if (
    test_database.drivername not in {"postgresql", "postgresql+psycopg"}
    or test_database.host not in {"127.0.0.1", "localhost", "::1"}
    or not (test_database.database or "").startswith("test_")
    or not test_database.password
    or test_database.query
):
    raise pytest.UsageError(
        "TEST_DATABASE_URL must use loopback PostgreSQL, a database named test_*, "
        "a password, and no query parameters."
    )

os.environ["PYTHON_DOTENV_DISABLED"] = "1"
os.environ["ENVIRONMENT"] = "staging"
os.environ["DATABASE_URL"] = test_database_url
os.environ["TEST_PG_SCHEMA"] = f"test_nyaya_mitra_{uuid.uuid4().hex}"
os.environ["ALLOWED_ORIGINS"] = "http://localhost:3000"
os.environ["TRUST_PROXY_HEADERS"] = "false"
os.environ["TRUSTED_PROXY_CIDRS"] = ""

test_signing_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
os.environ["JWT_PRIVATE_KEY_PEM"] = test_signing_key.private_bytes(
    serialization.Encoding.PEM,
    serialization.PrivateFormat.PKCS8,
    serialization.NoEncryption(),
).decode("ascii")
os.environ["JWT_PUBLIC_KEY_PEM"] = test_signing_key.public_key().public_bytes(
    serialization.Encoding.PEM,
    serialization.PublicFormat.SubjectPublicKeyInfo,
).decode("ascii")

from app.core.auth_config import AuthSettings, get_auth_settings  # noqa: E402
from app.db.pg_database import (  # noqa: E402
    get_pg_engine,
    get_pg_session_factory,
    get_test_pg_schema,
    load_backend_env,
    reset_pg_engine,
)
from app.services.email_service import EmailDeliveryError, EmailMessage  # noqa: E402
from main import app  # noqa: E402

reset_pg_engine()

TEST_GOOGLE_CLIENT_ID = "test-web-client-12345.apps.googleusercontent.com"


def ensure_staging_test_isolation() -> None:
    load_backend_env()
    env = os.getenv("ENVIRONMENT", "").strip().lower()
    if env != "staging":
        raise RuntimeError(
            f"Refusing to run destructive staging account tests in ENVIRONMENT='{env}'."
        )
    test_schema = get_test_pg_schema()
    if not test_schema or test_schema == "public":
        raise RuntimeError(
            "Tests must run inside an isolated non-public TEST_PG_SCHEMA."
        )


def reset_test_accounts_and_sequence() -> None:
    """Fast single-roundtrip reset inside the isolated test PostgreSQL schema."""
    ensure_staging_test_isolation()
    SessionFactory = get_pg_session_factory()
    with SessionFactory() as db:
        db.execute(
            text(
                "TRUNCATE TABLE section_videos, video_taps, daily_api_traffic, "
                "auth_rate_limits, "
                "email_otp_challenges, "
                "user_credentials, "
                "account_deletion_requests, "
                "security_events, "
                "user_sessions, "
                "auth_identities, "
                "user_preferences, "
                "users "
                "CASCADE; "
                "ALTER SEQUENCE nm_account_id_seq RESTART WITH 301;"
            )
        )
        db.commit()


@pytest.fixture(scope="session", autouse=True)
def verify_clean_migration_cycle():
    """Verify Alembic migrations run cleanly from empty test schema -> head -> base -> head."""
    ensure_staging_test_isolation()
    alembic_cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    alembic_cfg.set_main_option("script_location", str(BACKEND_DIR / "alembic"))

    schema = get_test_pg_schema()
    try:
        command.upgrade(alembic_cfg, "head")
        command.downgrade(alembic_cfg, "base")
        command.upgrade(alembic_cfg, "head")
        yield
    finally:
        with get_pg_engine().begin() as connection:
            connection.execute(text(f'DROP SCHEMA IF EXISTS "{schema}" CASCADE'))
        reset_pg_engine()


@pytest.fixture(autouse=True)
def isolated_staging_db():
    yield
    reset_test_accounts_and_sequence()


@pytest.fixture(autouse=True)
def clear_dependency_overrides():
    yield
    app.dependency_overrides.clear()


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
        email_provider="resend",
        email_api_key="test-resend-key-never-real",
        email_from_address="security@nyayamitra.example",
        email_from_name="Nyaya Mitra",
        otp_expire_minutes=5,
        otp_max_attempts=5,
        otp_resend_cooldown_seconds=60,
        password_reset_session_expire_minutes=10,
    )


@dataclass
class FakeEmailProvider:
    """Captures transactional emails deterministically without external HTTP calls."""

    sent_messages: list[EmailMessage] = field(default_factory=list)
    fail_on_next: bool = False

    def send_email(self, message: EmailMessage) -> None:
        if self.fail_on_next:
            raise EmailDeliveryError("Simulated provider outage (secret-key-safe)")
        self.sent_messages.append(message)
