"""FastAPI `/api/v1` routes for Nyaya Mitra Google Sign-In, RS256 tokens, sessions, and accounts."""

from __future__ import annotations

import html
import logging
import re
import threading
import time
import uuid
from collections import defaultdict, deque
from datetime import datetime, timezone
from typing import Any, Literal
from urllib.parse import parse_qs, urlencode

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import HTMLResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from account_models import AuthIdentity, User, UserCredential, UserSession
from account_service import (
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
    verify_email_with_token,
)
from auth_config import AuthConfigurationError, AuthSettings, get_auth_settings
from email_service import EmailDeliveryError, EmailProvider, create_email_provider
from google_oauth import VerifyTokenFn
from jwt_tokens import TokenValidationError, decode_access_token
from pg_database import get_pg_session

logger = logging.getLogger("nyaya_mitra.api_v1")

router = APIRouter(prefix="/api/v1", tags=["Accounts & Auth"])

_bearer_scheme = HTTPBearer(auto_error=False)


class AuthRateLimiter:
    """Thread-safe sliding-window rate limiter keyed by client IP and route/email bucket."""

    def __init__(
        self,
        *,
        max_requests: int = 30,
        window_seconds: int = 60,
        enforce_route_limits: bool = True,
        max_login_failures: int = 8,
        login_failure_window_seconds: int = 300,
    ) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self.enforce_route_limits = enforce_route_limits
        self.max_login_failures = max_login_failures
        self.login_failure_window_seconds = login_failure_window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._login_failures: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def check(
        self,
        key: str,
        *,
        max_requests: int | None = None,
        window_seconds: int | None = None,
    ) -> None:
        now = time.monotonic()
        effective_window = (
            window_seconds
            if (self.enforce_route_limits and window_seconds is not None)
            else self.window_seconds
        )
        effective_max = (
            min(self.max_requests, max_requests)
            if (self.enforce_route_limits and max_requests is not None)
            else self.max_requests
        )
        cutoff = now - effective_window
        with self._lock:
            bucket = self._hits[key]
            while bucket and bucket[0] <= cutoff:
                bucket.popleft()
            if len(bucket) >= effective_max:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many authentication requests. Please wait and try again.",
                )
            bucket.append(now)

    def check_login_lockout(self, normalized_email: str) -> None:
        now = time.monotonic()
        cutoff = now - self.login_failure_window_seconds
        key = f"login_fail:{normalized_email}"
        with self._lock:
            bucket = self._login_failures[key]
            while bucket and bucket[0] <= cutoff:
                bucket.popleft()
            if len(bucket) >= self.max_login_failures:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many failed login attempts. Please wait before trying again.",
                )

    def record_login_failure(self, normalized_email: str) -> None:
        now = time.monotonic()
        cutoff = now - self.login_failure_window_seconds
        key = f"login_fail:{normalized_email}"
        with self._lock:
            bucket = self._login_failures[key]
            while bucket and bucket[0] <= cutoff:
                bucket.popleft()
            bucket.append(now)

    def clear_login_failures(self, normalized_email: str) -> None:
        key = f"login_fail:{normalized_email}"
        with self._lock:
            self._login_failures.pop(key, None)

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()
            self._login_failures.clear()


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


def _client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    return forwarded or (request.client.host if request.client else "unknown")


def _build_request_context(
    request: Request,
    device_info: str | None = None,
) -> RequestContext:
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    client_host = forwarded or (request.client.host if request.client else None)
    user_agent = request.headers.get("user-agent")
    return RequestContext(
        ip_address=client_host,
        user_agent=user_agent,
        device_info=device_info or user_agent,
    )


def _enforce_auth_rate_limit(
    request: Request,
    limiter: AuthRateLimiter = Depends(get_rate_limiter),
) -> None:
    limiter.check(f"{request.url.path}:{_client_ip(request)}")


