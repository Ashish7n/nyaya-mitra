"""Transactional account lifecycle, session rotation, and deletion logic."""

from __future__ import annotations

import logging
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any

from sqlalchemy import select, text, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from account_models import (
    AccountDeletionRequest,
    AuthIdentity,
    SecurityEvent,
    User,
    UserPreference,
    UserSession,
    format_public_user_id,
)
from auth_config import AuthSettings
from google_oauth import VerifyTokenFn, verify_google_id_token
from jwt_tokens import (
    create_access_token,
    generate_refresh_token,
    hash_refresh_token,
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


def authenticate_with_google(
    db: Session,
    *,
    google_id_token: str,
    settings: AuthSettings,
    ctx: RequestContext | None = None,
    verify_fn: VerifyTokenFn | None = None,
    is_testing_account: bool = False,
) -> AuthenticatedSessionBundle:
    """Verify a Google ID token and sign in or create the registered account."""
    try:
        identity = verify_google_id_token(
            google_id_token, settings, verify_fn=verify_fn
        )
    except Exception as exc:
        if exc.__class__.__name__ == "AuthConfigurationError":
            raise
        _record_security_event(
            db,
            event_type="login_failure",
            status="failure",
            ctx=ctx,
            metadata={"provider": "google", "reason": type(exc).__name__},
        )
        db.commit()
        raise UnauthorizedError("Google ID token verification failed.") from exc

    now = _now_utc()
    is_new_account = False

    identity_row = db.execute(
        select(AuthIdentity).where(
            AuthIdentity.provider == "google",
            AuthIdentity.provider_subject == identity.subject,
        )
    ).scalar_one_or_none()

    if identity_row is None:
        # Handle concurrent first-time registrations safely via a nested savepoint.
        try:
            with db.begin_nested():
                new_user = User(
                    id=uuid.uuid4(),
                    public_user_id=_allocate_nm_id(db),
                    display_name=identity.display_name,
                    email=identity.email,
                    email_verified=True,
                    account_status="active",
                    is_testing_account=bool(
                        is_testing_account and settings.environment == "staging"
                    ),
                    preferred_language="en",
                    role="user",
                    created_at=now,
                    updated_at=now,
                    last_login_at=now,
                )
                db.add(new_user)
                db.flush()

                db.add(
                    UserPreference(
                        user_id=new_user.id,
                        preferred_language="en",
                        updated_at=now,
                    )
                )
                identity_row = AuthIdentity(
                    id=uuid.uuid4(),
                    user_id=new_user.id,
                    provider="google",
                    provider_subject=identity.subject,
                    provider_email=identity.email,
                    created_at=now,
                    last_authenticated_at=now,
                )
                db.add(identity_row)
                db.flush()
                is_new_account = True
        except IntegrityError:
            # Another concurrent request won the race to register this Google subject.
            identity_row = db.execute(
                select(AuthIdentity).where(
                    AuthIdentity.provider == "google",
                    AuthIdentity.provider_subject == identity.subject,
                )
            ).scalar_one()

    user = db.execute(
        select(User).where(User.id == identity_row.user_id).with_for_update()
    ).scalar_one()

    if user.account_status == "suspended":
        _revoke_all_active_sessions_in_tx(
            db, user_id=user.id, reason="suspended", now=now
        )
        _record_security_event(
            db,
            event_type="login_blocked_suspended",
            status="blocked",
            user_id=user.id,
            ctx=ctx,
            metadata={"provider": "google"},
        )
        db.commit()
        raise AccountSuspendedError("This account has been suspended.")

    if user.account_status != "active":
        _record_security_event(
            db,
            event_type="login_blocked_inactive",
            status="blocked",
            user_id=user.id,
            ctx=ctx,
            metadata={"account_status": user.account_status},
        )
        db.commit()
        raise AccountInactiveError("This account is not active.")

    if not is_new_account:
        # Never overwrite Nyaya Mitra profile fields when Google profile changes.
        identity_row.last_authenticated_at = now
        identity_row.provider_email = identity.email
        user.last_login_at = now

    session_row, access_token, raw_refresh, expires_in = _issue_session_and_tokens(
        db,
        user=user,
        settings=settings,
        device_info=ctx.device_info if ctx else None,
        now=now,
    )
    _record_security_event(
        db,
        event_type="login_success",
        status="success",
        user_id=user.id,
        session_id=session_row.id,
        ctx=ctx,
        metadata={"provider": "google", "new_account": is_new_account},
    )
    db.commit()
    db.refresh(user)
    db.refresh(session_row)

    logger.info(
        "Google authentication succeeded for account=%s new=%s",
        user.public_user_id,
        is_new_account,
    )
    return AuthenticatedSessionBundle(
        user=user,
        session=session_row,
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in=expires_in,
        is_new_account=is_new_account,
    )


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


def refresh_user_session(
    db: Session,
    *,
    raw_refresh_token: str,
    settings: AuthSettings,
    ctx: RequestContext | None = None,
) -> AuthenticatedSessionBundle:
    """Rotate a refresh token atomically with reuse detection and status verification."""
    try:
        token_hash = hash_refresh_token(raw_refresh_token)
    except ValueError as exc:
        raise UnauthorizedError("Invalid refresh token.") from exc

    now = _now_utc()
    session_row = db.execute(
        select(UserSession)
        .where(UserSession.refresh_token_hash == token_hash)
        .with_for_update()
    ).scalar_one_or_none()

    if session_row is None:
        _record_security_event(
            db,
            event_type="refresh_failure",
            status="failure",
            ctx=ctx,
            metadata={"reason": "unknown_token"},
        )
        db.commit()
        raise UnauthorizedError("Invalid refresh token.")

    if session_row.revoked_at is not None:
        if session_row.revocation_reason == "rotated":
            # Reuse of an already-rotated token: revoke the entire token family immediately.
            db.execute(
                update(UserSession)
                .where(
                    UserSession.token_family_id == session_row.token_family_id,
                    UserSession.revoked_at.is_(None),
                )
                .values(revoked_at=now, revocation_reason="reuse_detected")
            )
            _record_security_event(
                db,
                event_type="refresh_reuse_detected",
                status="blocked",
                user_id=session_row.user_id,
                session_id=session_row.id,
                ctx=ctx,
                metadata={"token_family_id": str(session_row.token_family_id)},
            )
            db.commit()
            logger.warning(
                "Refresh token reuse detected for user=%s family=%s",
                session_row.user_id,
                session_row.token_family_id,
            )
            raise UnauthorizedError(
                "Refresh token reuse detected. Session revoked; please sign in again."
            )

        _record_security_event(
            db,
            event_type="refresh_blocked_revoked",
            status="blocked",
            user_id=session_row.user_id,
            session_id=session_row.id,
            ctx=ctx,
            metadata={"reason": session_row.revocation_reason},
        )
        db.commit()
        raise UnauthorizedError("Session has been revoked. Please sign in again.")

    if session_row.expires_at <= now:
        session_row.revoked_at = now
        session_row.revocation_reason = "expired"
        _record_security_event(
            db,
            event_type="refresh_expired",
            status="failure",
            user_id=session_row.user_id,
            session_id=session_row.id,
            ctx=ctx,
        )
        db.commit()
        raise UnauthorizedError("Refresh token has expired. Please sign in again.")

    user = db.execute(
        select(User).where(User.id == session_row.user_id).with_for_update()
    ).scalar_one()

    if user.account_status == "suspended":
        _revoke_all_active_sessions_in_tx(
            db, user_id=user.id, reason="suspended", now=now
        )
        _record_security_event(
            db,
            event_type="refresh_blocked_suspended",
            status="blocked",
            user_id=user.id,
            session_id=session_row.id,
            ctx=ctx,
        )
        db.commit()
        raise AccountSuspendedError("This account has been suspended.")

    if user.account_status != "active":
        session_row.revoked_at = now
        session_row.revocation_reason = "account_inactive"
        _record_security_event(
            db,
            event_type="refresh_blocked_inactive",
            status="blocked",
            user_id=user.id,
            session_id=session_row.id,
            ctx=ctx,
            metadata={"account_status": user.account_status},
        )
        db.commit()
        raise AccountInactiveError("This account is not active.")

    new_session, access_token, raw_refresh, expires_in = _issue_session_and_tokens(
        db,
        user=user,
        settings=settings,
        token_family_id=session_row.token_family_id,
        device_info=(ctx.device_info if ctx and ctx.device_info else None)
        or session_row.device_info,
        now=now,
    )

    session_row.revoked_at = now
    session_row.last_used_at = now
    session_row.replaced_by_session_id = new_session.id
    session_row.revocation_reason = "rotated"

    _record_security_event(
        db,
        event_type="refresh_success",
        status="success",
        user_id=user.id,
        session_id=new_session.id,
        ctx=ctx,
    )
    db.commit()
    db.refresh(user)
    db.refresh(new_session)

    return AuthenticatedSessionBundle(
        user=user,
        session=new_session,
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in=expires_in,
        is_new_account=False,
    )


def logout_current_session(
    db: Session,
    *,
    user: User,
    session_row: UserSession,
    ctx: RequestContext | None = None,
) -> None:
    now = _now_utc()
    locked = db.execute(
        select(UserSession)
        .where(UserSession.id == session_row.id, UserSession.user_id == user.id)
        .with_for_update()
    ).scalar_one_or_none()
    if locked is not None and locked.revoked_at is None:
        locked.revoked_at = now
        locked.revocation_reason = "logout"
    _record_security_event(
        db,
        event_type="logout",
        status="success",
        user_id=user.id,
        session_id=session_row.id,
        ctx=ctx,
    )
    db.commit()


def logout_all_sessions(
    db: Session,
    *,
    user: User,
    ctx: RequestContext | None = None,
) -> int:
    now = _now_utc()
    revoked_count = _revoke_all_active_sessions_in_tx(
        db, user_id=user.id, reason="logout_all", now=now
    )
    _record_security_event(
        db,
        event_type="logout_all",
        status="success",
        user_id=user.id,
        ctx=ctx,
        metadata={"revoked_sessions": revoked_count},
    )
    db.commit()
    return revoked_count


def list_active_sessions(db: Session, *, user_id: uuid.UUID) -> list[UserSession]:
    now = _now_utc()
    rows = (
        db.execute(
            select(UserSession)
            .where(
                UserSession.user_id == user_id,
                UserSession.revoked_at.is_(None),
                UserSession.expires_at > now,
            )
            .order_by(UserSession.created_at.desc())
        )
        .scalars()
        .all()
    )
    return list(rows)


def revoke_user_session(
    db: Session,
    *,
    user: User,
    target_session_id: uuid.UUID,
    ctx: RequestContext | None = None,
) -> None:
    now = _now_utc()
    target = db.execute(
        select(UserSession)
        .where(
            UserSession.id == target_session_id,
            UserSession.user_id == user.id,
        )
        .with_for_update()
    ).scalar_one_or_none()

    if target is None:
        raise ResourceNotFoundError("Session not found.")

    if target.revoked_at is None:
        target.revoked_at = now
        target.revocation_reason = "user_revoked"
        _record_security_event(
            db,
            event_type="session_revoked",
            status="success",
            user_id=user.id,
            session_id=target.id,
            ctx=ctx,
        )
        db.commit()


def update_user_profile(
    db: Session,
    *,
    user: User,
    display_name: str | None = None,
    preferred_language: str | None = None,
    ctx: RequestContext | None = None,
) -> User:
    now = _now_utc()
    locked_user = db.execute(
        select(User).where(User.id == user.id).with_for_update()
    ).scalar_one()

    if locked_user.account_status != "active":
        raise AccountInactiveError("This account cannot be updated.")

    changed_fields: list[str] = []

    if display_name is not None:
        cleaned_name = display_name.strip()
        if not cleaned_name or len(cleaned_name) > 100:
            raise ValidationConflictError(
                "Display name must be between 1 and 100 characters."
            )
        if locked_user.display_name != cleaned_name:
            locked_user.display_name = cleaned_name
            changed_fields.append("display_name")

    if preferred_language is not None:
        cleaned_lang = preferred_language.strip().lower()
        if cleaned_lang not in {"en", "te"}:
            raise ValidationConflictError(
                "Preferred language must be 'en' or 'te'."
            )
        if locked_user.preferred_language != cleaned_lang:
            locked_user.preferred_language = cleaned_lang
            changed_fields.append("preferred_language")

        pref = db.execute(
            select(UserPreference).where(UserPreference.user_id == locked_user.id)
        ).scalar_one_or_none()
        if pref is None:
            db.add(
                UserPreference(
                    user_id=locked_user.id,
                    preferred_language=cleaned_lang,
                    updated_at=now,
                )
            )
        else:
            pref.preferred_language = cleaned_lang
            pref.updated_at = now

    if changed_fields:
        locked_user.updated_at = now
        _record_security_event(
            db,
            event_type="profile_updated",
            status="success",
            user_id=locked_user.id,
            ctx=ctx,
            metadata={"changed_fields": changed_fields},
        )
        db.commit()
        db.refresh(locked_user)

    return locked_user


def suspend_user_account(
    db: Session,
    *,
    user_id: uuid.UUID,
    reason: str | None = None,
) -> User:
    """Backend operational helper to suspend an account and revoke all active sessions."""
    now = _now_utc()
    user = db.execute(
        select(User).where(User.id == user_id).with_for_update()
    ).scalar_one_or_none()
    if user is None:
        raise ResourceNotFoundError("User not found.")

    user.account_status = "suspended"
    user.updated_at = now
    revoked = _revoke_all_active_sessions_in_tx(
        db, user_id=user.id, reason="suspended", now=now
    )
    _record_security_event(
        db,
        event_type="account_suspended",
        status="success",
        user_id=user.id,
        metadata={"revoked_sessions": revoked, "reason": _trim_optional(reason, 120)},
    )
    db.commit()
    db.refresh(user)
    return user


def delete_user_account_with_reauth(
    db: Session,
    *,
    user_id: uuid.UUID,
    google_id_token: str,
    confirmation: str,
    settings: AuthSettings,
    reason: str | None = None,
    ctx: RequestContext | None = None,
    verify_fn: VerifyTokenFn | None = None,
) -> tuple[str, datetime]:
    """Verify Google reauthentication + explicit confirmation and irreversibly delete PII."""
    if confirmation.strip() != "DELETE MY ACCOUNT":
        raise ValidationConflictError(
            "Explicit final confirmation 'DELETE MY ACCOUNT' is required."
        )

    try:
        reauth_identity = verify_google_id_token(
            google_id_token, settings, verify_fn=verify_fn
        )
    except Exception as exc:
        if exc.__class__.__name__ == "AuthConfigurationError":
            raise
        raise UnauthorizedError(
            "Recent Google reauthentication failed."
        ) from exc

    now = _now_utc()
    auth_ts = reauth_identity.auth_time or reauth_identity.issued_at
    if auth_ts is None:
        raise UnauthorizedError("Google reauthentication token lacks timestamp.")
    age_seconds = int(now.timestamp()) - int(auth_ts)
    if age_seconds > settings.deletion_reauth_max_age_seconds:
        raise UnauthorizedError(
            "Google reauthentication is too old. Please sign in with Google again."
        )

    user = db.execute(
        select(User).where(User.id == user_id).with_for_update()
    ).scalar_one_or_none()
    if user is None:
        raise ResourceNotFoundError("Account not found.")

    if user.account_status == "deleted":
        return user.public_user_id, user.deleted_at or now

    linked_google = db.execute(
        select(AuthIdentity).where(
            AuthIdentity.user_id == user.id,
            AuthIdentity.provider == "google",
            AuthIdentity.provider_subject == reauth_identity.subject,
        )
    ).scalar_one_or_none()
    if linked_google is None:
        _record_security_event(
            db,
            event_type="deletion_reauth_mismatch",
            status="blocked",
            user_id=user.id,
            ctx=ctx,
        )
        db.commit()
        raise UnauthorizedError(
            "Reauthentication Google account does not match this Nyaya Mitra account."
        )

    return finalize_user_deletion_idempotent(
        db,
        user=user,
        reauthenticated_at=datetime.fromtimestamp(int(auth_ts), tz=timezone.utc),
        reason=reason,
        ctx=ctx,
    )


def finalize_user_deletion_idempotent(
    db: Session,
    *,
    user: User,
    reauthenticated_at: datetime,
    reason: str | None = None,
    ctx: RequestContext | None = None,
) -> tuple[str, datetime]:
    """Idempotent deletion commit: revokes sessions, unlinks identities, anonymizes PII."""
    now = _now_utc()
    locked_user = db.execute(
        select(User).where(User.id == user.id).with_for_update()
    ).scalar_one()

    if locked_user.account_status == "deleted":
        return locked_user.public_user_id, locked_user.deleted_at or now

    snapshot_nm_id = locked_user.public_user_id

    db.add(
        AccountDeletionRequest(
            id=uuid.uuid4(),
            user_id=locked_user.id,
            public_user_id_snapshot=snapshot_nm_id,
            requested_at=now,
            reauthenticated_at=reauthenticated_at,
            status="completed",
            completed_at=now,
            audit_note=_trim_optional(reason, 255),
        )
    )

    _revoke_all_active_sessions_in_tx(
        db, user_id=locked_user.id, reason="account_deleted", now=now
    )

    for identity_row in (
        db.execute(select(AuthIdentity).where(AuthIdentity.user_id == locked_user.id))
        .scalars()
        .all()
    ):
        db.delete(identity_row)

    pref = db.execute(
        select(UserPreference).where(UserPreference.user_id == locked_user.id)
    ).scalar_one_or_none()
    if pref is not None:
        db.delete(pref)

    # Anonymize user PII while keeping retired NM public ID & audit FK intact.
    locked_user.display_name = "Deleted User"
    locked_user.email = f"deleted-{locked_user.id}@anonymized.invalid"
    locked_user.email_verified = False
    locked_user.preferred_language = "en"
    locked_user.account_status = "deleted"
    locked_user.deleted_at = now
    locked_user.updated_at = now

    _record_security_event(
        db,
        event_type="account_deleted",
        status="success",
        user_id=locked_user.id,
        ctx=ctx,
        metadata={"retired_public_user_id": snapshot_nm_id},
    )
    db.commit()
    logger.info("Account deleted and anonymized for retired_id=%s", snapshot_nm_id)
    return snapshot_nm_id, now
