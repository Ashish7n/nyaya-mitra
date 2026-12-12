"""Argon2id password hashing and single-use verification/reset token helpers."""

from __future__ import annotations

import hashlib
import secrets

from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

MIN_PASSWORD_LENGTH = 12
MAX_PASSWORD_LENGTH = 256

# OWASP-aligned Argon2id parameters using maintained argon2-cffi.
_PASSWORD_HASHER = PasswordHasher(
    time_cost=3,
    memory_cost=65536,
    parallelism=4,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)

# Precomputed once at import time to equalize login timing on nonexistent users.
_DUMMY_ARGON2_HASH = _PASSWORD_HASHER.hash(
    "nyaya-mitra-constant-time-dummy-passphrase-2026"
)


class PasswordPolicyError(ValueError):
    """Raised when a candidate password violates length or encoding requirements."""


def validate_new_password(raw_password: str) -> str:
    """Validate password length (12..256 chars) without imposing composition rules.

    Passphrases including spaces are supported intact without trimming characters.
    """
    if not isinstance(raw_password, str):
        raise PasswordPolicyError("Password must be a string.")
    if "\x00" in raw_password:
        raise PasswordPolicyError("Password contains invalid null characters.")
    if len(raw_password) < MIN_PASSWORD_LENGTH:
        raise PasswordPolicyError(
            f"Password must be at least {MIN_PASSWORD_LENGTH} characters long."
        )
    if len(raw_password) > MAX_PASSWORD_LENGTH:
        raise PasswordPolicyError(
            f"Password must be {MAX_PASSWORD_LENGTH} characters or fewer."
        )
    if not raw_password.strip():
        raise PasswordPolicyError("Password cannot consist solely of whitespace.")
    return raw_password


def hash_password(raw_password: str) -> str:
    """Validate and hash a password using Argon2id."""
    validated = validate_new_password(raw_password)
    return _PASSWORD_HASHER.hash(validated)


def verify_password(raw_password: str, stored_hash: str) -> bool:
    """Verify a candidate password against an Argon2id hash without raising."""
    if not isinstance(raw_password, str) or not raw_password or not stored_hash:
        return False
    if "\x00" in raw_password or len(raw_password) > MAX_PASSWORD_LENGTH:
        return False
    try:
        return bool(_PASSWORD_HASHER.verify(stored_hash, raw_password))
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def needs_password_rehash(stored_hash: str) -> bool:
    """Return True if stored Argon2id parameters should be upgraded."""
    if not stored_hash:
        return False
    try:
        return bool(_PASSWORD_HASHER.check_needs_rehash(stored_hash))
    except InvalidHashError:
        return True


def verify_dummy_password(raw_password: str) -> None:
    """Run constant-cost Argon2id verification when an account does not exist."""
    verify_password(raw_password, _DUMMY_ARGON2_HASH)


def generate_one_time_token() -> str:
    """Generate a single-use URL-safe token with 256 bits of CSPRNG entropy."""
    return secrets.token_urlsafe(32)


def hash_one_time_token(raw_token: str) -> str:
    """Deterministically hash a raw verification or password-reset token with SHA-256."""
    clean = (raw_token or "").strip()
    if not clean:
        raise ValueError("Token cannot be empty.")
    return hashlib.sha256(clean.encode("utf-8")).hexdigest()