def _route_rate_limit(max_requests: int, window_seconds: int):
    def _dep(
        request: Request,
        limiter: AuthRateLimiter = Depends(get_rate_limiter),
    ) -> None:
        limiter.check(
            f"{request.url.path}:{_client_ip(request)}",
            max_requests=max_requests,
            window_seconds=window_seconds,
        )

    return _dep


# ---------------------------------------------------------------------------
# Request & Response Schemas
# ---------------------------------------------------------------------------


class GoogleSignInRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_token: str = Field(min_length=10, max_length=8192)
    device_info: str | None = Field(default=None, max_length=255)


class RegisterRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    display_name: str = Field(min_length=1, max_length=100)
    email: str = Field(min_length=3, max_length=255)
    password: str = Field(min_length=1, max_length=256)


class VerifyEmailRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    token: str = Field(min_length=16, max_length=256)


class ResendVerificationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=255)


class EmailLoginRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=255)
    password: str = Field(min_length=1, max_length=256)
    device_info: str | None = Field(default=None, max_length=255)


class ForgotPasswordRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=255)


class ResetPasswordRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    token: str = Field(min_length=16, max_length=256)
    new_password: str = Field(min_length=1, max_length=256)


class ChangePasswordRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    current_password: str = Field(min_length=1, max_length=256)
    new_password: str = Field(min_length=1, max_length=256)


class RefreshTokenRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    refresh_token: str = Field(min_length=16, max_length=512)
    device_info: str | None = Field(default=None, max_length=255)


class ProfileUpdateRequest(BaseModel):
    """Permits editing only user-controlled Nyaya Mitra display name and language."""

    model_config = ConfigDict(extra="forbid")

    display_name: str | None = Field(default=None, min_length=1, max_length=100)
    preferred_language: Literal["en", "te"] | None = None


class DeleteAccountRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    google_id_token: str | None = Field(default=None, min_length=10, max_length=8192)
    password: str | None = Field(default=None, min_length=1, max_length=256)
    confirmation: str = Field(min_length=1, max_length=64)
    reason: str | None = Field(default=None, max_length=255)


class UserProfileResponse(BaseModel):
    public_user_id: str
    display_name: str
    email: str
    email_verified: bool
    email_verified_at: datetime | None = None
    preferred_language: str
    account_status: str
    is_testing_account: bool
    role: str
    has_password: bool = False
    has_google: bool = False
    created_at: datetime
    last_login_at: datetime | None = None

    @classmethod
    def from_user(
        cls,
        user: User,
        *,
        has_password: bool = False,
        has_google: bool = False,
    ) -> "UserProfileResponse":
        return cls(
            public_user_id=user.public_user_id,
            display_name=user.display_name,
            email=user.email,
            email_verified=user.email_verified,
            email_verified_at=user.email_verified_at,
            preferred_language=user.preferred_language,
            account_status=user.account_status,
            is_testing_account=user.is_testing_account,
            role=user.role,
            has_password=has_password,
            has_google=has_google,
            created_at=user.created_at,
            last_login_at=user.last_login_at,
        )


def _profile_response_for_user(db: Session, user: User) -> UserProfileResponse:
    has_password = (
        db.execute(
            select(UserCredential.id).where(UserCredential.user_id == user.id)
        ).scalar_one_or_none()
        is not None
    )
    has_google = (
        db.execute(
            select(AuthIdentity.id).where(
                AuthIdentity.user_id == user.id,
                AuthIdentity.provider == "google",
            )
        ).scalar_one_or_none()
        is not None
    )
    return UserProfileResponse.from_user(
        user,
        has_password=has_password,
        has_google=has_google,
    )


class AuthSessionResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    session_id: uuid.UUID
    is_new_account: bool
    user: UserProfileResponse


class SessionItemResponse(BaseModel):
    session_id: uuid.UUID
    device_info: str | None = None
    created_at: datetime
    last_used_at: datetime
    expires_at: datetime
    is_current: bool


class SessionsListResponse(BaseModel):
    sessions: list[SessionItemResponse]


class MessageResponse(BaseModel):
    status: str
    message: str
    revoked_sessions: int | None = None


