"""FastAPI `/api/v1` routes for Nyaya Mitra Google Sign-In, Email OTP, RS256 tokens, sessions, and accounts."""

import logging
import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.auth_config import AuthConfigurationError, AuthSettings, get_auth_settings
from app.core.google_oauth import VerifyTokenFn
from app.core.jwt_tokens import TokenValidationError, decode_access_token
from app.db.account_models import User, UserSession
from app.db.pg_database import get_pg_session
from app.routes.api_v1_schemas import (  # noqa: F401
    AuthSessionResponse,
    ChangePasswordRequest,
    DeleteAccountRequest,
    DeleteAccountResponse,
    EmailLoginRequest,
    ForgotPasswordRequest,
    GoogleSignInRequest,
    MessageResponse,
    ProfileUpdateRequest,
    RefreshTokenRequest,
    RegisterRequest,
    ResendVerificationRequest,
    ResetPasswordRequest,
    SessionItemResponse,
    SessionsListResponse,
    UserProfileResponse,
    VerifyEmailRequest,
    VerifyResetOtpRequest,
    VerifyResetOtpResponse,
    _profile_response_for_user,
)
from app.routes.auth_rate_limiter import (  # noqa: F401
    AuthRateLimiter,
    _client_ip,
    resolve_client_ip,
)
from app.services.account_service import (
    AccountServiceError,
    RequestContext,
    authenticate_with_email_password,
    authenticate_with_google,
    change_user_password,
    delete_user_account_with_reauth,
    list_active_sessions,
    logout_all_sessions,
    logout_current_session,
    normalize_and_validate_email,
    refresh_user_session,
    register_with_email,
    request_password_reset,
    resend_verification_email,
    reset_password_with_token,
    revoke_user_session,
    update_user_profile,
    verify_email_with_otp,
    verify_password_reset_otp,
)
from app.services.email_service import EmailDeliveryError, EmailProvider, create_email_provider

logger = logging.getLogger("nyaya_mitra.api_v1")

router = APIRouter(prefix="/api/v1", tags=["Accounts & Auth"])

_bearer_scheme = HTTPBearer(auto_error=False)


auth_rate_limiter = AuthRateLimiter(max_requests=30, window_seconds=60)


def get_google_verifier_dependency() -> VerifyTokenFn | None:
    """Dependency hook allowing test overrides while defaulting to Google's real verifier."""
    return None


def get_email_provider_dependency(
    settings: AuthSettings = Depends(get_auth_settings),
) -> EmailProvider:
    """Dependency providing configured transactional email delivery (fail-closed)."""
    try:
        return create_email_provider(settings)
    except EmailDeliveryError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Email delivery service is not configured.",
        ) from exc


def get_rate_limiter() -> AuthRateLimiter:
    return auth_rate_limiter



def _build_request_context(
    request: Request,
    *,
    settings: AuthSettings | None = None,
    device_info: str | None = None,
) -> RequestContext:
    resolved_settings = settings or get_auth_settings()
    client_host = resolve_client_ip(request, resolved_settings)
    user_agent = request.headers.get("user-agent")
    return RequestContext(
        ip_address=None if client_host == "unknown" else client_host,
        user_agent=user_agent,
        device_info=device_info or user_agent,
    )


def _enforce_auth_rate_limit(
    request: Request,
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    settings: AuthSettings = Depends(get_auth_settings),
) -> None:
    limiter.check(f"{request.url.path}:{_client_ip(request, settings)}", scope="route")


def _route_rate_limit(max_requests: int, window_seconds: int):
    def _dep(
        request: Request,
        limiter: AuthRateLimiter = Depends(get_rate_limiter),
        settings: AuthSettings = Depends(get_auth_settings),
    ) -> None:
        limiter.check(
            f"{request.url.path}:{_client_ip(request, settings)}",
            max_requests=max_requests,
            window_seconds=window_seconds,
            scope="route",
        )

    return _dep



