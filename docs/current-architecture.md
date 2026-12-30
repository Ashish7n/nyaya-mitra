# Nyaya Mitra --- Current Architecture

## Overview

Nyaya Mitra is structured within a single Git repository containing:
- **Flutter frontend** (`frontend/`): Legal reading interface for BNS, BNSS, and BSA with bundled offline legal data, local bookmarks/history, Google Sign-In, and email/password + 6-digit OTP authentication.
- **FastAPI backend** (`backend/`): Statutory SQLite API endpoints (`/chapters`, `/sections`) and PostgreSQL account/authentication API (`/api/v1`), backed by Supabase PostgreSQL + Brevo transactional email.
- **Canonical datasets & SQLite databases** (`backend/data/`): Active `nyaya_mitra.db`, explicitly retained original `lexindia.db`, and canonical source data under `backend/data/laws/`.

## Project Structure

```text
nyaya-mitra/
├── backend/
│   ├── main.py                         # FastAPI entry point (`uvicorn main:app`)
│   ├── app/
│   │   ├── core/                       # auth_config, google_oauth, jwt_tokens, password_hashing
│   │   ├── db/                         # database (SQLite), pg_database, account_models
│   │   ├── routes/                     # chapter_routes, section_routes, api_v1_routes
│   │   └── services/                   # account_service, email_service, email_templates
│   ├── scripts/
│   │   └── export_offline_dataset.py   # Offline SQLite -> Flutter dataset exporter
│   ├── alembic/                        # PostgreSQL migrations (0001..0005)
│   ├── data/
│   │   ├── lexindia.db                 # Retained original historical SQLite database
│   │   ├── nyaya_mitra.db              # Active statutory SQLite database (BNS/BNSS/BSA)
│   │   └── laws/{bns,bnss,bsa}/        # Canonical source PDFs, JSONs, and backups
│   ├── tests/                          # Backend pytest suites (disposable local PostgreSQL)
│   ├── alembic.ini
│   ├── requirements.txt
│   └── .env.example
└── frontend/
    ├── assets/data/legal_data.json.gz  # Bundled compressed statutory dataset
    ├── lib/
    │   ├── core/                       # Config, network, security, storage, theme, utils
    │   ├── navigation/                 # MainNavigation 4-tab shell
    │   ├── shared/widgets/             # Shared editorial & motion UI components
    │   └── features/                   # account, bookmarks, browse, history, home, sections, settings
    └── test/                           # Flutter unit & widget tests
```

## Backend

- `backend/main.py` creates `FastAPI(title="Nyaya Mitra API")`, configures CORS via `ALLOWED_ORIGINS` (from `backend/app/core/auth_config.py`), exposes `GET /`, and registers `chapter_routes`, `section_routes`, and `api_v1_routes` from `backend/app/routes/`.
- Development command from `backend/`: `python -m uvicorn main:app --reload` (or `--host 0.0.0.0 --port 8000` for device testing).
- Statutory legal data uses `backend/data/nyaya_mitra.db` (`backend/app/db/database.py`); account, credential, OTP, and session state uses PostgreSQL (`backend/app/db/pg_database.py` + `backend/app/db/account_models.py`).

## Offline Statutory Dataset

`backend/scripts/export_offline_dataset.py` exports verified BNS, BNSS, and BSA chapters and sections from `backend/data/nyaya_mitra.db` into `frontend/assets/data/legal_data.json.gz`. Local bookmarks and reading history stay strictly device-local via `LocalStorageService` (`shared_preferences`), while auth tokens are persisted via `TokenStorage` (`flutter_secure_storage`).

## Frontend Architecture

- `AppConfig` (`frontend/lib/core/config/app_config.dart`): resolves `API_BASE_URL` via `--dart-define` with local/emulator defaults and production HTTPS validation.
- Controllers (`frontend/lib/features/`): `AccountController`, `BookmarkController`, `HistoryController`, `LanguageController`, and `ThemeController`.
- Primary screens: `WelcomeScreen` (guest or sign-in startup gate), `HomeScreen`, `ExploreLawsScreen`, `SavedScreen`, `SectionDetailScreen`, `HistoryScreen`, `SettingsScreen`, `AboutScreen`, and `features/account/screens/*` (Google/Email login, registration, 6-digit OTP verification, OTP password reset, profile, active sessions, password change, deletion).
