# LexIndia-AI — Backend Audit, Stabilization & Cleanup Report

**Date**: 2026-11-08  
**Scope**: Python Backend (`backend/`), SQLite Databases, Legal Data Assets, Test Infrastructure, and Deployment Readiness  
**Phase**: Phase 1 (Audit & Findings) & Phase 2 (Proposed Cleanup Plan)  
**Execution Mode**: Non-destructive audit — awaiting user approval before executing any file modifications.

---

## 1. Executive Summary

A comprehensive recursive audit of `backend/` was conducted. The backend is structurally sound, featuring a working FastAPI service, an authoritative unified SQLite database with 1,059 statutory provisions across BNS, BNSS, and BSA, a modular universal extraction engine, and a 100% passing automated test suite (59/59 passing pytest tests).

### Key Findings
1. **Authoritative Database Identified**: `backend/data/lexindia.db` (4.46 MB) is the single active runtime database used by FastAPI. It contains all 3 acts (`bns`, `bnss`, `bsa`), 71 chapters, and 1,059 sections, with all 358 BNS Telugu translations intact.
2. **Three Historical Backups Identified**: Three timestamped/milestone backup databases exist (`lexindia_pre_bnss_sync_backup.db`, `lexindia_pre_bns_chapter_sync_backup.db`, `lexindia_pre_bsa_sync_backup.db`). They document prior migration checkpoints and should be retained as backups.
3. **Redundant & Obsolete Monolithic Scripts**: `backend/extract_law.py` and `backend/download_law.py` are legacy BNS-specific monolithic scripts that have been superseded by the universal extraction architecture in `backend/extraction/`. Furthermore, both contain path syntax errors (`LAWS_DIR = DATA_DIR / laws`).
4. **Translation Pipeline Stabilization Needed**: `backend/translate_law.py` contains the LLM prompt and Groq API translation logic, but currently has unquoted path bugs (`LAWS_DIR = DATA_DIR / laws`) and is hardcoded to BNS. It must be stabilized to support the upcoming BNSS and BSA Telugu translations.
5. **Dependency Bloat**: `requirements.txt` contains `torch`, `sentencepiece`, and `indictrans2` (which are never imported in the project and add gigabytes of unnecessary overhead during deployment) as well as duplicate `pymupdf` entries.
6. **Missing `.env.example`**: No template exists for environment configuration (`GROQ_API_KEY`, `GROQ_MODEL`).

---

## 2. Complete Backend File Inventory

The `backend/` directory consists of **37 distinct files** across 5 subdirectories:

| Subdirectory / Component | File Count | Total Size | Description |
|---|---|---|---|
| **Root Application & Scripts** | 15 files | ~164 KB | FastAPI app, routes, DB layer, migration scripts, tests |
| **`backend/extraction/`** | 7 files | ~53 KB | Universal extraction engine (cleaner, parser, config, validator, runner) |
| **`backend/data/` (Databases & CSV)** | 5 files | ~16.5 MB | Active `lexindia.db`, 3 backup databases, `translation_audit.csv` |
| **`backend/data/laws/` (Statutes & PDFs)**| 11 files | ~8.9 MB | Source PDFs, canonical `sections.json`, `chapters.json`, legacy translations |
| **`backend/data/audits/` (Reports)** | 7 files | ~68 KB | JSON audit trails and markdown sync reports |

---

## 3. Database Inventory and Comparison

Four SQLite database files were discovered in `backend/data/`. A deep schema and row inspection revealed their exact role and content:

