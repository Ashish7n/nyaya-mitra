# Task 2.0 — Reusable Excel-to-Telugu Importer Design

**Date:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Scope:** Design & Inspection Only (Zero code, schema, data, or database changes executed)  
**Target Statutes:** BNS (`bns`), BNSS (`bnss`), BSA (`bsa`), and future registered Acts  

---

## 1. Verified Existing Backend Import Architecture

Direct inspection of `backend/` confirms the current ingestion and translation pipeline is split across the following components:

### A. Database Layer (`backend/database.py`)
- **Connection & Safety:** `get_connection()` connects to `backend/data/lexindia.db` (`DATABASE_PATH`), sets `sqlite3.Row`, and executes `PRAGMA foreign_keys = ON`.
- **Initialization (`initialize_database()`):** Runs `create_tables()`, `register_acts()`, `import_sections()`, and `migrate_bns_to_sections()`.
- **Chapter Import (`import_chapters(connection, json_path, act_code)`):**
  - Reads `chapters.json` (defaults to `backend/data/laws/{act}/chapters.json`).
  - Upserts `(act_code, chapter_number)` into `chapters`, storing `heading_en`, `heading_te`, `chapter_order`, and `source`.
- **Chapter Linking (`link_sections_to_chapters(connection, json_path, act_code)`):**
  - Reads `sections.json`, checks that `(act_code, chapter_number)` exists in `chapters`, and updates `sections.chapter_number`.
- **Section Import (`import_sections(connection, json_path, act_code)`):**
  - Defaults to `BNS_LEGACY_JSON_PATH` (`sections_legacy_translations.json`) for BNS and `laws/{act}/sections.json` for BNSS/BSA.
  - Protects existing translations: accepts incoming `heading_te`/`text_te` only when `has_telugu(...)` (`\u0C00`–`\u0C7F`) is true, and never downgrades `translation_status == 'translated'` to `'not_translated'`.
  - Synchronizes numeric BNS rows into the legacy `bns_sections` table when present.
- **Translation Progress (`get_translation_progress(act, connection)`):**
  - Queries `COUNT(*)` and `COUNT(*) WHERE act_code = ? AND translation_status = 'translated'`.
- **Verified Code Defect in `database.py`:**
  - `update_section_translation()` is defined **three times** (lines `193`, `1056`, `1146`), and all three implementations query `SELECT section_number, section_number_int, translation_status FROM sections`. No `section_number_int` column exists on `sections`, so calling `database.update_section_translation()` raises `sqlite3.OperationalError`.

### B. Migration & Translation Scripts
- **`backend/scripts/database/sync_bsa.py` & `sync_bns_chapters.py`:** Establish the project's safety conventions — SQLite Backup API snapshot to `backend/data/backups/` before writes, single `with conn:` transaction, and post-migration `PRAGMA integrity_check` + `PRAGMA foreign_key_check` + cross-act regression assertions.
- **`backend/scripts/translation/translate_law.py`:** Uses `Act`-scoped configuration (`SUPPORTED_ACTS`), Telugu Unicode regex check (`[\u0C00-\u0C7F]`), `--dry-run` mode, and a local `update_database_section()` helper (which updates `sections` case-insensitively on `(act_code, UPPER(section_number))` and mirrors numeric BNS rows to `bns_sections`), avoiding `database.py`'s broken `update_section_translation()`.
- **`backend/extraction/config.py`:** Uses `@dataclass` profiles (`ActExtractionConfig`: `BNS_CONFIG`, `BNSS_CONFIG`, `BSA_CONFIG`) for statute-specific rules.

### C. API Routes (`backend/section_routes.py`, `backend/chapter_routes.py`)
- `GET /sections/`: Searches `heading_en`, `heading_te`, `text_en`, `text_te` via `LIKE`; supports exact numeric/alphanumeric lookup; orders by `CAST(section_number AS INTEGER), section_number`.
- `GET /sections/{section_number}`: Joins `sections` with `chapters` (`LEFT JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number`) and returns `s.*` plus `chapter_heading_en`, `chapter_heading_te`, `previous_section_number`, `next_section_number`.
- `GET /sections/{section_number}/language/{language}`: Returns `{section_number, language, heading, text}` (plus `translation_status` when `language == 'te'`).
- `GET /sections/translation/progress`: Returns `{total_sections, translated_sections, remaining_sections}` based on `translation_status = 'translated'`.
- `GET /chapters/` & `GET /chapters/{chapter_number}`: Queries `chapters` ordered by `chapter_order ASC, CAST(chapter_number AS INTEGER)` and lists section summaries in the chapter.