class DeleteAccountResponse(BaseModel):
    status: str
    message: str
    retired_public_user_id: str
    deleted_at: datetime


# ---------------------------------------------------------------------------
# Authenticated Principal Dependency
# ---------------------------------------------------------------------------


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
    ctx = _build_request_context(request, device_info=body.device_info)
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
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request)
    try:
        register_with_email(
            db,
            display_name=body.display_name,
            email=body.email,
            password=body.password,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    # Identical non-enumerating response whether created or duplicate email suppressed.
    return MessageResponse(
        status="accepted",
        message=(
            "If this email address is eligible for registration, a verification link "
            "has been sent. Please verify your email before signing in."
        ),
    )


@router.post("/auth/verify-email", response_model=MessageResponse)
def verify_email(
    body: VerifyEmailRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(15, 60)),
    db: Session = Depends(get_pg_session),
) -> MessageResponse:
    ctx = _build_request_context(request)
    try:
        verify_email_with_token(db, raw_token=body.token, ctx=ctx)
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
    ctx = _build_request_context(request)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check(
            f"resend_email:{normalized_email}",
            max_requests=4,
            window_seconds=300,
        )
        resend_verification_email(
            db,
            email=normalized_email,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="accepted",
        message=(
            "If an unverified email/password account matches that address, "
            "a new verification email has been sent."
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
    ctx = _build_request_context(request, device_info=body.device_info)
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
    ctx = _build_request_context(request)
    try:
        normalized_email = normalize_and_validate_email(body.email)
        limiter.check(
            f"forgot_email:{normalized_email}",
            max_requests=4,
            window_seconds=300,
        )
        request_password_reset(
            db,
            email=normalized_email,
            settings=settings,
            email_provider=email_provider,
            ctx=ctx,
        )
    except Exception as exc:
        _raise_service_http_error(exc)

    return MessageResponse(
        status="accepted",
        message=(
            "If an eligible email/password account matches that address, "
            "a password reset link has been sent."
        ),
    )


@router.post("/auth/reset-password", response_model=MessageResponse)
def reset_password(
    body: ResetPasswordRequest,
    request: Request,
    _: None = Depends(_route_rate_limit(10, 300)),
    db: Session = Depends(get_pg_session),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    ctx = _build_request_context(request)
    try:
        reset_password_with_token(
            db,
            raw_token=body.token,
            new_password=body.new_password,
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
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> MessageResponse:
    user, current_session = principal
    ctx = _build_request_context(request)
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


_SAFE_TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{16,256}$")


def _render_controlled_action_page(
    *,
    title: str,
    heading: str,
    body_html: str,
    status_code: int = 200,
) -> HTMLResponse:
    safe_title = html.escape(title, quote=True)
    safe_heading = html.escape(heading, quote=True)
    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta name="referrer" content="no-referrer" />
  <title>{safe_title}</title>
  <style>
    body {{ margin:0; padding:24px; background:#FBF7EF; color:#14243B; font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif; }}
    .card {{ max-width:460px; margin:24px auto; background:#FFFFFF; border:1px solid #E5D9C3; border-radius:14px; overflow:hidden; box-shadow:0 8px 24px rgba(20,36,59,0.08); }}
    .head {{ background:#14243B; color:#FBF7EF; padding:18px 24px; }}
    .brand {{ font-size:18px; font-weight:800; }}
    .sub {{ font-size:12px; color:#E7C78C; margin-top:2px; }}
    .body {{ padding:24px; line-height:1.55; font-size:15px; }}
    h1 {{ font-size:20px; margin:0 0 12px 0; }}
    .btn {{ display:inline-block; width:100%; box-sizing:border-box; text-align:center; padding:12px 18px; border-radius:8px; background:#14243B; color:#FFFFFF; text-decoration:none; font-weight:600; font-size:14px; border:none; cursor:pointer; margin-top:10px; }}
    .btn-gold {{ background:#C5964C; color:#14243B; }}
    .btn-outline {{ background:transparent; color:#14243B; border:1px solid #E5D9C3; }}
    label {{ display:block; font-size:13px; font-weight:600; margin-top:12px; margin-bottom:4px; }}
    input[type=password] {{ width:100%; box-sizing:border-box; padding:10px 12px; border:1px solid #D7C8AE; border-radius:8px; font-size:14px; }}
    .note {{ font-size:13px; color:#5B6779; margin-top:12px; }}
    .err {{ color:#9F2D2D; font-weight:600; }}
    .ok {{ color:#1B6E3A; font-weight:600; }}
  </style>
</head>
<body>
  <div class="card">
    <div class="head">
      <div class="brand">Nyaya Mitra</div>
      <div class="sub">Account Security</div>
    </div>
    <div class="body">
      <h1>{safe_heading}</h1>
      {body_html}
    </div>
  </div>
</body>
</html>"""
    return HTMLResponse(
        content=doc,
        status_code=status_code,
        headers={
            "Cache-Control": "no-store",
            "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff",
            "X-Frame-Options": "DENY",
            "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; form-action 'self';",
        },
    )


@router.get("/auth/action", response_class=HTMLResponse, include_in_schema=False)
def email_action_landing_page(
    action: str = Query(..., pattern="^(verify-email|reset-password)$"),
    token: str = Query(..., min_length=16, max_length=256),
) -> HTMLResponse:
    """Controlled landing page for email verification & password-reset links (no arbitrary redirects)."""
    if not _SAFE_TOKEN_RE.fullmatch(token):
        return _render_controlled_action_page(
            title="Invalid Link - Nyaya Mitra",
            heading="Invalid link",
            body_html='<p class="err">This security link is malformed or incomplete.</p>',
            status_code=400,
        )

    app_deep_link = html.escape(
        f"nyayamitra://auth?{urlencode({'action': action, 'token': token})}",
        quote=True,
    )
    safe_token = html.escape(token, quote=True)

    if action == "verify-email":
        return _render_controlled_action_page(
            title="Verify Email - Nyaya Mitra",
            heading="Verify your email address",
            body_html=(
                "<p>Confirm below to activate your Nyaya Mitra account, or open the link directly in the mobile app.</p>"
                '<form method="post" action="/api/v1/auth/verify-email-form">'
                f'<input type="hidden" name="token" value="{safe_token}" />'
                '<button class="btn" type="submit">Confirm Email Verification</button>'
                "</form>"
                f'<a class="btn btn-outline" href="{app_deep_link}">Open in Nyaya Mitra App</a>'
                '<p class="note">Single-use token links expire after 24 hours.</p>'
            ),
        )

    return _render_controlled_action_page(
        title="Reset Password - Nyaya Mitra",
        heading="Reset your password",
        body_html=(
            "<p>Choose a new password (minimum 12 characters) or open this reset request inside the Nyaya Mitra mobile app.</p>"
            '<form method="post" action="/api/v1/auth/reset-password-form">'
            f'<input type="hidden" name="token" value="{safe_token}" />'
            '<label for="pw1">New Password</label>'
            '<input id="pw1" type="password" name="new_password" minlength="12" maxlength="256" required />'
            '<label for="pw2">Confirm New Password</label>'
            '<input id="pw2" type="password" name="confirm_password" minlength="12" maxlength="256" required />'
            '<button class="btn btn-gold" type="submit">Reset Password</button>'
            "</form>"
            f'<a class="btn btn-outline" href="{app_deep_link}">Open in Nyaya Mitra App</a>'
            '<p class="note">Reset links expire after 60 minutes and can be used once.</p>'
        ),
    )


async def _read_urlencoded_form(request: Request) -> dict[str, str]:
    raw_body = await request.body()
    if len(raw_body) > 8192:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Submitted form payload is too large.",
        )
    parsed = parse_qs(raw_body.decode("utf-8", errors="strict"), keep_blank_values=True)
    return {k: (v[0] if v else "") for k, v in parsed.items()}


@router.post("/auth/verify-email-form", response_class=HTMLResponse, include_in_schema=False)
async def verify_email_form_submit(
    request: Request,
    _: None = Depends(_route_rate_limit(15, 60)),
    db: Session = Depends(get_pg_session),
) -> HTMLResponse:
    form = await _read_urlencoded_form(request)
    token = form.get("token", "").strip()
    if not _SAFE_TOKEN_RE.fullmatch(token):
        return _render_controlled_action_page(
            title="Verification Failed - Nyaya Mitra",
            heading="Verification failed",
            body_html='<p class="err">This verification link is invalid.</p>',
            status_code=400,
        )
    ctx = _build_request_context(request)
    try:
        verify_email_with_token(db, raw_token=token, ctx=ctx)
    except AccountServiceError as exc:
        return _render_controlled_action_page(
            title="Verification Failed - Nyaya Mitra",
            heading="Unable to verify email",
            body_html=f'<p class="err">{html.escape(str(exc), quote=True)}</p>',
            status_code=exc.status_code,
        )
    return _render_controlled_action_page(
        title="Email Verified - Nyaya Mitra",
        heading="Email verified",
        body_html='<p class="ok">Your Nyaya Mitra email address is now verified. Return to the app and sign in.</p>',
    )


@router.post("/auth/reset-password-form", response_class=HTMLResponse, include_in_schema=False)
async def reset_password_form_submit(
    request: Request,
    _: None = Depends(_route_rate_limit(10, 300)),
    db: Session = Depends(get_pg_session),
    email_provider: EmailProvider = Depends(get_email_provider_dependency),
) -> HTMLResponse:
    form = await _read_urlencoded_form(request)
    token = form.get("token", "").strip()
    new_password = form.get("new_password", "")
    confirm_password = form.get("confirm_password", "")
    if not _SAFE_TOKEN_RE.fullmatch(token):
        return _render_controlled_action_page(
            title="Reset Failed - Nyaya Mitra",
            heading="Reset failed",
            body_html='<p class="err">This password reset link is invalid.</p>',
            status_code=400,
        )
    if not new_password or new_password != confirm_password:
        return _render_controlled_action_page(
            title="Reset Failed - Nyaya Mitra",
            heading="Passwords do not match",
            body_html='<p class="err">Please return to the previous page and enter matching passwords.</p>',
            status_code=400,
        )
    ctx = _build_request_context(request)
    try:
        reset_password_with_token(
            db,
            raw_token=token,
            new_password=new_password,
            email_provider=email_provider,
            ctx=ctx,
        )
    except AccountServiceError as exc:
        return _render_controlled_action_page(
            title="Reset Failed - Nyaya Mitra",
            heading="Unable to reset password",
            body_html=f'<p class="err">{html.escape(str(exc), quote=True)}</p>',
            status_code=exc.status_code,
        )
    return _render_controlled_action_page(
        title="Password Reset - Nyaya Mitra",
        heading="Password updated",
        body_html='<p class="ok">Your password has been reset and existing sessions were signed out. You can now sign in with your new password.</p>',
    )


@router.post("/auth/refresh", response_model=AuthSessionResponse)
def refresh_tokens(
    body: RefreshTokenRequest,
    request: Request,
    _: None = Depends(_enforce_auth_rate_limit),
    db: Session = Depends(get_pg_session),
    settings: AuthSettings = Depends(get_auth_settings),
) -> AuthSessionResponse:
    ctx = _build_request_context(request, device_info=body.device_info)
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
) -> MessageResponse:
    user, session_row = principal
    ctx = _build_request_context(request)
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
) -> MessageResponse:
    user, _ = principal
    ctx = _build_request_context(request)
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
) -> UserProfileResponse:
    user, _ = principal
    ctx = _build_request_context(request)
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
) -> MessageResponse:
    user, _ = principal
    ctx = _build_request_context(request)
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
    ctx = _build_request_context(request)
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