| Database File | File Size | Tables Present | Supported Acts | Section Count | Chapter Count | Telugu Translation Count | Role & Status |
|---|---|---|---|---|---|---|---|
| **`backend/data/lexindia.db`** | **4,464,640 bytes** (4.46 MB) | `acts`, `chapters`, `sections`, `bns_sections` | **BNS, BNSS, BSA** | **1,059** (358 BNS, 531 BNSS, 170 BSA) | **71** (20 BNS, 39 BNSS, 12 BSA) | **358** (100% of BNS) | **ACTIVE AUTHORITATIVE RUNTIME DATABASE**. Referenced by `database.py`. |
| `backend/data/lexindia_pre_bsa_sync_backup.db` | 4,300,800 bytes (4.30 MB) | `acts`, `chapters`, `sections`, `bns_sections` | BNS, BNSS | 889 (358 BNS, 531 BNSS) | 59 (20 BNS, 39 BNSS) | 358 (100% of BNS) | **KEEP AS BACKUP**. Pre-BSA migration snapshot created 2026-11-08. |
| `backend/data/lexindia_pre_bns_chapter_sync_backup.db` | 4,251,648 bytes (4.25 MB) | `acts`, `chapters`, `sections`, `bns_sections` | BNS, BNSS | 889 (358 BNS, 531 BNSS) | 39 (0 BNS, 39 BNSS) | 358 (100% of BNS) | **KEEP AS BACKUP**. Pre-BNS chapter synchronization snapshot created 2026-11-05. |
| `backend/data/lexindia_pre_bnss_sync_backup.db` | 3,465,216 bytes (3.46 MB) | `acts`, `chapters`, `sections`, `bns_sections` | BNS | 358 (358 BNS) | 0 | 358 (100% of BNS) | **KEEP AS BACKUP**. Pre-BNSS synchronization snapshot created 2026-11-04. |

### Database Integrity Verifications:
- **Primary / Foreign Keys**: `sections` correctly uses composite primary key `(act_code, section_number)` and foreign keys to `acts` and `chapters`. `chapters` uses composite primary key `(act_code, chapter_number)`.
- **Legacy Table `bns_sections`**: Contains 358 rows. It is preserved for backwards compatibility and regression testing in `test_migration.py`. Active routes only read from `sections`.
- **Zero Data Loss**: None of the backups conflict with the authoritative database; each backup represents an earlier phase in the development progression.

---

## 4. Legal Data Assets Inventory

Preserved under `backend/data/laws/`:

```
backend/data/laws/
├── bns/
│   ├── source.pdf                      [896 KB] Official Gazette PDF for Act No. 45 of 2023 (KEEP AS LEGAL SOURCE)
│   ├── sections.json                   [1.27 MB] Canonical English extraction (358 sections) (KEEP AS LEGAL SOURCE)
│   ├── chapters.json                   [5.6 KB] Canonical chapter metadata (20 chapters) (KEEP AS LEGAL SOURCE)
│   └── sections_legacy_translations.json [1.45 MB] Original verified Telugu translated dataset (KEEP AS LEGAL SOURCE)
├── bnss/
│   ├── source.pdf                      [2.87 MB] Official Gazette PDF for Act No. 46 of 2023 (KEEP AS LEGAL SOURCE)
│   ├── sections.json                   [1.95 MB] Canonical English extraction (531 sections) (KEEP AS LEGAL SOURCE)
│   └── chapters.json                   [10.9 KB] Canonical chapter metadata (39 chapters) (KEEP AS LEGAL SOURCE)
└── bsa/
    ├── source.pdf                      [525 KB] Official Act No. 47 of 2023 (54 pages) (KEEP AS LEGAL SOURCE)
    ├── gazette_source.pdf              [1.21 MB] Extraordinary Gazette PDF (47 pages) (KEEP AS LEGAL SOURCE)
    ├── sections.json                   [519 KB] Canonical English extraction (170 sections) (KEEP AS LEGAL SOURCE)
    └── chapters.json                   [3.1 KB] Canonical chapter metadata (12 chapters) (KEEP AS LEGAL SOURCE)
```

---

## 5. Python Script Classification

Every Python file in `backend/` was analyzed for purpose, callers, and dependencies:

| Script Name | Lines | Category | Purpose & Analysis | Proposed Action |
|---|---|---|---|---|
| `main.py` | 26 | **KEEP** | FastAPI application root, CORS configuration, route inclusion (`/sections`, `/chapters`), root health probe `/`. | Retain as application entrypoint. |
| `database.py` | 1,046 | **KEEP** | Central SQLite database interface, connection lifecycle, schema initialization, idempotent section/chapter import, and act validation. | Retain as core database module. |
| `section_routes.py` | 239 | **KEEP** | APIRouter handling `/sections/` search, pagination, individual section details, language switches, and translation progress. | Retain as core API router. |
| `chapter_routes.py` | 98 | **KEEP** | APIRouter handling `/chapters/` listing and chapter detail with nested sections. | Retain as core API router. |
| `extraction/__init__.py` | 48 | **KEEP** | Package facade exposing universal extraction engine classes. | Retain. |
| `extraction/config.py` | 139 | **KEEP** | Dataclass configuration profiles for BNS, BNSS, and BSA statutes. | Retain. |
| `extraction/pdf_extractor.py` | 224 | **KEEP** | PyMuPDF text and page extraction with running header/footer stripping. | Retain. |
| `extraction/parser.py` | 362 | **KEEP** | Two-pass structural parser detecting chapters, subheadings, and sections. | Retain. |
| `extraction/cleaner.py` | 114 | **KEEP** | Legal typography cleaner normalizing quotes, hyphens, and whitespace. | Retain. |
| `extraction/validator.py` | 368 | **KEEP** | Verification engine checking section continuity, sequence gaps, and leakage. | Retain. |
| `extraction/runner.py` | 136 | **KEEP** | CLI and programmatic orchestrator for statutory extraction. | Retain. |
| `audit_translated_sections.py` | 207 | **KEEP FOR TRANSLATION** | Audits Telugu translation completeness, length ratios, and untranslated fragments. Outputs `translation_audit.csv`. | Retain in `scripts/translation/`. |
| `translate_law.py` | 277 | **KEEP FOR TRANSLATION** | Groq LLM API translation script for legal sections. Currently has syntax bugs in path construction. | Fix path bugs and parameterize for BNSS and BSA. |
| `sync_bns_chapters.py` | 230 | **ARCHIVE** | One-off migration script used to link BNS sections to chapters. Logic is now part of `database.py`. | Archive to `scripts/database/migrations/`. |
| `sync_bsa.py` | 226 | **ARCHIVE** | One-off migration script used to import BSA. Logic is now part of `database.py`. | Archive to `scripts/database/migrations/`. |
| `download_law.py` | 45 | **ARCHIVE** | Legacy one-off BNS download script with hardcoded India Code URL and path bugs. | Archive to `scripts/obsolete/`. |
| `extract_law.py` | 247 | **ARCHIVE** | Legacy monolithic BNS extractor superseded by `extraction/`. Has path bugs. | Archive to `scripts/obsolete/`. |
| `test_api.py` | 321 | **KEEP** | 24 automated tests for API endpoints, language switches, pagination, and search. | Retain in `tests/`. |
| `test_extraction.py` | 511 | **KEEP** | 13 automated tests for PDF extraction, two-pass parsing, and canonical JSON. | Retain in `tests/`. |
| `test_migration.py` | 235 | **KEEP** | 9 automated tests for transactional safety and database migration. | Retain in `tests/`. |
| `test_multilaw_alphanumeric.py` | 277 | **KEEP** | 6 automated tests for alphanumeric section numbers and act scoping. | Retain in `tests/`. |
| `test_unified_bns.py` | 215 | **KEEP** | 7 automated tests for unified database contracts and translation protection. | Retain in `tests/`. |

---

## 6. Dependency Audit

Inspected `backend/requirements.txt` against active Python imports across the entire codebase:

```
Actual Active Requirements in Codebase:
├── fastapi                (Used in main.py, section_routes.py, chapter_routes.py)
├── uvicorn                (ASGI server used to run FastAPI)
├── requests               (Used in download_law.py, test suites)
├── pymupdf                (Used in extraction/pdf_extractor.py)
├── groq                   (Used in translate_law.py for Telugu translation)
├── python-dotenv          (Used in translate_law.py to read backend/.env)
└── pytest                 (Test runner used by all test_*.py files)

Unused / Bloated Dependencies in requirements.txt:
├── torch                  (NEVER IMPORTED. PyTorch is ~2 GB on disk, causes out-of-memory on free-tier deployments)
├── sentencepiece          (NEVER IMPORTED. Unused tokenization dependency)
├── indictrans2            (NEVER IMPORTED. Unused local translation dependency)
└── pymupdf (duplicate)    (Line 4 and Line 10 both specify pymupdf)
```

