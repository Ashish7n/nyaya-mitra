"""Email/password registration, 6-digit OTP verification, login, and password reset."""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timedelta

from sqlalchemy import func, select, text, update
from sqlalchemy.orm import Session

from app.core.auth_config import AuthSettings
from app.core.password_hashing import (
    MAX_PASSWORD_LENGTH,
    PasswordPolicyError,
    generate_numeric_otp,
    generate_one_time_token,
    hash_one_time_token,
    hash_otp,
    hash_password,
    needs_password_rehash,
    normalize_and_validate_otp,
    verify_dummy_password,
    verify_otp,
    verify_password,
)
from app.db.account_models import (
    EmailOtpChallenge,
    User,
    UserCredential,
    UserPreference,
    UserSession,
)
from app.services.account_common import (
    AccountInactiveError,
    AccountSuspendedError,
    AuthenticatedSessionBundle,
    EmailNotVerifiedError,
    RateLimitExceededError,
    RequestContext,
    UnauthorizedError,
    ValidationConflictError,
    _allocate_nm_id,
    _issue_session_and_tokens,
    _now_utc,
    _record_security_event,
    _revoke_all_active_sessions_in_tx,
    normalize_and_validate_email,
    validate_and_trim_display_name,
)
from app.services.email_service import EmailDeliveryError, EmailMessage, EmailProvider
from app.services.email_templates import (
    render_password_changed_email,
    render_password_reset_otp_email,
    render_verification_otp_email,
)

logger = logging.getLogger("nyaya_mitra.accounts")


def _acquire_advisory_lock(db: Session, lock_key: str) -> None:
    """Serialize account/token operations on a logical key inside Postgres transactions."""
    db.execute(text("SELECT pg_advisory_xact_lock(hashtext(:k))"), {"k": lock_key})


def _invalidate_outstanding_otps(
    db: Session,
    *,
    user_id: uuid.UUID,
    purpose: str,
    now: datetime,
    exclude_id: uuid.UUID | None = None,
    include_verified_reset_sessions: bool = False,
) -> int:
    stmt = update(EmailOtpChallenge).where(
        EmailOtpChallenge.user_id == user_id,
        EmailOtpChallenge.purpose == purpose,
        EmailOtpChallenge.invalidated_at.is_(None),
    )
    if include_verified_reset_sessions:
        stmt = stmt.where(EmailOtpChallenge.reset_token_consumed_at.is_(None))
    else:
        stmt = stmt.where(EmailOtpChallenge.consumed_at.is_(None))
    if exclude_id is not None:
        stmt = stmt.where(EmailOtpChallenge.id != exclude_id)
    res = db.execute(stmt.values(invalidated_at=now))
    return int(res.rowcount or 0)


def _issue_and_send_otp(
    db: Session,
    *,
    user: User,
    normalized_email: str,
    purpose: str,
    settings: AuthSettings,
    email_provider: EmailProvider,
    ctx: RequestContext | None,
    now: datetime,
    event_type: str,
    enforce_cooldown: bool = True,
) -> EmailOtpChallenge:
    """Atomically supersede prior OTPs for `purpose`, store a salted PBKDF2 OTP,
    and send it via the transactional email provider without ever logging the code.
    """
    if enforce_cooldown:
        latest = db.execute(
            select(EmailOtpChallenge)
            .where(
                EmailOtpChallenge.user_id == user.id,
                EmailOtpChallenge.purpose == purpose,
            )
            .order_by(EmailOtpChallenge.created_at.desc())
            .limit(1)
        ).scalar_one_or_none()
        if latest is not None:
            elapsed = (now - latest.created_at).total_seconds()
            if elapsed < settings.otp_resend_cooldown_seconds:
                remaining = max(
                    1, int(settings.otp_resend_cooldown_seconds - elapsed + 0.999)
                )
                raise RateLimitExceededError(
                    f"Please wait {remaining} seconds before requesting a new verification code."
                )

    _invalidate_outstanding_otps(
        db,
        user_id=user.id,
        purpose=purpose,
        now=now,
        include_verified_reset_sessions=(purpose == "password_reset"),
    )

    raw_otp = generate_numeric_otp()
    otp_hash = hash_otp(raw_otp, purpose=purpose, email=normalized_email)
    challenge = EmailOtpChallenge(
        id=uuid.uuid4(),
        user_id=user.id,
        email=normalized_email,
        purpose=purpose,
        otp_hash=otp_hash,
        attempt_count=0,
        max_attempts=settings.otp_max_attempts,
        expires_at=now + timedelta(minutes=settings.otp_expire_minutes),
        created_at=now,
    )
    db.add(challenge)
    db.flush()

    if purpose == "email_verification":
        rendered = render_verification_otp_email(
            display_name=user.display_name,
            otp_code=raw_otp,
            expires_minutes=settings.otp_expire_minutes,
        )
    else:
        rendered = render_password_reset_otp_email(
            display_name=user.display_name,
            otp_code=raw_otp,
            expires_minutes=settings.otp_expire_minutes,
        )

    try:
        email_provider.send_email(
            EmailMessage(
                to_email=normalized_email,
                subject=rendered.subject,
                html_body=rendered.html_body,
                text_body=rendered.text_body,
            )
        )
    except Exception:
        db.rollback()
        raise

    _record_security_event(
        db,
        event_type=event_type,
        status="success",
        user_id=user.id,
        ctx=ctx,
        metadata={"purpose": purpose},
    )
    db.commit()
    return challenge