def get_current_active_principal(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> tuple[User, UserSession]:
    """Validate RS256 Bearer token, account active status, and unrevoked server session."""
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication credentials were not provided.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        claims = decode_access_token(credentials.credentials, settings)
    except AuthConfigurationError as exc:
        logger.error("Auth configuration error during token decode: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Authentication service is not configured.",
        ) from exc
    except TokenValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired access token.",
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc

    user = db.execute(select(User).where(User.id == claims.user_id)).scalar_one_or_none()
    if user is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Account not found for token.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    if user.account_status == "suspended":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account has been suspended.",
        )

    if user.account_status != "active":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account is not active.",
        )

    now = datetime.now(timezone.utc)
    session_row = db.execute(
        select(UserSession).where(
            UserSession.id == claims.session_id,
            UserSession.user_id == user.id,
        )
    ).scalar_one_or_none()

    if (
        session_row is None
        or session_row.revoked_at is not None
        or session_row.expires_at <= now
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session is invalid or has been revoked.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return user, session_row


def _raise_service_http_error(exc: Exception) -> None:
    if isinstance(exc, HTTPException):
        raise exc
    if isinstance(exc, AuthConfigurationError):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    if isinstance(exc, EmailDeliveryError):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Email delivery service is temporarily unavailable. Please try again later.",
        ) from exc
    if isinstance(exc, AccountServiceError):
        headers = (
            {"WWW-Authenticate": "Bearer"}
            if exc.status_code == status.HTTP_401_UNAUTHORIZED
            else None
        )
        raise HTTPException(
            status_code=exc.status_code,
            detail=str(exc),
            headers=headers,
        ) from exc
    if isinstance(exc, SQLAlchemyError):
        logger.exception("Database error in /api/v1 account route")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Account database service temporarily unavailable.",
        ) from exc
    logger.exception("Unexpected error in /api/v1 account route")
    raise HTTPException(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        detail="An unexpected internal error occurred.",
    ) from exc


# ---------------------------------------------------------------------------
# Authentication Endpoints
# ---------------------------------------------------------------------------


