"""PostgreSQL configuration and session management for Nyaya Mitra accounts.

Strictly isolated from the read-only SQLite legal database (`database.py`),
which continues serving BNS, BNSS, and BSA statutory content.
"""

from __future__ import annotations

import os
import re
from collections.abc import Generator
from pathlib import Path
from typing import Any

from dotenv import load_dotenv
from sqlalchemy import Engine, create_engine, event, text
from sqlalchemy.engine import make_url
from sqlalchemy.orm import Session, sessionmaker

_BACKEND_DIR = Path(__file__).resolve().parents[2]
_DEFAULT_ENV_FILE = _BACKEND_DIR / ".env"

_LOCAL_HOSTS = {"localhost", "127.0.0.1", "::1"}
_STRICT_SSL_MODES = {"require", "verify-ca", "verify-full"}
_SCHEMA_NAME_RE = re.compile(r"^[a-z_][a-z0-9_]{0,62}$")

_cached_url: str | None = None
_cached_schema: str | None = None
_cached_engine: Engine | None = None
_cached_session_factory: sessionmaker[Session] | None = None


def get_test_pg_schema() -> str | None:
    """Return validated optional PostgreSQL schema override strictly for test isolation."""
    raw = os.getenv("TEST_PG_SCHEMA", "").strip().lower()
    if not raw:
        return None
    if not _SCHEMA_NAME_RE.fullmatch(raw):
        raise ValueError(f"Invalid TEST_PG_SCHEMA name: {raw!r}")
    return raw


def load_backend_env(env_file: Path = _DEFAULT_ENV_FILE) -> None:
    """Load environment variables from backend/.env without overriding process env."""
    if env_file.exists():
        load_dotenv(env_file, override=False)


def normalize_database_url(raw_url: str) -> str:
    """Validate and normalize a PostgreSQL URI to SQLAlchemy + Psycopg 3 format."""
    cleaned = (raw_url or "").strip()
    if not cleaned:
        raise RuntimeError(
            "DATABASE_URL is not configured. Set it in backend/.env or environment."
        )

    if cleaned.startswith("postgres://"):
        cleaned = "postgresql+psycopg://" + cleaned[len("postgres://") :]
    elif cleaned.startswith("postgresql://"):
        cleaned = "postgresql+psycopg://" + cleaned[len("postgresql://") :]

    try:
        parsed = make_url(cleaned)
    except Exception as exc:
        raise ValueError("Invalid DATABASE_URL format.") from exc

    if parsed.drivername != "postgresql+psycopg":
        raise ValueError(
            f"Unsupported PostgreSQL driver '{parsed.drivername}'. Expected 'postgresql+psycopg'."
        )

    host = (parsed.host or "").strip().lower()
    if not host:
        raise ValueError("DATABASE_URL is missing a host.")

    if not parsed.password:
        raise ValueError("DATABASE_URL is missing a password.")

    query = dict(parsed.query)
    sslmode = str(query.get("sslmode") or "").strip().lower()
    if host not in _LOCAL_HOSTS:
        if not sslmode:
            query["sslmode"] = "require"
        elif sslmode not in _STRICT_SSL_MODES:
            raise ValueError(
                f"Remote PostgreSQL connections require SSL ({', '.join(sorted(_STRICT_SSL_MODES))}), got sslmode='{sslmode}'."
            )

    normalized = parsed.set(query=query)
    return normalized.render_as_string(hide_password=False)


def get_database_url() -> str:
    """Return the normalized PostgreSQL DATABASE_URL from backend env."""
    load_backend_env()
    return normalize_database_url(os.getenv("DATABASE_URL", ""))


def get_pg_engine(database_url: str | None = None) -> Engine:
    """Return a cached SQLAlchemy Engine configured for Psycopg 3 and Supabase Session Pooler."""
    global _cached_url, _cached_schema, _cached_engine, _cached_session_factory

    target_url = (
        normalize_database_url(database_url)
        if database_url is not None
        else get_database_url()
    )
    target_schema = get_test_pg_schema()

    if (
        _cached_engine is None
        or _cached_url != target_url
        or _cached_schema != target_schema
    ):
        if _cached_engine is not None:
            _cached_engine.dispose()
        _cached_engine = create_engine(
            target_url,
            pool_pre_ping=True,
            pool_recycle=300,
            pool_size=5,
            max_overflow=5,
            connect_args={"connect_timeout": 10},
        )
        if target_schema:

            @event.listens_for(_cached_engine, "connect")
            def _set_test_search_path(dbapi_connection: Any, _: Any) -> None:
                with dbapi_connection.cursor() as cursor:
                    cursor.execute(f'SET search_path TO "{target_schema}"')
                dbapi_connection.commit()

        _cached_session_factory = sessionmaker(
            bind=_cached_engine,
            autocommit=False,
            autoflush=False,
            expire_on_commit=False,
        )
        _cached_url = target_url
        _cached_schema = target_schema

    return _cached_engine


def get_pg_session_factory(database_url: str | None = None) -> sessionmaker[Session]:
    """Return the cached SQLAlchemy Session factory bound to the PostgreSQL engine."""
    get_pg_engine(database_url=database_url)
    assert _cached_session_factory is not None
    return _cached_session_factory


def get_pg_session() -> Generator[Session, None, None]:
    """FastAPI dependency yielding a clean PostgreSQL Session per request."""
    session = get_pg_session_factory()()
    try:
        yield session
    finally:
        session.close()


def reset_pg_engine() -> None:
    """Dispose the cached PostgreSQL engine (primarily for test isolation)."""
    global _cached_url, _cached_schema, _cached_engine, _cached_session_factory
    if _cached_engine is not None:
        _cached_engine.dispose()
    _cached_url = None
    _cached_schema = None
    _cached_engine = None
    _cached_session_factory = None


def verify_pg_connection(database_url: str | None = None) -> dict[str, Any]:
    """Verify PostgreSQL connectivity and return sanitized connection metadata."""
    target_url = (
        normalize_database_url(database_url)
        if database_url is not None
        else get_database_url()
    )
    parsed = make_url(target_url)
    engine = get_pg_engine(database_url=target_url)

    with engine.connect() as conn:
        row = conn.execute(
            text("SELECT current_database(), current_user, version()")
        ).one()

    return {
        "connected": True,
        "environment": os.getenv("ENVIRONMENT", "staging").strip() or "staging",
        "driver": parsed.drivername,
        "host": parsed.host,
        "port": parsed.port,
        "database": row[0],
        "user": row[1],
        "sslmode": dict(parsed.query).get("sslmode", "prefer"),
        "server_version": row[2],
    }