def _verify_and_consume_otp(
    db: Session,
    *,
    email: str,
    raw_otp: str,
    purpose: str,
    failure_event_type: str,
    ctx: RequestContext | None,
) -> tuple[User, EmailOtpChallenge, datetime]:
    """Validate and consume a 6-digit OTP atomically under advisory + row locks."""
    normalized_email = normalize_and_validate_email(email)
    try:
        clean_otp = normalize_and_validate_otp(raw_otp)
    except ValueError as exc:
        _record_security_event(
            db,
            event_type=failure_event_type,
            status="failure",
            ctx=ctx,
            metadata={"purpose": purpose, "reason": "malformed_otp"},
        )
        db.commit()
        raise ValidationConflictError(
            "Verification code must be a 6-digit number."
        ) from exc

    now = _now_utc()
    _acquire_advisory_lock(db, f"otp_verify:{purpose}:{normalized_email}")

    user = (
        db.execute(
            select(User)
            .where(
                func.lower(User.email) == normalized_email,
                User.account_status != "deleted",
            )
            .with_for_update()
            .execution_options(populate_existing=True)
        )
        .scalars()
        .first()
    )

    if user is not None:
        if user.account_status == "suspended":
            _record_security_event(
                db,
                event_type=failure_event_type,
                status="blocked",
                user_id=user.id,
                ctx=ctx,
                metadata={"purpose": purpose, "reason": "suspended"},
            )
            db.commit()
            raise AccountSuspendedError("This account has been suspended.")
        if user.account_status != "active":
            _record_security_event(
                db,
                event_type=failure_event_type,
                status="blocked",
                user_id=user.id,
                ctx=ctx,
                metadata={"purpose": purpose, "reason": "inactive"},
            )
            db.commit()
            raise AccountInactiveError("This account is not active.")

    challenge = (
        db.execute(
            select(EmailOtpChallenge)
            .where(
                EmailOtpChallenge.user_id == user.id,
                EmailOtpChallenge.purpose == purpose,
                EmailOtpChallenge.consumed_at.is_(None),
                EmailOtpChallenge.invalidated_at.is_(None),
            )
            .order_by(EmailOtpChallenge.created_at.desc())
            .limit(1)
            .with_for_update()
            .execution_options(populate_existing=True)
        ).scalar_one_or_none()
        if user is not None
        else None
    )

    if challenge is None:
        reason = "unknown_account" if user is None else "no_active_otp"
        if user is not None:
            latest = db.execute(
                select(EmailOtpChallenge)
                .where(
                    EmailOtpChallenge.user_id == user.id,
                    EmailOtpChallenge.purpose == purpose,
                )
                .order_by(EmailOtpChallenge.created_at.desc())
                .limit(1)
            ).scalar_one_or_none()
            if latest is not None:
                if latest.attempt_count >= latest.max_attempts:
                    reason = "max_attempts_exceeded"
                elif latest.consumed_at is not None:
                    reason = "already_consumed"
                elif latest.invalidated_at is not None:
                    reason = "superseded"
        _record_security_event(
            db,
            event_type=failure_event_type,
            status="failure",
            user_id=user.id if user else None,
            ctx=ctx,
            metadata={"purpose": purpose, "reason": reason},
        )
        db.commit()
        if reason == "max_attempts_exceeded" and purpose == "email_verification":
            raise ValidationConflictError(
                "Too many incorrect verification attempts. Please request a new code."
            )
        raise ValidationConflictError(
            "Verification code is invalid, expired, or has already been used."
        )

    if challenge.expires_at <= now:
        challenge.invalidated_at = now
        _record_security_event(
            db,
            event_type=failure_event_type,
            status="failure",
            user_id=user.id,
            ctx=ctx,
            metadata={"purpose": purpose, "reason": "expired"},
        )
        db.commit()
        raise ValidationConflictError(
            "Verification code has expired. Please request a new code."
        )

    if challenge.attempt_count >= challenge.max_attempts:
        challenge.invalidated_at = now
        _record_security_event(
            db,
            event_type=failure_event_type,
            status="failure",
            user_id=user.id,
            ctx=ctx,
            metadata={"purpose": purpose, "reason": "max_attempts_exceeded"},
        )
        db.commit()
        raise ValidationConflictError(
            "Too many incorrect verification attempts. Please request a new code."
        )

    if not verify_otp(
        clean_otp, challenge.otp_hash, purpose=purpose, email=normalized_email
    ):
        challenge.attempt_count += 1
        locked = challenge.attempt_count >= challenge.max_attempts
        if locked:
            challenge.invalidated_at = now
        _record_security_event(
            db,
            event_type=failure_event_type,
            status="failure",
            user_id=user.id,
            ctx=ctx,
            metadata={
                "purpose": purpose,
                "reason": "max_attempts_exceeded" if locked else "invalid_otp",
                "attempt_count": challenge.attempt_count,
            },
        )
        db.commit()
        if locked:
            raise ValidationConflictError(
                "Too many incorrect verification attempts. Please request a new code."
            )
        if purpose == "email_verification":
            remaining = challenge.max_attempts - challenge.attempt_count
            suffix = "s" if remaining != 1 else ""
            raise ValidationConflictError(
                f"Invalid verification code. {remaining} attempt{suffix} remaining."
            )
        raise ValidationConflictError(
            "Verification code is invalid, expired, or has already been used."
        )

    assert user is not None
    if user.email.strip().lower() != challenge.email.strip().lower():
        raise ValidationConflictError(
            "Verification code is invalid, expired, or has already been used."
        )

    challenge.consumed_at = now
    _invalidate_outstanding_otps(
        db,
        user_id=user.id,
        purpose=purpose,
        now=now,
        exclude_id=challenge.id,
        include_verified_reset_sessions=(purpose == "password_reset"),
    )
    return user, challenge, now