### D. Existing Test Suite Expectations
- `backend/tests/test_api.py`, `test_unified_bns.py`, `test_multilaw_alphanumeric.py`, `test_migration.py` enforce:
  - `translation_status == "translated"` for available Telugu sections.
  - Alphanumeric `section_number` case-insensitive lookups (e.g., `'107A'`/`'107a'`).
  - Strict act isolation (`bns`, `bnss`, `bsa`).
  - Non-destructive translation protection (empty/corrupted incoming Telugu never overwrites valid translations).

---

## 2. Existing Database Schema & Constraints (`backend/data/lexindia.db`)

Verified read-only snapshot (`PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`):

| Table | Rows | Primary Key | Foreign Keys & Constraints | Indexes |
|---|---|---|---|---|
| `acts` | 3 (`bns`, `bnss`, `bsa`) | `act_code TEXT` | `official_title NOT NULL`, `short_name NOT NULL`, `is_active NOT NULL DEFAULT 1` | PK autoindex |
| `chapters` | 71 (BNS 20, BNSS 39, BSA 12) | `(act_code, chapter_number)` | `act_code -> acts(act_code)` | PK autoindex |
| `sections` | 1,059 (BNS 358, BNSS 531, BSA 170) | `(act_code, section_number)` | `act_code -> acts(act_code)`, `(act_code, chapter_number) -> chapters(act_code, chapter_number)` | `idx_sections_chapter`, `idx_sections_translation_status`, PK autoindex |
| `bns_sections` *(legacy)* | 358 | `section_number INTEGER` | None (legacy table; numeric BNS only) | `idx_bns_translation_status` |

**Key Schema Constraints Relevant to Importer Design:**
1. **`sections.chapter_number` FK:** Any non-NULL `chapter_number` written to `sections` **must** already exist in `chapters(act_code, chapter_number)`.
2. **Existing English Data Is Authoritative:** All 1,059 sections across BNS (358), BNSS (531), and BSA (170) already exist in `sections` with canonical English `text_en` (and BNS `heading_en` in `sections.json`). Excel imports are **Telugu/metadata enrichment updates** against existing Act provisions — they must **never** overwrite `heading_en` or `text_en`.
3. **No Columns Yet for Extended Workbook Fields:** `sections` has no columns for `keywords`, `keywords_raw`, `related_ipc_sections`, `ipc_original`, `is_new_provision`, `chapter_name` (section-level), or `translation_provenance`; `chapters` has no column for `chapter_name_aliases`.

---

## 3. Proposed Common Internal Data Model

Using lightweight Python `@dataclass` models (consistent with `backend/extraction/config.py`), separate **required core translation fields** from **optional statute-specific fields** and **verbatim source preservation**:

```python
@dataclass
class ImportedSectionRecord:
    # --- Required Core Fields (must be present & non-empty for every Act) ---
    act_code: str                       # Normalized key: 'bns', 'bnss', 'bsa'
    section_number: str                 # Normalized matching key (e.g. "42", "107A")
    heading_te: str                     # Verbatim Telugu section heading from workbook
    text_te: str                        # Verbatim Telugu section text from workbook

    # --- Optional Core / Chapter Fields (required only if configured for Act) ---
    chapter_number: str | None = None   # Normalized chapter key (e.g. "1", "15")
    chapter_name: str | None = None     # Verbatim workbook chapter name for this row

    # --- Optional Act-Specific Enrichment Fields (BNS uses these; BNSS/BSA omit) ---
    keywords: list[str] | None = None
    keywords_raw: str | None = None
    related_ipc_sections: list[str] | None = None
    ipc_original: str | None = None
    is_new_provision: bool | None = None

    # --- Status, Provenance & Verbatim Source Preservation ---
    translation_status: str = "translated"          # App-compatible runtime status
    translation_provenance: dict[str, Any] = ...    # e.g. source_type, workbook, sheet, row, supplied_status
    original_values: dict[str, Any] = ...           # Raw unstripped cell values keyed by logical field
```

```python
@dataclass
class ImportedChapterRecord:
    act_code: str
    chapter_number: str
    chapter_number_supplied: str
    chapter_name: str                   # First encountered verbatim workbook name
    chapter_name_aliases: list[str]     # Other distinct verbatim names
    all_supplied_chapter_names: list[str]
    sections: list[str]
    section_count: int
```

