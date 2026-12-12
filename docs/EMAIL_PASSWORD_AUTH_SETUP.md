# Nyaya Mitra — Email/Password Authentication & Delivery Guide

This guide documents the email/password extension of Nyaya Mitra's PostgreSQL account system (`backend/account_models.py`, `backend/account_service.py`, `backend/api_v1_routes.py`, `backend/password_hashing.py`, `backend/email_service.py`, `backend/email_templates.py`).

## 1. Email Provider Account & Sender-Domain Verification

Nyaya Mitra uses a provider abstraction (`EmailProvider` in `backend/email_service.py`) with **Resend** (`https://api.resend.com/emails`) as the initial provider. Swapping providers later only requires adding a new class implementing `send_email(EmailMessage)` and wiring it in `create_email_provider()`.

### Required Resend Setup Before Real Email Delivery
1. Create a Resend account and generate a restricted **Sending access** API key for `EMAIL_API_KEY` (never commit it to Git and never expose it to Flutter).
2. Add and verify your sending domain in Resend (DNS SPF, DKIM, and optional DMARC records).
   - Do **not** assume an unverified custom domain works in production or to arbitrary recipients.
   - Resend restricts test/onboarding senders (e.g. `onboarding@resend.dev`) exclusively to the Resend account owner's own verified email. For staging with multiple testers or production users, set `EMAIL_FROM_ADDRESS` to an address on your verified Resend domain (e.g. `security@mail.nyayamitra.in`).

## 2. Environment Variables (`backend/.env`)

| Variable | Staging Example | Production Requirement |
|---|---|---|
| `EMAIL_PROVIDER` | `resend` | `resend` (or configured provider adapter) |
| `EMAIL_API_KEY` | `re_...` | Separate production Resend API key (secret) |
| `EMAIL_FROM_ADDRESS` | `security@your-verified-domain.example` | Address on verified production sender domain |
| `EMAIL_FROM_NAME` | `Nyaya Mitra` | `Nyaya Mitra` |
| `FRONTEND_APP_URL` | `http://localhost:7357` or `http://127.0.0.1:8000/api/v1/auth/action` | Explicit `https://...` origin (no HTTP, no localhost/private IPs, no query/redirect params) |
| `EMAIL_VERIFICATION_EXPIRE_HOURS` | `24` | `24` |
| `PASSWORD_RESET_EXPIRE_MINUTES` | `60` | `60` |

## 3. Environment Configurations & Verification Links

Verification and password-reset URLs are constructed exclusively from `FRONTEND_APP_URL` with only `action` (`verify-email` or `reset-password`) and the raw 256-bit single-use `token`. Arbitrary redirect parameters, `access_token`, and `refresh_token` are never placed in email links.

- **Local Development / Chrome Web (`http://localhost:7357`)**:
  Set `FRONTEND_APP_URL=http://localhost:7357` and run `frontend/run-web.ps1`. Flutter Web detects `Uri.base` query parameters (`?action=verify-email&token=...` or `?action=reset-password&token=...`) automatically on startup.
- **Staging Without a Custom Domain (`GET /api/v1/auth/action`)**:
  Set `FRONTEND_APP_URL=http://127.0.0.1:8000/api/v1/auth/action` (or the staging FastAPI HTTPS URL ending in `/api/v1/auth/action`). FastAPI serves a CSP-hardened landing page that submits `POST` forms to the backend (preventing `GET` link-scanner auto-consumption) and includes an `Open in Nyaya Mitra App` button for the Android custom scheme `nyayamitra://auth`.
- **Production Setup Required**:
  - Provision HTTPS backend + HTTPS frontend/App Links domain.
  - Set `ENVIRONMENT=production` and `FRONTEND_APP_URL=https://app.your-domain.example`.
  - Host Digital Asset Links (`/.well-known/assetlinks.json`) with your release APK signing SHA-256 fingerprint if enabling Android HTTPS App Links alongside `nyayamitra://auth`.

