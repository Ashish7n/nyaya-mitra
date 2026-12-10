# Nyaya Mitra --- Current Architecture

## Overview

Known components: Flutter frontend (actual files still need inspection),
FastAPI backend, SQLite database, and canonical legal datasets under
`backend/data/laws/` (earlier `extraction/`, `scripts/`, and `tests/`
directories were removed during backend simplification).

## Known project structure

``` text
nyaya-mitra/
├── .venv/
├── backend/
│   ├── .env (gitignored local config)
│   ├── .env.example
│   ├── .gitignore
│   ├── main.py
│   ├── database.py
│   ├── chapter_routes.py
│   ├── section_routes.py
│   ├── requirements.txt
│   └── data/
│       ├── lexindia.db
│       ├── nyaya_mitra.db
│       └── laws/
│           ├── bns/
│           ├── bnss/
│           └── bsa/
└── frontend/ (Flutter source; inspect before editing)
```

A `check_database.py` script was suggested but the user chose to skip
it; do not assume it exists or that an integrity audit was completed.

## Backend

`main.py` creates `FastAPI(title="Nyaya Mitra API")`, exposes `GET /`,
and includes the section router. The development command used from
`backend/` is `python -m uvicorn main:app --reload`.

`section_routes.py` provides paginated listing/search, full section
lookup, language-specific lookup, and translation progress. See
`04_API_CONTRACT.md`.

## Database layer

SQLite file: `backend/data/nyaya_mitra.db`. Known functions in
`database.py`: `get_connection()`, `create_tables()`,
`import_sections()`, `get_section()`, and `get_translation_progress()`.

## Translation pipeline

The former `backend/extraction/` engine and `backend/scripts/` utilities
(including `translate_law.py` and `audit_translated_sections.py`) were
removed during backend simplification; completed statutory and Telugu data are
stored in `backend/data/nyaya_mitra.db`. Canonical data artifacts remain under
`backend/data/laws/{bns,bnss,bsa}/` (`source.pdf`, `sections.json`,
`chapters.json`, and legacy/backup datasets).

Groq models were tried, but free-tier token quota was exhausted during
earlier translation work. The process was interrupted. Do not assume all
sections are translated or that another run will fit the same quota.

Translation status flags do not validate legal accuracy.

## Importer caution

The importer was adjusted to avoid overwriting existing Telugu fields
with incoming empty/non-Telugu values and to preserve status in common
cases. A later sync reported 0 inserted, 0 updated, and 358
unchanged/invalid. Incoming Telugu text can still potentially overwrite
existing text even if stale or incomplete. Inspect actual code before
changing synchronization behavior.

## Frontend status

The Flutter architecture is fully organized with typed models, repositories, and ChangeNotifier controllers:
- `LocalStorageService` handles local persistence with centralized `StorageKeys`.
- `BookmarkController` manages persistent bookmarks.
- `HistoryController` manages 20-item capped recency history.
- `ThemeController` manages and persists Light, Dark, and System modes.
- `LanguageController` manages and persists default reading language (`en`/`te`).
- `HomeScreen` provides a functional dashboard with search handoff, recency, and saved summaries.
- `BrowseScreen` provides server-side paginated catalog search.
- `SectionDetailScreen` provides full statutory text, language switching, copy, and sequential Previous/Next navigation.
- `SavedScreen` provides persistent bookmark review and deletion.
- `SettingsScreen` and `AboutScreen` provide preference selection and verified legal source attribution.

## Known verification and release build

Phase 8 verification confirmed:
- **Backend API**: **13 passing tests** (`pytest backend/test_api.py -v`), 1 Starlette deprecation warning (using `httpx` with `starlette.testclient`).
- **Frontend Quality**: **192 passing unit and widget tests** across 19 suites (`flutter test`), clean code formatting (`dart format lib test`), and **0 analyzer issues** (`flutter analyze`).
- **Production Build**: Verified web build (`flutter build web`) generated in `frontend/build/web`.
- **API Configuration**: Centralized in `AppConfig` (`frontend/lib/core/config/app_config.dart`), supporting compile-time `--dart-define=API_BASE_URL=https://<domain>` with automatic fallback to `http://127.0.0.1:8000` (web/desktop) and `http://10.0.2.2:8000` (Android emulator).
- **Backend CORS**: `main.py` configured with `CORSMiddleware` (`allow_origins=["*"]`). For production, origin restrictions should be applied in accordance with target domain policy. API load tests have not yet been run.
