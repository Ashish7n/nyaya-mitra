# Nyaya Mitra --- API Contract

## Conventions

- Base URL is configured via `--dart-define=API_BASE_URL=<url>` (`frontend/lib/core/config/app_config.dart`).
- Statutory content endpoints (`/chapters`, `/sections`) read from SQLite (`backend/data/nyaya_mitra.db`) and are publicly accessible to both guests and registered users.
- Account and authentication endpoints (`/api/v1/*`) use PostgreSQL (`public` schema) and RS256 Bearer JWTs (`Authorization: Bearer <access_token>`).

## Health

### `GET /`
Basic backend status.
```json
{"message":"Nyaya Mitra backend is running","status":"success"}
```
Expected status: `200`.

---

## Statutory Legal Content (SQLite)

All chapter and section endpoints accept query parameter `act`:
- `act` (`string`, default `"bns"`): `"bns"` (Bharatiya Nyaya Sanhita), `"bnss"` (Bharatiya Nagarik Suraksha Sanhita), or `"bsa"` (Bharatiya Sakshya Adhiniyam). Unsupported act values return `400`.

### `GET /chapters/`
List all chapters for the specified `act`.
- Query: `act` (default `"bns"`).
- Response (`200`): `act`, `total`, `chapters[]`.

### `GET /chapters/{chapter_number}`
Retrieve metadata and contained sections for a specific chapter (supports numeric or alphanumeric chapter identifiers).
- Query: `act` (default `"bns"`).
- Responses: `200`, `400` (unsupported `act`), `404` (missing chapter).

### `GET /sections/`
List or search sections for the specified `act`.

| Query parameter | Type | Default | Rules |
| --- | --- | --- | --- |
| `act` | string | `"bns"` | `"bns"`, `"bnss"`, or `"bsa"` |
| `page` | integer | `1` | Minimum `1` |
| `page_size` | integer | `20` | `1`–`100` |
| `search` | string | omitted | Numeric query prioritizes exact section match; text query searches headings and text |

Response keys (`200`): `total`, `page`, `page_size`, `total_pages`, `sections`.
Validation errors: `page < 1`, `page_size < 1`, or `page_size > 100` return `422`.

### `GET /sections/{section_number}`
Return the full section record for `section_number` (supports alphanumeric identifiers such as `103` or `12A`) and `act`.
- Query: `act` (default `"bns"`).
- Responses: `200`, `400` (unsupported `act`), `404` (missing section).

### `GET /sections/{section_number}/language/{language}`
Return section content in `"en"` or `"te"`.
- Query: `act` (default `"bns"`).
- Responses: `200` (includes `section_number`, `language`, `heading`, `text`, and `translation_status` for Telugu), `400` (unsupported `language` or `act`), `404` (missing section).

### `GET /sections/translation/progress`
Return translation counts for the specified `act`.
- Query: `act` (default `"bns"`).
- Response (`200`): `total_sections`, `translated_sections`, `remaining_sections` (for BNS: `358`, `315`, `43`; BNSS: `531` total; BSA: `170` total).

---

## Account & Authentication (`/api/v1/*`, PostgreSQL)

All `/api/v1/auth/*` endpoints enforce PostgreSQL-backed rate limiting (`auth_rate_limits`), returning `429` when limits or OTP resend cooldowns are exceeded.

### Authentication Endpoints (`/api/v1/auth/*`)

| Method & Path | Purpose | Request / Auth | Success / Key Statuses |
| --- | --- | --- | --- |
| `POST /api/v1/auth/google` | Google Sign-In (ID token verification) | JSON `{id_token, device_info?}` | `200` (`AuthSessionResponse`), `401`, `403`, `503` |
| `POST /api/v1/auth/register` | Email/password registration + 6-digit OTP | JSON `{display_name, email, password}` | `202` (`MessageResponse`, non-enumerating), `422`, `503` |
| `POST /api/v1/auth/verify-email` | Verify 6-digit email OTP | JSON `{email, otp}` | `200` (`MessageResponse`), `400`, `429` |
| `POST /api/v1/auth/resend-verification` | Resend 6-digit email verification OTP | JSON `{email}` | `202` (`MessageResponse`, 60s cooldown), `429`, `503` |
| `POST /api/v1/auth/login` | Email/password login | JSON `{email, password, device_info?}` | `200` (`AuthSessionResponse`), `401`, `403`, `429` |
| `POST /api/v1/auth/forgot-password` | Request 6-digit password-reset OTP | JSON `{email}` | `202` (`MessageResponse`, non-enumerating), `429`, `503` |
| `POST /api/v1/auth/verify-reset-otp` | Verify reset OTP & issue single-use reset token | JSON `{email, otp}` | `200` (`VerifyResetOtpResponse`), `400`, `429` |
| `POST /api/v1/auth/reset-password` | Set new password using reset token & revoke sessions | JSON `{email, reset_token, new_password}` | `200` (`MessageResponse`), `400`, `422` |
| `POST /api/v1/auth/change-password` | Change password for authenticated email user | Bearer JWT + `{current_password, new_password}` | `200` (`MessageResponse`), `400`, `401`, `422` |
| `POST /api/v1/auth/refresh` | Rotate refresh token & issue new access token | JSON `{refresh_token}` | `200` (`AuthSessionResponse`), `401`, `403` |
| `POST /api/v1/auth/logout` | Revoke current session | Bearer JWT | `200` (`MessageResponse`), `401` |
| `POST /api/v1/auth/logout-all` | Revoke all active sessions for current user | Bearer JWT | `200` (`MessageResponse`), `401` |

### User Profile & Session Endpoints (`/api/v1/users/*`)

| Method & Path | Purpose | Auth | Success / Key Statuses |
| --- | --- | --- | --- |
| `GET /api/v1/users/me` | Fetch current user profile (`NM000300+` `public_user_id`, read-only email, display name, preferred language) | Bearer JWT | `200` (`UserProfileResponse`), `401`, `403` |
| `PATCH /api/v1/users/me` | Update mutable profile fields (`display_name`, `preferred_language`) | Bearer JWT | `200` (`UserProfileResponse`), `401`, `403`, `422` |
| `GET /api/v1/users/me/sessions` | List active sessions for current user | Bearer JWT | `200` (`SessionsListResponse`), `401` |
| `DELETE /api/v1/users/me/sessions/{session_id}` | Revoke a specific session | Bearer JWT | `200` (`MessageResponse`), `401`, `404` |
| `DELETE /api/v1/users/me` | Permanently delete account after fresh reauthentication | Bearer JWT + `{confirmation, reason?, google_id_token?, password?}` | `200` (`DeleteAccountResponse`), `400`, `401`, `403` |

## Local-Only Client Features
Bookmarks and reading history are stored strictly on-device (`shared_preferences`) and are never synchronized to the backend.