## 4. Database Schema & Migrations

Applied Alembic migrations on PostgreSQL (`backend/alembic/versions/`):
- `0001_account_system_initial` — `nm_account_id_seq` (`NM000300`+), `users`, `auth_identities`, `user_sessions`, `user_credentials`, `user_preferences`, `security_events`, `account_deletion_requests`.
- `0002_email_password_auth` — adds `user_credentials.password_changed_at`, creates `email_verification_tokens` and `password_reset_tokens` (SHA-256 `token_hash` unique indexes, active-token indexes, `expires_at > created_at` constraints).
- `0003_email_verified_at` — adds `users.email_verified_at` timestamp (backfilled cleanly for existing verified Google accounts).

SQLite (`backend/data/nyaya_mitra.db`) remains untouched for BNS/BNSS/BSA statutory content. Local bookmarks and reading history remain device-only.

## 5. API Endpoints (`/api/v1`)

| Endpoint | Purpose | Security & Token Rules |
|---|---|---|
| `POST /api/v1/auth/register` | Create unverified email/password account (`display_name`, `email`, `password`) | Min 12 chars (passphrases allowed), Argon2id hash, `NM` sequence ID, non-enumerating `202 Accepted` on duplicates, rolls back on email delivery error |
| `POST /api/v1/auth/verify-email` | Verify email with single-use `token` | SHA-256 lookup `FOR UPDATE`, 24h expiry, one-time consumption, sets `email_verified=true` & `email_verified_at` |
| `POST /api/v1/auth/resend-verification` | Re-issue 24h verification email (`email`) | Rate-limited (IP + email), invalidates prior unconsumed tokens, non-enumerating `202 Accepted` |
| `POST /api/v1/auth/login` | Sign in with `email`, `password`, optional `device_info` | Argon2id verify + dummy-hash timing equalization, rejects unverified/suspended/deleted (`403`/`401`), failed-attempt lockout, issues same RS256 + 30d rotating refresh tokens |
| `POST /api/v1/auth/forgot-password` | Request 1-hour reset link (`email`) | Rate-limited, sends reset email only for active verified local-password accounts, non-enumerating `202 Accepted` |
| `POST /api/v1/auth/reset-password` | Reset password with `token`, `new_password` | One-time 1h token validation, Argon2id update, invalidates all reset tokens, revokes all active sessions, sends confirmation email, keeps `NM` ID & Google identity untouched |
| `POST /api/v1/auth/change-password` | Update password while signed in (`current_password`, `new_password`) | Requires valid Bearer session; rejects Google-only accounts cleanly (`400`, requires separate setup); revokes other sessions while keeping current session active; sends confirmation email |
| `DELETE /api/v1/users/me` | Delete account (`confirmation="DELETE MY ACCOUNT"` + `google_id_token` or `password`) | Reauthenticates Google accounts via ID token and password accounts via current password; purges `user_credentials` & token rows and anonymizes `users` |
| `GET /api/v1/auth/action` | Controlled staging landing page (`action`, `token`) | `Cache-Control: no-store`, strict CSP, links to `nyayamitra://auth` or form-POST endpoints; no open redirects |

## 6. Testing Instructions

- **Backend tests** (run inside isolated non-public PostgreSQL schema `test_nyaya_mitra` using `ENVIRONMENT=staging`):
  ```powershell
  c:\Users\ashis\Desktop\nyaya-mitra\.venv\Scripts\python.exe -m pytest backend/tests -v
  ```
- **Frontend tests & analysis**:
  ```powershell
  Set-Location frontend
  flutter analyze lib/app.dart lib/navigation/main_navigation.dart lib/features/account lib/features/settings test/unit/account_controller_test.dart test/widget/email_password_auth_ui_test.dart test/widget/account_ui_test.dart test/widget/settings_screen_test.dart
  flutter test --reporter compact test/unit test/widget/email_password_auth_ui_test.dart test/widget/account_ui_test.dart test/widget/settings_screen_test.dart
  ```