### Design Guarantees
- **BNSS & BSA Freedom:** `keywords`, `keywords_raw`, `related_ipc_sections`, `ipc_original`, and `is_new_provision` default to `None` and are **not required** for BNSS or BSA.
- **Exact Cell Preservation:** `heading_te`, `text_te`, `chapter_name`, `keywords_raw`, `ipc_original`, and `original_values` store exact workbook cell strings (without `.strip()` or punctuation normalization).
- **Status vs. Provenance Separation:** `translation_status` uses the existing app-compatible value (`"translated"` when valid Telugu is present), while `translation_provenance` independently records `{"source_type": "workbook_supplied", "workbook": "<filename>", "sheet": "<sheet>", "row": <int>}`.

---

## 4. Configurable Column-Mapping Design

Each Act (or workbook batch) uses an explicit profile (stored as a Python `@dataclass` or JSON/YAML config file) rather than hardcoded header names:

```python
@dataclass
class WorkbookMappingConfig:
    act_code: str
    workbook_path: Path
    sheet_name: str                     # Explicit sheet name; fail if absent
    header_row: int | None = None       # Optional explicit row; or scan first N rows for required headers
    required_fields: set[str] = field(
        default_factory=lambda: {"section_number", "heading_te", "text_te"}
    )
    optional_fields: set[str] = field(default_factory=set)
    # Logical field -> accepted exact workbook header variants
    column_aliases: dict[str, list[str]] = field(default_factory=dict)
    # Optional value parsers (e.g., chapter_number extractor, keyword splitter, IPC parser)
    require_chapter_columns: bool = False
    allow_new_sections: bool = False    # False by default: workbook enriches existing DB sections
```

### Example Alias Mapping (Act-Agnostic)
- `section_number`: `["సెక్షన్_సంఖ్య", "సెక్షన్ సంఖ్య", "Section No", "Section Number", "Section"]`
- `heading_te`: `["సెక్షన్_పేరు", "సెక్షన్ పేరు", "Section Heading", "Heading (Telugu)"]`
- `text_te`: `["వివరణ ", "వివరణ", "Telugu Text", "Section Text (Telugu)"]`
- `chapter_number`: `["అధ్యాయం_సంఖ్య", "అధ్యాయం సంఖ్య", "Chapter No", "Chapter Number"]`
- `chapter_name`: `["అధ్యాయం_పేరు", "అధ్యాయం పేరు", "Chapter Name"]`
- `keywords` *(optional, enabled for BNS)*: `["కీవర్డ్స్ (Search Terms)", "Keywords", "Search Terms"]`
- `related_ipc` *(optional, enabled for BNS)*: `["పాత IPC సెక్షన్", "Old IPC Section", "Related IPC"]`

### Header Resolution & Ambiguity Rules
1. **Sheet Inspection:** Verify `sheet_name` exists in `wb.sheetnames`; otherwise abort and list available sheets.
2. **Header Matching:** Match workbook header cells against `column_aliases` (matching header labels with `.strip()` only on header lookup if configured, while **never** trimming data cell values).
3. **Zero Silent Guessing:**
   - **Duplicate column match:** If 2 columns in the sheet match the same logical field $\rightarrow$ **FAIL** with exact column letters and headers.
   - **Ambiguous header match:** If 1 column header matches $>1$ logical field $\rightarrow$ **FAIL**.
   - **Missing required column:** If any field in `required_fields` has no matching column $\rightarrow$ **FAIL**, printing all detected headers in the sheet.
4. **Row-Order Independence:** Rows are indexed in memory by `(act_code, normalized_section_number)` regardless of physical Excel row ordering. Empty spacer rows (where all mapped cells are `None`) are safely skipped and logged.

---

## 5. Pre-Import Validation Rules

Before any database transaction begins, the validator runs against both the parsed workbook records and a read-only snapshot of `lexindia.db` (`WHERE act_code = ?`):

