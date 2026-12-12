"""FastAPI `/api/v1` routes for Nyaya Mitra Google Sign-In, RS256 tokens, sessions, and accounts."""

from __future__ import annotations

import logging
import threading
import time
import uuid
from collections import defaultdict, deque
from datetime import datetime, timezone
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from account_models import User, UserSession
from account_service import (
    AccountServiceError,
    RequestContext,
    authenticate_with_google,
    delete_user_account_with_reauth,
    list_active_sessions,
    logout_all_sessions,
    logout_current_session,
    refresh_user_session,
    revoke_user_session,
    update_user_profile,
)
from auth_config import AuthConfigurationError, AuthSettings, get_auth_settings
from google_oauth import VerifyTokenFn
from jwt_tokens import TokenValidationError, decode_access_token
from pg_database import get_pg_session

logger = logging.getLogger("nyaya_mitra.api_v1")

router = APIRouter(prefix="/api/v1", tags=["Accounts & Auth"])

_bearer_scheme = HTTPBearer(auto_error=False)


class AuthRateLimiter:
    """Thread-safe sliding-window rate limiter keyed by client IP and route bucket."""

    def __init__(self, *, max_requests: int = 30, window_seconds: int = 60) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def check(self, key: str) -> None:
        now = time.monotonic()
        cutoff = now - self.window_seconds
        with self._lock:
            bucket = self._hits[key]
            while bucket and bucket[0] <= cutoff:
                bucket.popleft()
            if len(bucket) >= self.max_requests:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many authentication requests. Please wait and try again.",
                )
            bucket.append(now)

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()


auth_rate_limiter = AuthRateLimiter(max_requests=30, window_seconds=60)


def get_google_verifier_dependency() -> VerifyTokenFn | None:
    """Dependency hook allowing test overrides while defaulting to Google's real verifier."""
    return None


def get_rate_limiter() -> AuthRateLimiter:
    return auth_rate_limiter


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
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    ip = forwarded or (request.client.host if request.client else "unknown")
    limiter.check(f"{request.url.path}:{ip}")


# ---------------------------------------------------------------------------
# Request & Response Schemas
# ---------------------------------------------------------------------------


class GoogleSignInRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_token: str = Field(min_length=10, max_length=8192)
    device_info: str | None = Field(default=None, max_length=255)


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

    google_id_token: str = Field(min_length=10, max_length=8192)
    confirmation: str = Field(min_length=1, max_length=64)
    reason: str | None = Field(default=None, max_length=255)


class UserProfileResponse(BaseModel):
    public_user_id: str
    display_name: str
    email: str
    email_verified: bool
    preferred_language: str
    account_status: str
    is_testing_account: bool
    role: str
    created_at: datetime
    last_login_at: datetime | None = None

    @classmethod
    def from_user(cls, user: User) -> "UserProfileResponse":
        return cls(
            public_user_id=user.public_user_id,
            display_name=user.display_name,
            email=user.email,
            email_verified=user.email_verified,
            preferred_language=user.preferred_language,
            account_status=user.account_status,
            is_testing_account=user.is_testing_account,
            role=user.role,
            created_at=user.created_at,
            last_login_at=user.last_login_at,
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
    if isinstance(exc, AuthConfigurationError):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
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
        user=UserProfileResponse.from_user(bundle.user),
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
        user=UserProfileResponse.from_user(bundle.user),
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
) -> UserProfileResponse:
    user, _ = principal
    return UserProfileResponse.from_user(user)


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
    return UserProfileResponse.from_user(updated)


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