> [!WARNING]
> Deploying to a free-tier cloud host (Render, Railway, Fly.io, Google Cloud Run free tier) with `torch` in `requirements.txt` will almost certainly cause build timeouts, container image bloat (>3 GB), or container memory limit crashes (512 MB free tier limits). Removing `torch`, `sentencepiece`, and `indictrans2` reduces dependencies to lightweight, standard libraries.

---

## 7. Proposed Cleanup Plan

To maintain stability and preserve all working functionality, no files will be deleted outright. Redundant or historical migration files will be neatly organized into dedicated subdirectories.

| File Path | Action | Destination | Rationale |
|---|---|---|---|
| `backend/download_law.py` | Move/Archive | `backend/scripts/obsolete/download_law.py` | Legacy one-off downloader superseded by canonical PDFs in `backend/data/laws/*/source.pdf`. |
| `backend/extract_law.py` | Move/Archive | `backend/scripts/obsolete/extract_law.py` | Legacy monolithic extractor superseded by universal engine in `backend/extraction/`. |
| `backend/sync_bns_chapters.py` | Move/Archive | `backend/scripts/database/sync_bns_chapters.py` | Completed one-off migration script. Preserved for auditability. |
| `backend/sync_bsa.py` | Move/Archive | `backend/scripts/database/sync_bsa.py` | Completed one-off migration script. Preserved for auditability. |
| `backend/audit_translated_sections.py` | Move/Organize | `backend/scripts/translation/audit_translated_sections.py` | Validation script needed for BNSS/BSA Telugu translation audits. |
| `backend/translate_law.py` | Fix & Organize | `backend/scripts/translation/translate_law.py` | Fix path syntax bugs (`LAWS_DIR = DATA_DIR / "laws"`) and parameterize for `--act bnss` and `--act bsa`. |
| `backend/requirements.txt` | Clean & Update | In-place | Remove unused `torch`, `sentencepiece`, `indictrans2`, remove duplicate `pymupdf`, add test dependencies. |
| `backend/.env.example` | Create | In-place | Provide clean template for `GROQ_API_KEY` and `GROQ_MODEL`. |
| `backend/data/*.db` (3 backups) | Move/Organize | `backend/data/backups/` | Keeps `backend/data/` clean with only active `lexindia.db`, while preserving all historical checkpoints. |

---

## 8. Proposed Final Backend Structure

```
backend/
├── main.py                             # FastAPI application entrypoint
├── database.py                         # Authoritative SQLite database layer
├── section_routes.py                   # Sections API router (/sections)
├── chapter_routes.py                   # Chapters API router (/chapters)
├── requirements.txt                    # Cleaned, lightweight production dependencies
├── requirements-dev.txt                # Testing & development dependencies (pytest, httpx)
├── .env                                # Local secrets (ignored in git)
├── .env.example                        # Documented environment variable template
├── .gitignore                          # Standard Python ignores (.env, __pycache__, .pytest_cache)
│
├── extraction/                         # Universal legal extraction engine (BNS, BNSS, BSA)
│   ├── __init__.py
│   ├── config.py
│   ├── pdf_extractor.py
│   ├── parser.py
│   ├── cleaner.py
│   ├── validator.py
│   └── runner.py
│
├── scripts/
│   ├── translation/                    # Translation and validation tools
│   │   ├── translate_law.py            # Multi-act Groq translation script
│   │   └── audit_translated_sections.py # Telugu quality and completeness auditor
│   ├── database/                       # Database maintenance & historical migrations
│   │   ├── sync_bns_chapters.py
│   │   └── sync_bsa.py
│   └── obsolete/                       # Archived legacy scripts
│       ├── download_law.py
│       └── extract_law.py
│
├── tests/                              # Automated test suites
│   ├── test_api.py                     # API integration tests (24 tests)
│   ├── test_extraction.py              # PDF extraction engine tests (13 tests)
│   ├── test_migration.py               # Database migration tests (9 tests)
│   ├── test_multilaw_alphanumeric.py   # Multi-law & alphanumeric tests (6 tests)
│   └── test_unified_bns.py             # Unified database contract tests (7 tests)
│
└── data/
    ├── lexindia.db                     # Authoritative active SQLite runtime database
    ├── translation_audit.csv           # Telugu audit results
    ├── backups/                        # Historical database snapshots
    │   ├── lexindia_pre_bnss_sync_backup.db
    │   ├── lexindia_pre_bns_chapter_sync_backup.db
    │   └── lexindia_pre_bsa_sync_backup.db
    ├── audits/                         # JSON audit logs and synchronization markdown reports
    │   ├── bns_extraction_audit.json
    │   ├── bnss_extraction_audit.json
    │   └── bsa_extraction_audit.json
    └── laws/                           # Canonical statutory data assets
        ├── bns/                        # source.pdf, sections.json, chapters.json, legacy translations
        ├── bnss/                       # source.pdf, sections.json, chapters.json
        └── bsa/                        # source.pdf, gazette_source.pdf, sections.json, chapters.json
```

