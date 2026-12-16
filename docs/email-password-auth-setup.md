# Nyaya Mitra — Email/Password & 6-Digit OTP Authentication Guide

This guide documents the email/password and 6-digit OTP authentication extension of Nyaya Mitra's PostgreSQL account system (`backend/app/db/account_models.py`, `backend/app/services/account_service.py`, `backend/app/routes/api_v1_routes.py`, `backend/app/core/password_hashing.py`, `backend/app/services/email_service.py`, `backend/app/services/email_templates.py`).

## 1. Transactional Email Provider (Brevo Default / Resend Adapter)

Nyaya Mitra uses a provider abstraction (`EmailProvider` in `backend/app/services/email_service.py`) defaulting to **Brevo Transactional Email API** (`POST https://api.brevo.com/v3/smtp/email` authenticated via `api-key`), with an optional **Resend** (`https://api.resend.com/emails`) adapter wired via `create_email_provider()`.

### Required Brevo Setup Before Real Email Delivery
1. Configure a valid Brevo transactional API key in `backend/.env` as `BREVO_API_KEY` (never commit it to Git and never expose it to Flutter).
2. Configure a verified sender email as `EMAIL_FROM_ADDRESS` and set `EMAIL_FROM_NAME=Nyaya Mitra`.
   - Gmail single-sender addresses work for testing, whereas arbitrary public user scale and optimal inbox placement require authenticating a dedicated sending domain (SPF/DKIM/DMARC) with your provider.

## 2. Environment Variables (`backend/.env`)

| Variable | Staging Example | Production Requirement |
|---|---|---|
| `EMAIL_PROVIDER` | `brevo` | `brevo` (or configured provider adapter) |
| `BREVO_API_KEY` | `xkeysib-...` | Production Brevo API key (secret, outside Git) |
| `EMAIL_FROM_ADDRESS` | `<verified-sender-email>` | Address on verified production sender domain |
| `EMAIL_FROM_NAME` | `Nyaya Mitra` | `Nyaya Mitra` |
| `EMAIL_API_KEY` | *(optional for Resend)* | Required only when `EMAIL_PROVIDER=resend` |
| `OTP_EXPIRE_MINUTES` | `5` | `5` (single-use 6-digit OTP lifetime) |
| `OTP_MAX_ATTEMPTS` | `5` | `5` |
| `OTP_RESEND_COOLDOWN_SECONDS` | `60` | `60` |
| `PASSWORD_RESET_SESSION_EXPIRE_MINUTES` | `10` | `10` |

Authentication flows use **6-digit OTPs delivered by email** rather than clickable links or `nyayamitra://` deep links. No plaintext OTPs or tokens are logged.

## 3. Database Schema & Migrations

Alembic migrations on PostgreSQL (`backend/alembic/versions/`):
- `0001_account_system_initial` — `nm_account_id_seq` (`NM000300`+), `users`, `auth_identities`, `user_sessions`, `user_credentials`, `user_preferences`, `security_events`, `account_deletion_requests`.
- `0002_email_password_auth` — adds `user_credentials.password_changed_at` and initial token tables.
- `0003_email_verified_at` — adds `users.email_verified_at` timestamp (backfilled cleanly for verified Google accounts).
- `0004_email_otp_auth` — introduces `email_otp_challenges` (per-purpose `verify_email` / `reset_password`, HMAC/SHA-256 hashed 6-digit OTP, 5-minute expiry, attempt counters, resend cooldowns, atomic invalidation of prior challenges, and verified reset session token hashes). **Note:** apply `alembic upgrade head` only with explicit deployment approval.

SQLite (`backend/data/nyaya_mitra.db`) remains separate and unchanged for BNS/BNSS/BSA statutory content. Local bookmarks and reading history remain device-only.

## 4. API Endpoints (`/api/v1`)

| Endpoint | Purpose | Security & OTP Rules |
|---|---|---|
| `POST /api/v1/auth/register` | Create unverified email/password account (`display_name`, `email`, `password`) | Min 12 chars (passphrases allowed), Argon2id hash, `NM` sequence ID, sends 6-digit OTP via Brevo, rolls back on email delivery error |
| `POST /api/v1/auth/verify-email` | Verify email with `{ email, otp }` | 6-digit OTP lookup `FOR UPDATE`, 5-minute expiry, max 5 failed attempts, single-use, sets `email_verified=true` & `email_verified_at` |
| `POST /api/v1/auth/resend-verification` | Re-issue 5-minute verification OTP (`email`) | Rate-limited (IP + email), 60-second cooldown, invalidates prior unconsumed OTPs, non-enumerating `202 Accepted` |
| `POST /api/v1/auth/login` | Sign in with `email`, `password`, optional `device_info` | Argon2id verify + dummy-hash timing equalization, rejects unverified/suspended/deleted (`403`/`401`), failed-attempt lockout, issues RS256 access + 30d rotating refresh tokens |
| `POST /api/v1/auth/forgot-password` | Request 6-digit password-reset OTP (`email`) | Rate-limited, 60-second cooldown, sends reset OTP only for active verified password accounts, non-enumerating `202 Accepted` |
| `POST /api/v1/auth/verify-reset-otp` | Verify reset OTP (`{ email, otp }`) | Validates 6-digit OTP atomically (5-minute expiry, max 5 attempts) and returns a short-lived `reset_token` |
| `POST /api/v1/auth/reset-password` | Complete reset (`{ reset_token, new_password }`) | Single-use `reset_token` (10-minute lifetime), Argon2id update, invalidates prior reset state, revokes all active sessions, sends confirmation email |
| `POST /api/v1/auth/change-password` | Update password while signed in (`current_password`, `new_password`) | Requires valid Bearer session; rejects Google-only accounts cleanly (`400`); revokes other sessions while keeping current session active; sends confirmation email |
| `DELETE /api/v1/users/me` | Delete account (`confirmation="DELETE MY ACCOUNT"` + `google_id_token` or `password`) | Reauthenticates Google accounts via ID token and password accounts via current password; purges `user_credentials` & OTP/session rows and anonymizes `users` |

## 5. Testing Commands

- **Backend tests** (run inside isolated non-public PostgreSQL schema `test_nyaya_mitra` using `ENVIRONMENT=staging`):
  ```powershell
  c:\Users\ashis\Desktop\nyaya-mitra\.venv\Scripts\python.exe -m pytest backend/tests -v
  ```
- **Frontend tests & analysis**:
  ```powershell
  Set-Location frontend
  dart format lib test
  flutter analyze
  flutter test --reporter compact
  ```