def register_with_email(
    db: Session,
    *,
    display_name: str,
    email: str,
    password: str,
    settings: AuthSettings,
    email_provider: EmailProvider,
    ctx: RequestContext | None = None,
    is_testing_account: bool = False,
) -> bool:
    """Register an unverified email/password account and dispatch a 5-minute verification OTP.

    Returns True when a new account is created and False when registration is safely
    suppressed because the normalized email already belongs to another non-deleted account.
    Never automatically merges accounts or issues session tokens before verification.
    """
    clean_name = validate_and_trim_display_name(display_name)
    normalized_email = normalize_and_validate_email(email)

    try:
        password_hash = hash_password(password)
    except PasswordPolicyError as exc:
        raise ValidationConflictError(str(exc)) from exc

    now = _now_utc()
    _acquire_advisory_lock(db, f"register:{normalized_email}")

    existing_user = (
        db.execute(
            select(User)
            .where(
                func.lower(User.email) == normalized_email,
                User.account_status != "deleted",
            )
            .with_for_update()
        )
        .scalars()
        .first()
    )

    if existing_user is not None:
        # Non-enumerating duplicate protection: never merge with Google or existing accounts.
        verify_dummy_password(password)
        _record_security_event(
            db,
            event_type="registration_duplicate_suppressed",
            status="blocked",
            user_id=existing_user.id,
            ctx=ctx,
            metadata={"provider": "email"},
        )
        db.commit()
        logger.info("Duplicate registration suppressed without enumeration.")
        return False

    new_user = User(
        id=uuid.uuid4(),
        public_user_id=_allocate_nm_id(db),
        display_name=clean_name,
        email=normalized_email,
        email_verified=False,
        email_verified_at=None,
        account_status="active",
        is_testing_account=bool(is_testing_account and settings.environment == "staging"),
        preferred_language="en",
        role="user",
        created_at=now,
        updated_at=now,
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
    db.add(
        UserCredential(
            id=uuid.uuid4(),
            user_id=new_user.id,
            password_hash=password_hash,
            hash_algorithm="argon2id",
            created_at=now,
            updated_at=now,
            password_changed_at=now,
        )
    )
    db.flush()

    _issue_and_send_otp(
        db,
        user=new_user,
        normalized_email=normalized_email,
        purpose="email_verification",
        settings=settings,
        email_provider=email_provider,
        ctx=ctx,
        now=now,
        event_type="registration_created",
        enforce_cooldown=False,
    )
    logger.info("Registered unverified email account=%s", new_user.public_user_id)
    return True


def verify_email_with_otp(
    db: Session,
    *,
    email: str,
    raw_otp: str,
    ctx: RequestContext | None = None,
) -> User:
    """Validate and consume a 6-digit email verification OTP atomically."""
    user, _, now = _verify_and_consume_otp(
        db,
        email=email,
        raw_otp=raw_otp,
        purpose="email_verification",
        failure_event_type="email_verification_failure",
        ctx=ctx,
    )
    user.email_verified = True
    user.email_verified_at = now
    user.updated_at = now

    _record_security_event(
        db,
        event_type="email_verified",
        status="success",
        user_id=user.id,
        ctx=ctx,
        metadata={"purpose": "email_verification"},
    )
    db.commit()
    db.refresh(user)
    logger.info("Verified email via OTP for account=%s", user.public_user_id)
    return user


def resend_verification_email(
    db: Session,
    *,
    email: str,
    settings: AuthSettings,
    email_provider: EmailProvider,
    ctx: RequestContext | None = None,
) -> bool:
    """Issue a new 5-minute verification OTP if an active unverified password account matches."""
    normalized_email = normalize_and_validate_email(email)
    now = _now_utc()
    _acquire_advisory_lock(db, f"otp_issue:email_verification:{normalized_email}")

    user = (
        db.execute(
            select(User)
            .where(
                func.lower(User.email) == normalized_email,
                User.account_status == "active",
            )
            .with_for_update()
        )
        .scalars()
        .first()
    )

    if user is None or user.email_verified:
        return False

    cred = db.execute(
        select(UserCredential).where(UserCredential.user_id == user.id)
    ).scalar_one_or_none()
    if cred is None:
        return False

    _issue_and_send_otp(
        db,
        user=user,
        normalized_email=normalized_email,
        purpose="email_verification",
        settings=settings,
        email_provider=email_provider,
        ctx=ctx,
        now=now,
        event_type="email_verification_resent",
        enforce_cooldown=True,
    )
    logger.info("Resent verification OTP for account=%s", user.public_user_id)
    return True


def authenticate_with_email_password(
    db: Session,
    *,
    email: str,
    password: str,
    settings: AuthSettings,
    ctx: RequestContext | None = None,
) -> AuthenticatedSessionBundle:
    """Authenticate an email/password account with Argon2id and issue RS256 session tokens."""
    normalized_email = normalize_and_validate_email(email)
    if (
        not isinstance(password, str)
        or not password
        or len(password) > MAX_PASSWORD_LENGTH
        or "\x00" in password
    ):
        verify_dummy_password("invalid-login-attempt-padding")
        raise UnauthorizedError("Invalid email or password.")

    now = _now_utc()

    row = db.execute(
        select(User, UserCredential)
        .join(UserCredential, UserCredential.user_id == User.id)
        .where(func.lower(User.email) == normalized_email)
    ).first()

    if row is None:
        verify_dummy_password(password)
        _record_security_event(
            db,
            event_type="login_failure",
            status="failure",
            ctx=ctx,
            metadata={"provider": "email", "reason": "invalid_credentials"},
        )
        db.commit()
        raise UnauthorizedError("Invalid email or password.")

    user, cred = row
    if not verify_password(password, cred.password_hash):
        _record_security_event(
            db,
            event_type="login_failure",
            status="failure",
            user_id=user.id,
            ctx=ctx,
            metadata={"provider": "email", "reason": "invalid_credentials"},
        )
        db.commit()
        raise UnauthorizedError("Invalid email or password.")

    locked_user = db.execute(
        select(User).where(User.id == user.id).with_for_update()
    ).scalar_one()
    locked_cred = db.execute(
        select(UserCredential).where(UserCredential.user_id == user.id).with_for_update()
    ).scalar_one()

    if locked_user.account_status == "suspended":
        _revoke_all_active_sessions_in_tx(
            db, user_id=locked_user.id, reason="suspended", now=now
        )
        _record_security_event(
            db,
            event_type="login_blocked_suspended",
            status="blocked",
            user_id=locked_user.id,
            ctx=ctx,
            metadata={"provider": "email"},
        )
        db.commit()
        raise AccountSuspendedError("This account has been suspended.")

    if locked_user.account_status != "active":
        _record_security_event(
            db,
            event_type="login_blocked_inactive",
            status="blocked",
            user_id=locked_user.id,
            ctx=ctx,
            metadata={"provider": "email", "account_status": locked_user.account_status},
        )
        db.commit()
        raise AccountInactiveError("This account is not active.")

    if not locked_user.email_verified:
        _record_security_event(
            db,
            event_type="login_blocked_unverified",
            status="blocked",
            user_id=locked_user.id,
            ctx=ctx,
            metadata={"provider": "email"},
        )
        db.commit()
        raise EmailNotVerifiedError(
            "Please verify your email address before signing in."
        )

    if needs_password_rehash(locked_cred.password_hash):
        locked_cred.password_hash = hash_password(password)
        locked_cred.updated_at = now

    locked_user.last_login_at = now
    locked_user.updated_at = now

    session_row, access_token, raw_refresh, expires_in = _issue_session_and_tokens(
        db,
        user=locked_user,
        settings=settings,
        device_info=ctx.device_info if ctx else None,
        now=now,
    )
    _record_security_event(
        db,
        event_type="login_success",
        status="success",
        user_id=locked_user.id,
        session_id=session_row.id,
        ctx=ctx,
        metadata={"provider": "email"},
    )
    db.commit()
    db.refresh(locked_user)
    db.refresh(session_row)

    logger.info("Email/password login succeeded for account=%s", locked_user.public_user_id)
    return AuthenticatedSessionBundle(
        user=locked_user,
        session=session_row,
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in=expires_in,
        is_new_account=False,
    )


def request_password_reset(
    db: Session,
    *,
    email: str,
    settings: AuthSettings,
    email_provider: EmailProvider,
    ctx: RequestContext | None = None,
) -> bool:
    """Issue a 5-minute password-reset OTP when an active, verified email/password account exists."""
    normalized_email = normalize_and_validate_email(email)
    now = _now_utc()
    _acquire_advisory_lock(db, f"otp_issue:password_reset:{normalized_email}")

    row = db.execute(
        select(User, UserCredential)
        .join(UserCredential, UserCredential.user_id == User.id)
        .where(
            func.lower(User.email) == normalized_email,
            User.account_status == "active",
            User.email_verified.is_(True),
        )
        .with_for_update()
    ).first()

    if row is None:
        return False

    user, _ = row
    _issue_and_send_otp(
        db,
        user=user,
        normalized_email=normalized_email,
        purpose="password_reset",
        settings=settings,
        email_provider=email_provider,
        ctx=ctx,
        now=now,
        event_type="password_reset_requested",
        enforce_cooldown=True,
    )
    logger.info("Dispatched password reset OTP for account=%s", user.public_user_id)
    return True


def verify_password_reset_otp(
    db: Session,
    *,
    email: str,
    raw_otp: str,
    settings: AuthSettings,
    ctx: RequestContext | None = None,
) -> tuple[User, str]:
    """Validate & consume a password-reset OTP atomically and issue a short-lived single-use reset token."""
    user, challenge, now = _verify_and_consume_otp(
        db,
        email=email,
        raw_otp=raw_otp,
        purpose="password_reset",
        failure_event_type="password_reset_otp_failure",
        ctx=ctx,
    )

    cred = db.execute(
        select(UserCredential).where(UserCredential.user_id == user.id)
    ).scalar_one_or_none()
    if cred is None:
        db.rollback()
        raise AccountInactiveError("This account is not eligible for password reset.")

    raw_reset_token = generate_one_time_token()
    challenge.reset_token_hash = hash_one_time_token(raw_reset_token)
    challenge.reset_token_expires_at = now + timedelta(
        minutes=settings.password_reset_session_expire_minutes
    )

    _record_security_event(
        db,
        event_type="password_reset_otp_verified",
        status="success",
        user_id=user.id,
        ctx=ctx,
        metadata={"purpose": "password_reset"},
    )
    db.commit()
    db.refresh(user)
    logger.info("Verified password reset OTP for account=%s", user.public_user_id)
    return user, raw_reset_token


def _send_password_changed_notification(
    *,
    email_provider: EmailProvider,
    user: User,
    changed_at: datetime,
) -> None:
    rendered = render_password_changed_email(
        display_name=user.display_name,
        changed_at_utc=changed_at,
    )
    try:
        email_provider.send_email(
            EmailMessage(
                to_email=user.email,
                subject=rendered.subject,
                html_body=rendered.html_body,
                text_body=rendered.text_body,
            )
        )
    except EmailDeliveryError as exc:
        logger.warning(
            "Password change confirmation email delivery failed for account=%s: %s",
            user.public_user_id,
            type(exc).__name__,
        )


def reset_password_with_token(
    db: Session,
    *,
    raw_token: str,
    new_password: str,
    email_provider: EmailProvider,
    email: str | None = None,
    ctx: RequestContext | None = None,
) -> User:
    """Validate single-use verified reset session token, replace Argon2id hash, and revoke all sessions."""
    try:
        new_hash = hash_password(new_password)
    except PasswordPolicyError as exc:
        raise ValidationConflictError(str(exc)) from exc

    normalized_email: str | None = None
    if email is not None and email.strip():
        normalized_email = normalize_and_validate_email(email)

    try:
        token_hash = hash_one_time_token(raw_token)
    except ValueError as exc:
        _record_security_event(
            db,
            event_type="password_reset_failure",
            status="failure",
            ctx=ctx,
            metadata={"reason": "malformed_token"},
        )
        db.commit()
        raise ValidationConflictError(
            "Password reset session is invalid, expired, or has already been used."
        ) from exc

    now = _now_utc()
    challenge_row = db.execute(
        select(EmailOtpChallenge)
        .where(
            EmailOtpChallenge.purpose == "password_reset",
            EmailOtpChallenge.reset_token_hash == token_hash,
        )
        .with_for_update()
        .execution_options(populate_existing=True)
    ).scalar_one_or_none()

    if (
        challenge_row is None
        or challenge_row.consumed_at is None
        or challenge_row.invalidated_at is not None
        or challenge_row.reset_token_consumed_at is not None
        or challenge_row.reset_token_expires_at is None
        or challenge_row.reset_token_expires_at <= now
    ):
        reason = (
            "unknown_token"
            if challenge_row is None
            else (
                "otp_unverified"
                if challenge_row.consumed_at is None
                else (
                    "already_consumed"
                    if challenge_row.reset_token_consumed_at is not None
                    else (
                        "superseded"
                        if challenge_row.invalidated_at is not None
                        else "expired"
                    )
                )
            )
        )
        _record_security_event(
            db,
            event_type="password_reset_failure",
            status="failure",
            user_id=challenge_row.user_id if challenge_row else None,
            ctx=ctx,
            metadata={"reason": reason},
        )
        db.commit()
        raise ValidationConflictError(
            "Password reset session is invalid, expired, or has already been used."
        )

    if (
        normalized_email is not None
        and challenge_row.email.strip().lower() != normalized_email
    ):
        _record_security_event(
            db,
            event_type="password_reset_failure",
            status="failure",
            user_id=challenge_row.user_id,
            ctx=ctx,
            metadata={"reason": "email_mismatch"},
        )
        db.commit()
        raise ValidationConflictError(
            "Password reset session is invalid, expired, or has already been used."
        )

    user = db.execute(
        select(User)
        .where(User.id == challenge_row.user_id)
        .with_for_update()
        .execution_options(populate_existing=True)
    ).scalar_one_or_none()
    cred = (
        db.execute(
            select(UserCredential)
            .where(UserCredential.user_id == challenge_row.user_id)
            .with_for_update()
        ).scalar_one_or_none()
        if user is not None
        else None
    )

    if user is None or user.account_status == "deleted":
        raise AccountInactiveError("This account is not active.")
    if user.account_status == "suspended":
        raise AccountSuspendedError("This account has been suspended.")
    if user.account_status != "active" or cred is None:
        raise AccountInactiveError("This account is not eligible for password reset.")
    if user.email.strip().lower() != challenge_row.email.strip().lower():
        raise ValidationConflictError(
            "Password reset session is invalid, expired, or has already been used."
        )

    cred.password_hash = new_hash
    cred.hash_algorithm = "argon2id"
    cred.updated_at = now
    cred.password_changed_at = now

    challenge_row.reset_token_consumed_at = now
    _invalidate_outstanding_otps(
        db,
        user_id=user.id,
        purpose="password_reset",
        now=now,
        exclude_id=challenge_row.id,
        include_verified_reset_sessions=True,
    )
    revoked_count = _revoke_all_active_sessions_in_tx(
        db, user_id=user.id, reason="password_reset", now=now
    )
    user.updated_at = now

    _record_security_event(
        db,
        event_type="password_reset_completed",
        status="success",
        user_id=user.id,
        ctx=ctx,
        metadata={"revoked_sessions": revoked_count},
    )
    db.commit()
    db.refresh(user)

    _send_password_changed_notification(
        email_provider=email_provider,
        user=user,
        changed_at=now,
    )
    logger.info("Completed password reset for account=%s", user.public_user_id)
    return user


def change_user_password(
    db: Session,
    *,
    user: User,
    current_session: UserSession,
    current_password: str,
    new_password: str,
    email_provider: EmailProvider,
    ctx: RequestContext | None = None,
) -> int:
    """Change password for an authenticated password account and revoke other sessions."""
    try:
        new_hash = hash_password(new_password)
    except PasswordPolicyError as exc:
        raise ValidationConflictError(str(exc)) from exc

    now = _now_utc()
    locked_user = db.execute(
        select(User).where(User.id == user.id).with_for_update()
    ).scalar_one()

    if locked_user.account_status != "active":
        raise AccountInactiveError("This account is not active.")

    cred = db.execute(
        select(UserCredential)
        .where(UserCredential.user_id == locked_user.id)
        .with_for_update()
    ).scalar_one_or_none()

    if cred is None:
        _record_security_event(
            db,
            event_type="password_change_blocked_no_local_password",
            status="blocked",
            user_id=locked_user.id,
            session_id=current_session.id,
            ctx=ctx,
        )
        db.commit()
        raise ValidationConflictError(
            "This account signs in with Google and does not have a local password. "
            "A separate password setup flow is required."
        )

    if not verify_password(current_password, cred.password_hash):
        _record_security_event(
            db,
            event_type="password_change_failure",
            status="failure",
            user_id=locked_user.id,
            session_id=current_session.id,
            ctx=ctx,
            metadata={"reason": "wrong_current_password"},
        )
        db.commit()
        raise UnauthorizedError("Current password is incorrect.")

    cred.password_hash = new_hash
    cred.hash_algorithm = "argon2id"
    cred.updated_at = now
    cred.password_changed_at = now
    locked_user.updated_at = now

    _invalidate_outstanding_otps(
        db,
        user_id=locked_user.id,
        purpose="password_reset",
        now=now,
        include_verified_reset_sessions=True,
    )

    revoke_result = db.execute(
        update(UserSession)
        .where(
            UserSession.user_id == locked_user.id,
            UserSession.id != current_session.id,
            UserSession.revoked_at.is_(None),
        )
        .values(revoked_at=now, revocation_reason="password_changed")
    )
    revoked_other_count = int(revoke_result.rowcount or 0)

    _record_security_event(
        db,
        event_type="password_changed",
        status="success",
        user_id=locked_user.id,
        session_id=current_session.id,
        ctx=ctx,
        metadata={"revoked_other_sessions": revoked_other_count},
    )
    db.commit()
    db.refresh(locked_user)

    _send_password_changed_notification(
        email_provider=email_provider,
        user=locked_user,
        changed_at=now,
    )
    logger.info(
        "Changed password for account=%s revoked_other=%s",
        locked_user.public_user_id,
        revoked_other_count,
    )
    return revoked_other_count