---

## 9. Remaining Work — Telugu Translation Workflow for BNSS and BSA

To complete the multilingual reference capabilities for BNSS (531 sections) and BSA (170 sections):

### Step 1: Repair `translate_law.py`
Fix the unquoted path bugs in `translate_law.py`:
- `LAWS_DIR = DATA_DIR / "laws"`
- Add command-line argument support:
  `python scripts/translation/translate_law.py --act bnss --batch-size 10`
  `python scripts/translation/translate_law.py --act bsa --batch-size 10`

### Step 2: Implement Progress Checkpointing
Translate provisions incrementally and save progress to `backend/data/laws/<act>/sections_translated.json`. If a network timeout or rate limit occurs, the script resumes at the next untranslated section without re-translating existing sections.

### Step 3: Run Translation Quality Audit
Execute `audit_translated_sections.py --act bnss` and `--act bsa` to verify:
- Non-empty Telugu headings (`heading_te`) and text (`text_te`).
- Telugu character ratio thresholds (flagging untranslated English fragments).
- Preservation of section numbers, sub-clauses, and legal punctuation.

### Step 4: Synchronize Translations into `lexindia.db`
Update `sections` table in `lexindia.db`:
```sql
UPDATE sections
SET heading_te = :heading_te,
    text_te = :text_te,
    translation_status = 'translated',
    updated_at = CURRENT_TIMESTAMP
WHERE act_code = :act_code AND section_number = :section_number;
```
Ensure existing BNS translations are never modified or overwritten.

---

## 10. Deployment Readiness Assessment

| Deployment Aspect | Current Status | Assessment & Recommendation |
|---|---|---|
| **Startup Command** | `uvicorn main:app --host 0.0.0.0 --port 8000` | Ready. Compatible with all major cloud platforms. |
| **Dependencies** | Bloated (`torch`, `sentencepiece`, `indictrans2`) | Needs cleanup. Removing unneeded packages reduces install time from 10+ minutes to ~20 seconds. |
| **Database Persistence** | Single SQLite file `backend/data/lexindia.db` (4.46 MB) | Excellent for free-tier cloud. Because the legal database is read-only for public queries, the 4.46 MB SQLite file can be bundled directly inside the container or git checkout, requiring zero external database hosting fees. |
| **Health Probe** | `GET /` returns `{"status": "success"}` | Ready. Fully compatible with container health checks and uptime pingers. |
| **CORS** | `allow_origins=["*"]` | Ready. Accommodates Flutter web and mobile app clients. |
| **Environment Variables** | Handled via `.env` (python-dotenv) | Needs `.env.example` committed to repo for developer reference. |
| **Automated Testing** | 59/59 passing pytest tests | Excellent. Can be hooked into GitHub Actions CI pipeline. |

---

## 11. Risks and Unresolved Issues

1. **Path Syntax Bugs in Legacy Scripts**:
   `download_law.py`, `extract_law.py`, and `translate_law.py` have unquoted path variables (`LAWS_DIR = DATA_DIR / laws`). Running these directly produces `NameError`.
2. **Translation Rate Limits**:
   Groq free-tier API has rate limits (TPM / RPM). Translating 531 BNSS sections and 170 BSA sections will require incremental batching with rate-limiting pauses (e.g. 1-2 seconds between requests) or chunked batches over multiple sessions.
3. **Double BSA PDF**:
   `backend/data/laws/bsa/` has both `source.pdf` (54 pages) and `gazette_source.pdf` (47 pages). `BSA_CONFIG` uses `source.pdf`, which was verified in extraction tests. Both are retained as legal sources.

