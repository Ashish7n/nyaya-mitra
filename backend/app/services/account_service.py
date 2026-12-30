"""Transactional account lifecycle, Google OAuth, session rotation, and deletion logic.

Re-exports shared primitives from ``account_common`` and email/OTP flows from
``email_auth_service`` for backward-compatible imports.
"""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone

from sqlalchemy import delete, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.auth_config import AuthSettings
from app.core.google_oauth import VerifyTokenFn, verify_google_id_token
from app.core.jwt_tokens import hash_refresh_token
from app.core.password_hashing import verify_password
from app.db.account_models import (
    AccountDeletionRequest,
    AuthIdentity,
    EmailOtpChallenge,
    User,
    UserCredential,
    UserPreference,
    UserSession,
)
from app.services.account_common import (  # noqa: F401
    AccountInactiveError,
    AccountServiceError,
    AccountSuspendedError,
    AuthenticatedSessionBundle,
    EmailNotVerifiedError,
    RateLimitExceededError,
    RequestContext,
    ResourceNotFoundError,
    UnauthorizedError,
    ValidationConflictError,
    _allocate_nm_id,
    _issue_session_and_tokens,
    _now_utc,
    _record_security_event,
    _revoke_all_active_sessions_in_tx,
    _trim_optional,
    normalize_and_validate_email,
    validate_and_trim_display_name,
)
from app.services.email_auth_service import (  # noqa: F401
    _acquire_advisory_lock,
    _invalidate_outstanding_otps,
    _issue_and_send_otp,
    _send_password_changed_notification,
    _verify_and_consume_otp,
    authenticate_with_email_password,
    change_user_password,
    register_with_email,
    request_password_reset,
    resend_verification_email,
    reset_password_with_token,
    verify_email_with_otp,
    verify_password_reset_otp,
)

logger = logging.getLogger("nyaya_mitra.accounts")


def authenticate_with_google(
    db: Session,
    *,
    google_id_token: str,
    settings: AuthSettings,
    ctx: RequestContext | None = None,
    verify_fn: VerifyTokenFn | None = None,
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
                    email_verified_at=now,
                    account_status="active",
                    is_testing_account=False,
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
    google_id_token: str | None = None,
    password: str | None = None,
    confirmation: str,
    settings: AuthSettings,
    reason: str | None = None,
    ctx: RequestContext | None = None,
    verify_fn: VerifyTokenFn | None = None,
) -> tuple[str, datetime]:
    """Verify Google or local-password reauthentication + confirmation and delete PII."""
    if confirmation.strip() != "DELETE MY ACCOUNT":
        raise ValidationConflictError(
            "Explicit final confirmation 'DELETE MY ACCOUNT' is required."
        )

    now = _now_utc()
    has_google_token = bool(google_id_token and google_id_token.strip())
    has_password = bool(password)

    if not has_google_token and not has_password:
        raise ValidationConflictError(
            "Recent Google verification or current password confirmation is required."
        )

    reauthenticated_at = now
    reauth_google_subject: str | None = None
    if has_google_token:
        try:
            reauth_identity = verify_google_id_token(
                google_id_token or "", settings, verify_fn=verify_fn
            )
        except Exception as exc:
            if exc.__class__.__name__ == "AuthConfigurationError":
                raise
            raise UnauthorizedError(
                "Recent Google reauthentication failed."
            ) from exc

        auth_ts = reauth_identity.auth_time or reauth_identity.issued_at
        if auth_ts is None:
            raise UnauthorizedError("Google reauthentication token lacks timestamp.")
        age_seconds = int(now.timestamp()) - int(auth_ts)
        if age_seconds > settings.deletion_reauth_max_age_seconds:
            raise UnauthorizedError(
                "Google reauthentication is too old. Please sign in with Google again."
            )
        reauth_google_subject = reauth_identity.subject
        reauthenticated_at = datetime.fromtimestamp(int(auth_ts), tz=timezone.utc)

    user = db.execute(
        select(User).where(User.id == user_id).with_for_update()
    ).scalar_one_or_none()
    if user is None:
        raise ResourceNotFoundError("Account not found.")

    if user.account_status == "deleted":
        return user.public_user_id, user.deleted_at or now

    if reauth_google_subject is not None:
        linked_google = db.execute(
            select(AuthIdentity).where(
                AuthIdentity.user_id == user.id,
                AuthIdentity.provider == "google",
                AuthIdentity.provider_subject == reauth_google_subject,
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
    else:
        cred = db.execute(
            select(UserCredential).where(UserCredential.user_id == user.id)
        ).scalar_one_or_none()
        if cred is None or not verify_password(password or "", cred.password_hash):
            _record_security_event(
                db,
                event_type="deletion_reauth_failure",
                status="failure",
                user_id=user.id,
                ctx=ctx,
                metadata={"method": "password"},
            )
            db.commit()
            raise UnauthorizedError("Current password verification failed.")

    return finalize_user_deletion_idempotent(
        db,
        user=user,
        reauthenticated_at=reauthenticated_at,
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

    db.execute(delete(UserCredential).where(UserCredential.user_id == locked_user.id))
    db.execute(
        delete(EmailOtpChallenge).where(EmailOtpChallenge.user_id == locked_user.id)
    )

    pref = db.execute(
        select(UserPreference).where(UserPreference.user_id == locked_user.id)
    ).scalar_one_or_none()
    if pref is not None:
        db.delete(pref)

    # Keep the original ID in the deletion snapshot and release reserved slots.
    if int(locked_user.public_user_id[2:]) <= 300:
        locked_user.public_user_id = _allocate_nm_id(db)
        locked_user.role = "user"
        locked_user.is_testing_account = False
    locked_user.display_name = "Deleted User"
    locked_user.email = f"deleted-{locked_user.id}@anonymized.invalid"
    locked_user.email_verified = False
    locked_user.email_verified_at = None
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
