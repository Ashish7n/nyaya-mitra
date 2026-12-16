"""Pydantic request/response schemas for Nyaya Mitra `/api/v1` endpoints."""

import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.account_models import AuthIdentity, User, UserCredential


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

    email: str = Field(min_length=3, max_length=255)
    otp: str = Field(min_length=1, max_length=16)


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


class VerifyResetOtpRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=255)
    otp: str = Field(min_length=1, max_length=16)


class VerifyResetOtpResponse(BaseModel):
    status: str = "success"
    message: str
    reset_token: str


class ResetPasswordRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    reset_token: str = Field(min_length=16, max_length=256)
    new_password: str = Field(min_length=1, max_length=256)
    email: str | None = Field(default=None, min_length=3, max_length=255)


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