| # | Validation Rule | Severity | Behavior |
|---|---|---|---|
| 1 | **Duplicate `section_number` in workbook** | **ERROR** (Blocks apply) | Normalize key (`strip().upper()`); report all colliding Excel row numbers. |
| 2 | **Empty required fields** (`section_number`, `heading_te`, `text_te`) | **ERROR** (Blocks apply) | Flag exact row & column; reject blank translations. |
| 3 | **Missing Telugu Unicode (`\u0C00`–`\u0C7F`)** in `heading_te` or `text_te` | **ERROR** (Blocks apply) | Prevent English-only or garbled text from being marked `'translated'`. |
| 4 | **Unknown `section_number`** (in workbook, not in DB `sections` for `act_code`) | **ERROR / UNMATCHED** | Listed as `unmatched`; blocked unless `allow_new_sections=True` is explicitly configured. |
| 5 | **Missing `section_number`** (in DB for `act_code`, absent from workbook) | **WARNING** (Partial import allowed with explicit report) | Report missing sections (e.g., if a BNSS batch workbook covers only Chapters 1–10). |
| 6 | **Invalid chapter reference** (if chapter mapping is enabled) | **ERROR** (Blocks apply) | Verify extracted `chapter_number` is valid and check against existing `chapters` table. |
| 7 | **Duplicate chapter numbers with conflicting names** | **WARNING** | Preserve first-seen primary name + deduplicated `chapter_name_aliases`; report all variants. |
| 8 | **Section-to-chapter mismatch vs. existing DB** | **WARNING / POLICY GATE** | Compare workbook `chapter_number` against `sections.chapter_number` in DB; surface every mismatch (e.g., BNS Ch 6–16 differences) before approval. |
| 9 | **Diff vs. existing DB Telugu content** | **INFO / SUMMARY** | Classify each matched record as `update` (content changed), `unchanged` (byte-identical), or `first_translation` (was `'not_translated'`). |

**Outputs Generated Automatically on Every Run:**
1. Human-readable Markdown validation & preview report (`<act>_import_preview_report.md`).
2. Machine-readable proposed change-set JSON (`<act>_import_changeset.json`) with exact before/after diffs.

---

## 6. Preview-First & Transactional Approval Workflow

```text
[1. Read Workbook (RO)] -> [2. Resolve & Validate Headers] -> [3. Normalize Matching Keys Only]
        |
        v
[4. Read-Only DB Match & Validation] -> [5. Generate Preview Report + Change-Set Counts]
        |
        v
   (Explicit User Approval / --apply + confirmation token)
        |
        v
[6. SQLite Backup API Snapshot] -> [7. Atomic Transaction (UPDATE Telugu/metadata only)]
        |
        v
[8. Post-Import Integrity, FK, English-Immutability & Progress Verification]
```

1. **Default Mode = Preview (`--preview` / dry-run):** Never opens `lexindia.db` in write mode. Outputs counts:
   - `total_workbook_rows`
   - `matched_sections` (`insert`, `update`, `unchanged`)
   - `unmatched_workbook_sections`
   - `missing_db_sections`
   - `chapter_conflicts`
   - `validation_errors` & `validation_warnings`
2. **Approval Gate (`--apply`):** Refuses to execute if `validation_errors > 0`, and requires explicit confirmation (e.g., referencing the preview change-set hash or interactive confirmation) before writing.
3. **Backup First:** Creates a verified backup in `backend/data/backups/` via `sqlite3.Connection.backup()`.
4. **Atomic Transaction (`with conn:`):**
   - `PRAGMA foreign_keys = ON`.
   - Updates **only** `heading_te`, `text_te`, `translation_status = 'translated'`, and `updated_at = CURRENT_TIMESTAMP` (plus approved optional metadata columns once schema migration is approved).
   - **Never modifies `heading_en` or `text_en`** (asserted before and after commit inside the verification step!).
   - Rolls back automatically on any exception or `PRAGMA foreign_key_check` failure.
5. **Post-Import Verification:**
   - Runs `PRAGMA integrity_check` (`ok`) and `PRAGMA foreign_key_check` (`[]`).
   - Asserts other Acts (`bnss`/`bsa` when importing `bns`, etc.) have 0 modified rows.
   - Calls `get_translation_progress(act_code)` and confirms expected counts.

---

## 7. Compatibility Risks for the Existing App

1. **`translation_status` Value (`"supplied"` vs. `"translated"`):**
   - `database.py` (`import_sections`, `get_translation_progress`), `tests/test_api.py`, and Flutter (`BnsSectionSummary.hasValidTelugu`, `BnsLanguageSection.isAvailableTelugu`) hardcode `"translated"`. Setting `translation_status = "translated"` while storing `"workbook_supplied"` in a separate `translation_provenance` field keeps 100% backward compatibility.
2. **BNS Chapter Policy vs. Existing `chapters` & Flutter UI:**
   - `lexindia.db` currently has 20 canonical BNS chapters with `heading_en` populated and `heading_te = ''`. Under the workbook-first policy (19 BNS chapters, no Ch 16), updating BNS chapters in SQLite without handling `chapters.heading_en` and Flutter's `ChapterSummary.displayTitle` (`'Chapter $chapterNumber: $headingEn'`) would cause either empty chapter titles or misaligned English/Telugu chapter headers.
   - BNSS (39 chapters) and BSA (12 chapters) rely on canonical `chapters.json` `heading_en`, so the importer must allow `update_chapters=False` (default for BNSS/BSA translation-only workbooks) vs explicit chapter-sync policy for BNS.
