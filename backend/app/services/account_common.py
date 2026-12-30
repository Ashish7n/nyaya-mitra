"""Shared domain exceptions, context, validation, security-event, and session helpers."""

from __future__ import annotations

import logging
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any

from email_validator import EmailNotValidError, validate_email
from sqlalchemy import text, update
from sqlalchemy.orm import Session

from app.services.traffic import source as traffic_source
from app.core.auth_config import AuthSettings
from app.core.jwt_tokens import (
    create_access_token,
    generate_refresh_token,
    hash_refresh_token,
)
from app.db.account_models import (
    SecurityEvent,
    User,
    UserSession,
    format_public_user_id,
)

logger = logging.getLogger("nyaya_mitra.accounts")


class AccountServiceError(Exception):
    """Base domain error mapped to structured HTTP status codes by routes."""

    status_code: int = 400

    def __init__(self, message: str, status_code: int | None = None) -> None:
        super().__init__(message)
        if status_code is not None:
            self.status_code = status_code


class UnauthorizedError(AccountServiceError):
    status_code = 401


class AccountSuspendedError(AccountServiceError):
    status_code = 403


class AccountInactiveError(AccountServiceError):
    status_code = 403


class ResourceNotFoundError(AccountServiceError):
    status_code = 404


class ValidationConflictError(AccountServiceError):
    status_code = 400


class EmailNotVerifiedError(AccountServiceError):
    status_code = 403


class RateLimitExceededError(AccountServiceError):
    status_code = 429


@dataclass(frozen=True)
class RequestContext:
    ip_address: str | None = None
    user_agent: str | None = None
    device_info: str | None = None


@dataclass(frozen=True)
class AuthenticatedSessionBundle:
    user: User
    session: UserSession
    access_token: str
    refresh_token: str
    expires_in: int
    is_new_account: bool = False


def _now_utc() -> datetime:
    return datetime.now(timezone.utc)


def _trim_optional(value: str | None, max_len: int) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    return cleaned[:max_len]


def normalize_and_validate_email(raw_email: str) -> str:
    """Trim, lowercase-normalize, and syntactically validate an email address."""
    cleaned = (raw_email or "").strip()
    if not cleaned or len(cleaned) > 255 or any(ord(c) < 32 or ord(c) == 127 for c in cleaned):
        raise ValidationConflictError("Please enter a valid email address.")
    try:
        info = validate_email(cleaned, check_deliverability=False)
    except EmailNotValidError as exc:
        raise ValidationConflictError("Please enter a valid email address.") from exc

    normalized = info.normalized.strip().lower()
    if not normalized or len(normalized) > 255:
        raise ValidationConflictError("Please enter a valid email address.")
    return normalized


def validate_and_trim_display_name(raw_name: str) -> str:
    """Trim and validate a user display name cleanly."""
    cleaned = (raw_name or "").strip()
    if not cleaned or len(cleaned) > 100 or any(ord(c) < 32 or ord(c) == 127 for c in cleaned):
        raise ValidationConflictError("Display name must be between 1 and 100 characters.")
    return cleaned


def _record_security_event(
    db: Session,
    *,
    event_type: str,
    status: str,
    user_id: uuid.UUID | None = None,
    session_id: uuid.UUID | None = None,
    ctx: RequestContext | None = None,
    metadata: dict[str, Any] | None = None,
) -> None:
    if event_type in {"registration_created", "login_success"}:
        metadata = {**(metadata or {}), "traffic_source": traffic_source()}
    db.add(
        SecurityEvent(
            user_id=user_id,
            session_id=session_id,
            event_type=event_type,
            status=status,
            ip_address=_trim_optional(ctx.ip_address if ctx else None, 64),
            user_agent=_trim_optional(ctx.user_agent if ctx else None, 255),
            metadata_json=metadata,
        )
    )


def _allocate_nm_id(db: Session) -> str:
    seq_val = int(
        db.execute(text("SELECT nextval('nm_account_id_seq')")).scalar_one()
    )
    # Older installations may still start their sequence at 300.
    if seq_val == 300:
        seq_val = db.scalar(text("SELECT nextval('nm_account_id_seq')"))
    return format_public_user_id(seq_val)


def _issue_session_and_tokens(
    db: Session,
    *,
    user: User,
    settings: AuthSettings,
    token_family_id: uuid.UUID | None = None,
    device_info: str | None = None,
    now: datetime | None = None,
) -> tuple[UserSession, str, str, int]:
    current = now or _now_utc()
    raw_refresh = generate_refresh_token()
    refresh_hash = hash_refresh_token(raw_refresh)

    session_row = UserSession(
        id=uuid.uuid4(),
        user_id=user.id,
        token_family_id=token_family_id or uuid.uuid4(),
        refresh_token_hash=refresh_hash,
        device_info=_trim_optional(device_info, 255),
        created_at=current,
        expires_at=current + timedelta(days=settings.refresh_token_expire_days),
        last_used_at=current,
    )
    db.add(session_row)
    db.flush()

    access_token, expires_in = create_access_token(
        user_id=user.id,
        session_id=session_row.id,
        role=user.role,
        settings=settings,
        now=current,
    )
    return session_row, access_token, raw_refresh, expires_in




def _revoke_all_active_sessions_in_tx(
    db: Session,
    *,
    user_id: uuid.UUID,
    reason: str,
    now: datetime,
) -> int:
    result = db.execute(
        update(UserSession)
        .where(
            UserSession.user_id == user_id,
            UserSession.revoked_at.is_(None),
        )
        .values(revoked_at=now, revocation_reason=reason)
    )
    return int(result.rowcount or 0)