@router.post("/auth/google", response_model=AuthSessionResponse)
def google_sign_in(
    body: GoogleSignInRequest,
    request: Request,
    _: None = Depends(_enforce_auth_rate_limit),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    verify_fn: VerifyTokenFn | None = Depends(get_google_verifier_dependency),
) -> AuthSessionResponse:
    ctx = _build_request_context(
        request, settings=settings, device_info=body.device_info
    )
    try:
        bundle = authenticate_with_google(
            db,
            google_id_token=body.id_token,
            settings=settings,
            ctx=ctx,
            verify_fn=verify_fn,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return AuthSessionResponse(
        access_token=bundle.access_token,
        refresh_token=bundle.refresh_token,
        expires_in=bundle.expires_in,
        session_id=bundle.session.id,
        is_new_account=bundle.is_new_account,
        user=_profile_response_for_user(db, bundle.user),
    )


@router.post(
    "/auth/register",
    response_model=MessageResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def register_email_account(
    body: RegisterRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(10, 300)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        register_with_email(
            db,
            display_name=body.display_name,
            email=normalized_email,
            password=body.password,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
        limiter.record_otp_sent(
            purpose="email_verification",
            normalized_email=normalized_email,
            cooldown_seconds=settings.otp_resend_cooldown_seconds,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    # Identical non-enumerating response whether created or duplicate email suppressed.
    return MessageResponse(
        status="accepted",
        message=(
            "If this email address is eligible for registration, a 6-digit verification "
            "code has been sent. Please verify your email within 5 minutes."
        ),
    )


@router.post("/auth/verify-email", response_model=MessageResponse)
def verify_email(
    body: VerifyEmailRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(15, 300)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> MessageResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check(
            f"otp_verify:email_verification:{normalized_email}",
            max_requests=10,
            window_seconds=300,
            scope="otp_verify",
        )
        verify_email_with_otp(
            db,
            email=normalized_email,
            raw_otp=body.otp,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="success",
        message="Your email has been verified. You can now sign in.",
    )


@router.post(
    "/auth/resend-verification",
    response_model=MessageResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def resend_verification(
    body: ResendVerificationRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(5, 300)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check_otp_cooldown(
            purpose="email_verification",
            normalized_email=normalized_email,
            cooldown_seconds=settings.otp_resend_cooldown_seconds,
        )
        limiter.check(
            f"resend_email:{normalized_email}",
            max_requests=4,
            window_seconds=300,
            scope="otp_resend_email",
        )
        resend_verification_email(
            db,
            email=normalized_email,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
        limiter.record_otp_sent(
            purpose="email_verification",
            normalized_email=normalized_email,
            cooldown_seconds=settings.otp_resend_cooldown_seconds,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="accepted",
        message=(
            "If an unverified email/password account matches that address, "
            "a new 6-digit verification code has been sent."
        ),
    )


@router.post("/auth/login", response_model=AuthSessionResponse)
def email_password_login(
    body: EmailLoginRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(15, 60)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> AuthSessionResponse:
    ctx = _build_request_context(
        request, settings=settings, device_info=body.device_info
    )
    normalized_email: str | None = None
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check_login_lockout(normalized_email)
        bundle = authenticate_with_email_password(
            db,
            email=normalized_email,
            password=body.password,
            settings=settings,
            ctx=ctx,
        )
        limiter.clear_login_failures(normalized_email)
    except HTTPException:
        raise
    except Exception as exc:
        if normalized_email is not None and getattr(exc, "status_code", None) == 401:
            limiter.record_login_failure(normalized_email)
        _raise_service_http_error(exc)

    return AuthSessionResponse(
        access_token=bundle.access_token,
        refresh_token=bundle.refresh_token,
        expires_in=bundle.expires_in,
        session_id=bundle.session.id,
        is_new_account=False,
        user=_profile_response_for_user(db, bundle.user),
    )


@router.post(
    "/auth/forgot-password",
    response_model=MessageResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def forgot_password(
    body: ForgotPasswordRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(5, 300)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check_otp_cooldown(
            purpose="password_reset",
            normalized_email=normalized_email,
            cooldown_seconds=settings.otp_resend_cooldown_seconds,
        )
        limiter.check(
            f"forgot_email:{normalized_email}",
            max_requests=4,
            window_seconds=300,
            scope="otp_forgot_email",
        )
        request_password_reset(
            db,
            email=normalized_email,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
        limiter.record_otp_sent(
            purpose="password_reset",
            normalized_email=normalized_email,
            cooldown_seconds=settings.otp_resend_cooldown_seconds,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="accepted",
        message=(
            "If an eligible email/password account matches that address, "
            "a 6-digit password reset code has been sent."
        ),
    )


@router.post("/auth/verify-reset-otp", response_model=VerifyResetOtpResponse)
def verify_reset_otp(
    body: VerifyResetOtpRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(15, 300)),
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> VerifyResetOtpResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check(
            f"otp_verify:password_reset:{normalized_email}",
            max_requests=10,
            window_seconds=300,
            scope="otp_verify",
        )
        _, reset_token = verify_password_reset_otp(
            db,
            email=normalized_email,
            raw_otp=body.otp,
            settings=settings,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return VerifyResetOtpResponse(
        status="success",
        message="Verification code confirmed. Enter your new password.",
        reset_token=reset_token,
    )


@router.post("/auth/reset-password", response_model=MessageResponse)
def reset_password(
    body: ResetPasswordRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(10, 300)),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request, settings=settings)
    try:
        reset_password_with_token(
            db,
            raw_token=body.reset_token,
            new_password=body.new_password,
            email=body.email,
            email_provider=email_provider,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="success",
        message="Your password has been reset. Please sign in with your new password.",
    )


@router.post("/auth/change-password", response_model=MessageResponse)
def change_password(
    body: ChangePasswordRequest,
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    user, current_session = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        revoked_other = change_user_password(
            db,
            user=user,
            current_session=current_session,
            current_password=body.current_password,
            new_password=body.new_password,
            email_provider=email_provider,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="success",
        message="Password changed successfully.",
        revoked_sessions=revoked_other,
    )



@router.post("/auth/refresh", response_model=AuthSessionResponse)
def refresh_tokens(
    body: RefreshTokenRequest,
    request: Request,
    _: None = Depends(_enforce_auth_rate_limit),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> AuthSessionResponse:
    ctx = _build_request_context(
        request, settings=settings, device_info=body.device_info
    )
    try:
        bundle = refresh_user_session(
            db,
            raw_refresh_token=body.refresh_token,
            settings=settings,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return AuthSessionResponse(
        access_token=bundle.access_token,
        refresh_token=bundle.refresh_token,
        expires_in=bundle.expires_in,
        session_id=bundle.session.id,
        is_new_account=False,
        user=_profile_response_for_user(db, bundle.user),
    )


@router.post("/auth/logout", response_model=MessageResponse)
def logout(
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> MessageResponse:
    user, session_row = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        logout_current_session(db, user=user, session_row=session_row, ctx=ctx)
    except Exception as exc:
        _raise_service_http_error(exc)
    return MessageResponse(status="success", message="Signed out of current session.")


@router.post("/auth/logout-all", response_model=MessageResponse)
def logout_all(
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> MessageResponse:
    user, _ = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        revoked = logout_all_sessions(db, user=user, ctx=ctx)
    except Exception as exc:
        _raise_service_http_error(exc)
    return MessageResponse(
        status="success",
        message="Signed out from all active sessions.",
        revoked_sessions=revoked,
    )


# ---------------------------------------------------------------------------
# Profile, Sessions & Deletion Endpoints
# ---------------------------------------------------------------------------


@router.get("/users/me", response_model=UserProfileResponse)
def get_my_profile(
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
) -> UserProfileResponse:
    user, _ = principal
    return _profile_response_for_user(db, user)


@router.patch("/users/me", response_model=UserProfileResponse)
def patch_my_profile(
    body: ProfileUpdateRequest,
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> UserProfileResponse:
    user, _ = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        updated = update_user_profile(
            db,
            user=user,
            display_name=body.display_name,
            preferred_language=body.preferred_language,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)
    return _profile_response_for_user(db, updated)


@router.get("/users/me/sessions", response_model=SessionsListResponse)
def get_my_sessions(
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
) -> SessionsListResponse:
    user, current_session = principal
    try:
        rows = list_active_sessions(db, user_id=user.id)
    except Exception as exc:
        _raise_service_http_error(exc)

    return SessionsListResponse(
        sessions=[
            SessionItemResponse(
                session_id=row.id,
                device_info=row.device_info,
                created_at=row.created_at,
                last_used_at=row.last_used_at,
                expires_at=row.expires_at,
                is_current=(row.id == current_session.id),
            )
            for row in rows
        ]
    )


@router.delete("/users/me/sessions/{session_id}", response_model=MessageResponse)
def delete_my_session(
    session_id: uuid.UUID,
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> MessageResponse:
    user, _ = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        revoke_user_session(db, user=user, target_session_id=session_id, ctx=ctx)
    except Exception as exc:
        _raise_service_http_error(exc)
    return MessageResponse(status="success", message="Session revoked.")


@router.delete("/users/me", response_model=DeleteAccountResponse)
def delete_my_account(
    body: DeleteAccountRequest,
    request: Request,
    principal: tuple[User, UserSession] = Depends(get_current_active_principal),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    verify_fn: VerifyTokenFn | None = Depends(get_google_verifier_dependency),
) -> DeleteAccountResponse:
    user, _ = principal
    ctx = _build_request_context(request, settings=settings)
    try:
        retired_id, deleted_at = delete_user_account_with_reauth(
            db,
            user_id=user.id,
            google_id_token=body.google_id_token,
            password=body.password,
            confirmation=body.confirmation,
            settings=settings,
            reason=body.reason,
            ctx=ctx,
            verify_fn=verify_fn,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return DeleteAccountResponse(
        status="success",
        message="Your Nyaya Mitra account has been deleted.",
        retired_public_user_id=retired_id,
        deleted_at=deleted_at,
    )