3. **Legacy `bns_sections` Table & `database.py` Bug:**
   - `database.py`'s `update_section_translation` fails on missing `section_number_int`, and numeric BNS updates must decide whether to also sync `bns_sections` (like `translate_law.py` does) or deprecate `bns_sections`.
4. **Unextended Schema for Rich Workbook Fields:**
   - Importing `keywords`, `related_ipc_sections`, `ipc_original`, `chapter_name_aliases`, or `translation_provenance` into SQLite requires the minimal additive schema migration designed in Task 1.4 (`ALTER TABLE` columns) — without it, those fields can only remain in JSON until schema migration is approved.
5. **Existing API Tests:**
   - `backend/tests/test_api.py` asserts 20 BNS chapters; any BNS chapter-structure change to 19 chapters requires coordinated test updates.

---

## 8. Minimal Proposed File Structure

Reuse the existing `backend/scripts/database/` and `backend/tests/` layout with no unnecessary packages or extra databases:

```text
backend/
├── scripts/
│   └── database/
│       ├── import_telugu_workbook.py      <-- Reusable CLI importer (preview + transactional apply)
│       └── workbook_profiles.py           <-- Dataclass profiles & column-alias configs (BNS, BNSS, BSA)
└── tests/
    └── test_workbook_importer.py          <-- Isolated-DB tests (column mapping, ambiguity, validation, rollback)
```

*(Optionally, per-act overrides can be passed via `--mapping-json <path>` if a future BNSS/BSA workbook introduces custom headers without editing Python.)*

---

## 9. Implementation Steps (Correct Order)

1. **Resolve Policy & Schema Decisions (Prerequisites):** Confirm Task 1.4/2.0 unresolved questions (schema extensions, `chapters.heading_en` / Flutter `heading_te` fallback, BNS chapter policy, `bns_sections` sync).
2. **Fix `backend/database.py` Defect:** Remove the duplicate `update_section_translation()` definitions and fix the `section_number_int` query bug.
3. **Apply Approved Additive Schema Migration (if storing keywords/IPC/aliases/provenance in DB):** Add nullable/defaulted columns to `chapters` and `sections` in `lexindia.db` (zero impact on BNSS/BSA).
4. **Implement `workbook_profiles.py` & `import_telugu_workbook.py`:** Build the common dataclass model, strict header-alias resolver, pre-import validator, preview change-set generator, backup helper, and transactional applier.
5. **Write Comprehensive Tests (`test_workbook_importer.py`):** Test on isolated DB copies (`isolated_db` fixture): header ambiguity rejection, missing required column failure, whitespace preservation, alphanumeric section matching (`107A`), rollback on error, English text immutability, and zero cross-act mutation.
6. **Execute Preview for BNS Workbook:** Inspect generated preview report and change-set; obtain explicit user approval before running `--apply`.
7. **Run Post-Import Verification & Full Test Suite:** Verify `PRAGMA integrity_check`, `foreign_key_check`, `pytest`, and API endpoints.

---

## 10. Explicit List of Unresolved Questions

1. **BNS Chapter Integration Policy:** During BNS database import, should `chapters` & `sections.chapter_number` for BNS be switched to the 19 workbook-first chapters (and `test_api.py` + Flutter updated to display `heading_te` / aliases), OR should `sections.chapter_number` remain on canonical 20 chapters while storing workbook chapter metadata separately?
2. **Schema Extension Timing:** Should the Task 1.4 minimal additive columns (`keywords_json`, `keywords_raw`, `related_ipc_json`, `ipc_original`, `is_new_provision`, `chapter_name_te`, `heading_te_aliases`, `translation_provenance`) be added before running the BNS import so nothing from the BNS workbook is left out of SQLite?
3. **Section 325 IPC Value (`428429`):** Confirm that during the later BNS import/display integration, `ipc_original` retains `"428429"` verbatim while `related_ipc_sections` is split into `["428", "429"]` as previously confirmed.
4. **BNSS & BSA Workbook Scope:** Will upcoming BNSS and BSA workbooks supply **only** `heading_te` and `text_te` (keeping existing canonical `chapters` in `lexindia.db`), or will they also include chapter names/keywords?
5. **Overwrite Policy for Existing BNS Translations:** Confirm that importing the authoritative BNS workbook should **replace** the existing legacy machine translations currently in `lexindia.db` (`bns`, 358 rows, `source = 'India Code - Bharatiya Nyaya Sanhita, 2023'`), and confirm whether legacy `bns_sections` should also be updated or left frozen.
