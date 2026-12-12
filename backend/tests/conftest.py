"""Shared isolated PostgreSQL schema & dependency fixtures for Nyaya Mitra account tests."""

from __future__ import annotations

import os
import sys
from dataclasses import dataclass, field
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import text

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

# Isolate destructive test resets and downgrade/upgrade cycles from public staging data.
os.environ["TEST_PG_SCHEMA"] = os.getenv("TEST_PG_SCHEMA", "test_nyaya_mitra")

from auth_config import AuthSettings, get_auth_settings  # noqa: E402
from email_service import EmailDeliveryError, EmailMessage  # noqa: E402
from main import app  # noqa: E402
from pg_database import (  # noqa: E402
    get_pg_session_factory,
    get_test_pg_schema,
    load_backend_env,
    reset_pg_engine,
)

reset_pg_engine()

TEST_GOOGLE_CLIENT_ID = "test-web-client-12345.apps.googleusercontent.com"
TEST_FRONTEND_URL = "https://staging.nyayamitra.example"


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
                "TRUNCATE TABLE "
                "password_reset_tokens, "
                "email_verification_tokens, "
                "user_credentials, "
                "account_deletion_requests, "
                "security_events, "
                "user_sessions, "
                "auth_identities, "
                "user_preferences, "
                "users "
                "CASCADE; "
                "ALTER SEQUENCE nm_account_id_seq RESTART WITH 300;"
            )
        )
        db.commit()


@pytest.fixture(scope="session", autouse=True)
def verify_clean_migration_cycle():
    """Verify Alembic migrations run cleanly from empty test schema -> head -> base -> head."""
    ensure_staging_test_isolation()
    alembic_cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    alembic_cfg.set_main_option("script_location", str(BACKEND_DIR / "alembic"))

    command.downgrade(alembic_cfg, "base")
    command.upgrade(alembic_cfg, "head")
    yield
    reset_test_accounts_and_sequence()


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
        frontend_app_url=TEST_FRONTEND_URL,
        verification_token_expire_hours=24,
        password_reset_token_expire_minutes=60,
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
