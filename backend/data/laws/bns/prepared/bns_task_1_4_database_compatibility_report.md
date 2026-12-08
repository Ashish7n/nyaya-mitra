# BNS Data Preparation — Task 1.4: Read-Only Import Mapping & Database Compatibility Report

**Date of Review:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Database Inspected:** `backend/data/lexindia.db` *(read-only URI `?mode=ro`)*  
**Prepared Data Inspected:** `backend/data/laws/bns/prepared/`  
**Mode:** **Inspection Only — Zero Modifications Executed**

---

## 1. Executive Summary

A read-only architectural and schema compatibility audit was performed comparing the Task 1.3 workbook-first prepared BNS datasets (`bns_prepared.json`, `bns_chapters_prepared.json`, `bns_import_mapping.md`) against the active SQLite database (`backend/data/lexindia.db`), `backend/database.py`, FastAPI route handlers (`section_routes.py`, `chapter_routes.py`), backend test suites, and Flutter data models.

### Key Findings
1. **Core Statutory Text Fits Existing `sections` Schema, with Specific Mappings Needed:**
   - Existing columns in `sections` (`act_code`, `section_number`, `heading_en`, `text_en`, `heading_te`, `text_te`, `chapter_number`, `source`) can store the core bilingual BNS section text without truncation.
   - **Critical Compatibility Gap (`translation_status`):** `bns_prepared.json` uses `"translation_status": "supplied"`, whereas `backend/database.py` (`import_sections`, `get_translation_progress`), `backend/tests/test_api.py`, and Flutter (`BnsSectionSummary.hasValidTelugu`, `BnsLanguageSection.isAvailableTelugu`) strictly check for `"translated"`. Importing `"supplied"` verbatim without adaptation would break Telugu visibility in Flutter and report `0 / 358` translated sections.
2. **Existing Database Currently Holds Legacy BNS Data & Official 20-Chapter Structure:**
   - `lexindia.db` currently has **20** canonical BNS chapters (`1–20`, `heading_en` populated, `heading_te = ''`) and **358** legacy-translated BNS sections (`heading_en` currently contains truncated first-sentence snippets rather than clean headings, `text_te` contains legacy machine translations, and Sections `298–302` are linked to Chapter `16`).
   - Switching to the workbook-first structure (19 chapters: `1–15`, `17–20`; Sections `298–302` in Chapter `15`) is structurally valid under the existing `FOREIGN KEY (act_code, chapter_number)` constraint, **provided** BNS rows in `chapters` and `sections` are updated together and existing tests/UI expectations for `20` BNS chapters and non-empty `chapters.heading_en` are addressed.
3. **Zero Support in Current Schema for Workbook-Only Rich Fields:**
   - `chapters` has no columns or child tables for `chapter_name_aliases`, `all_supplied_chapter_names`, `chapter_number_supplied`, or section-level `chapter_name` variations (which affect 9 BNS chapters).
   - `sections` has no columns or child tables for `keywords` / `keywords_raw` (up to 80 keywords / 1,406 chars per section), `related_ipc_sections` / `ipc_original` (including raw anomalies like `'428429'` on Sec 325, `'425,426,427,440.'` on Sec 324, and `'430,'` on Sec 326), or `is_new_provision`.
4. **Code & Contract Issues Discovered:**
   - `backend/database.py` defines `update_section_translation()` three times and queries a non-existent `section_number_int` column on `sections`.
   - `frontend/lib/features/sections/models/chapter.dart` (`ChapterSummary.displayTitle`) and `ExpandableChapterCard` display `'Chapter $chapterNumber: $headingEn'` and do not display `headingTe` or `chapter_name_aliases`.
   - `GET /sections/` does not return `chapter_number`, `keywords`, or `ipc` references and does not search `keywords`.

---

## 2. Files & Artifacts Inspected (Read-Only)

| Category | File / Artifact | Purpose |
|---|---|---|
| **Prepared BNS Data** | `backend/data/laws/bns/prepared/bns_prepared.json` | 358 merged BNS sections (workbook-first) |
| **Prepared BNS Chapters** | `backend/data/laws/bns/prepared/bns_chapters_prepared.json` | 19 workbook chapters (`1–15`, `17–20`) + aliases |
| **Import Mapping Spec** | `backend/data/laws/bns/prepared/bns_import_mapping.md` | Task 1.3 v2.0 mapping specification |
| **Task 1.3 Report** | `backend/data/laws/bns/prepared/bns_task_1_3_workbook_first_chapter_report.md` | Workbook-first chapter structure report |
| **Prepared Issues** | `backend/data/laws/bns/prepared/bns_data_issues.json` | Issues & anomalies inventory |
| **Source Workbook** | `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx` | Primary manual BNS source (`ORIGINAL DATA` sheet) |
| **Canonical BNS JSON** | `backend/data/laws/bns/sections.json`, `chapters.json` | Verified English statutory source |
| **Active SQLite DB** | `backend/data/lexindia.db` | Live database (`4,464,640` bytes) |
| **Backend Code** | `backend/database.py`, `backend/main.py`, `backend/section_routes.py`, `backend/chapter_routes.py` | DB layer, FastAPI app, API routes |
| **Backend Scripts & Tests** | `backend/scripts/database/sync_bns_chapters.py`, `verify_database_integrity.py`, `backend/tests/test_api.py`, `backend/tests/test_unified_bns.py` | Existing migration logic & API contract assertions |
| **Frontend Models & UI** | `frontend/lib/features/sections/models/bns_section.dart`, `chapter.dart`, `section_repository.dart`, `expandable_chapter_card.dart`, `section_detail_screen.dart` | Dart JSON parsers & UI field bindings |

---

## 3. Actual SQLite Database Schema (`backend/data/lexindia.db`)

### A. Integrity & Row Counts (Read-Only Snapshot)
- `PRAGMA integrity_check`: `ok`
- `PRAGMA foreign_key_check`: `[]` (0 violations)
- **Views / Triggers:** None (`0` views, `0` triggers)
- **Tables & Row Counts:**
  - `acts`: **3** rows (`bns`, `bnss`, `bsa`, all `is_active = 1`)
  - `chapters`: **71** rows (`bns`: 20, `bnss`: 39, `bsa`: 12)
  - `sections`: **1,059** rows (`bns`: 358 `'translated'`, `bnss`: 531 `'not_translated'`, `bsa`: 170 `'not_translated'`; `0` NULL `chapter_number` for BNS)
  - `bns_sections` (legacy table): **358** rows (all `'translated'`)

### B. Exact Table Definitions, Constraints & Indexes

#### 1. `acts`
- **Columns:** `act_code TEXT PRIMARY KEY`, `official_title TEXT NOT NULL`, `short_name TEXT NOT NULL`, `enactment_year INTEGER`, `source TEXT`, `is_active INTEGER NOT NULL DEFAULT 1`
- **Indexes:** `sqlite_autoindex_acts_1` (`act_code`)

#### 2. `chapters`
- **Columns:**
  - `act_code TEXT NOT NULL`
  - `chapter_number TEXT NOT NULL`
  - `heading_en TEXT NOT NULL DEFAULT ''`
  - `heading_te TEXT NOT NULL DEFAULT ''`
  - `chapter_order INTEGER`
  - `source TEXT NOT NULL DEFAULT ''`
- **Primary Key:** `(act_code, chapter_number)` (`sqlite_autoindex_chapters_1`)
- **Foreign Keys:** `act_code REFERENCES acts(act_code)`
- **Additional Indexes:** None

#### 3. `sections`
- **Columns:**
  - `act_code TEXT NOT NULL`
  - `section_number TEXT NOT NULL`
  - `heading_en TEXT NOT NULL DEFAULT ''`
  - `text_en TEXT NOT NULL DEFAULT ''`
  - `heading_te TEXT NOT NULL DEFAULT ''`
  - `text_te TEXT NOT NULL DEFAULT ''`
  - `translation_status TEXT NOT NULL DEFAULT 'not_translated'`
  - `chapter_number TEXT` *(nullable)*
  - `source TEXT NOT NULL DEFAULT ''`
  - `updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP`
- **Primary Key:** `(act_code, section_number)` (`sqlite_autoindex_sections_1`)
- **Foreign Keys:**
  - `act_code REFERENCES acts(act_code)`
  - `(act_code, chapter_number) REFERENCES chapters(act_code, chapter_number)`
- **Indexes:**
  - `idx_sections_chapter` ON `sections(act_code, chapter_number)`
  - `idx_sections_translation_status` ON `sections(act_code, translation_status)`

#### 4. `bns_sections` *(Legacy Table)*
- **Columns:** `section_number INTEGER PRIMARY KEY`, `heading_en TEXT NOT NULL DEFAULT ''`, `text_en TEXT NOT NULL DEFAULT ''`, `heading_te TEXT NOT NULL DEFAULT ''`, `text_te TEXT NOT NULL DEFAULT ''`, `translation_status TEXT NOT NULL DEFAULT 'not_translated'`, `source TEXT NOT NULL DEFAULT ''`, `updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP`
- **Indexes:** `idx_bns_translation_status` ON `bns_sections(translation_status)`
- **Note:** Maintained alongside `sections` by `database.py` (`import_sections`, `update_section_translation`). Has no `chapter_number`, `keywords`, or `ipc` columns.

### C. Current BNS Data Inside `lexindia.db` vs. Prepared Workbook Data
- Currently in `sections` (`act_code = 'bns'`):
  - `heading_en` contains legacy snippets like `'Short title, commencement and application.––(1) This Act may be called the Bhar...'` instead of clean canonical headings (`'Short title, commencement and application'`).
  - `heading_te` and `text_te` contain legacy machine translations (`source = 'India Code - Bharatiya Nyaya Sanhita, 2023'`) rather than the authoritative workbook Telugu text.
  - Sections `298–302` have `chapter_number = '16'` (whereas workbook assigns them to `'15'`).
- Currently in `chapters` (`act_code = 'bns'`):
  - Contains 20 canonical chapters (`'1'`–`'20'`) with `heading_en` populated and `heading_te = ''` (empty).

---

## 4. Prepared JSON Field Inventory

### A. `bns_prepared.json` (358 Section Objects)
| Field | JSON Type | Purpose & Provenance |
|---|---|---|
| `act_code` | `string` | Constant `"bns"` |
| `act_name` | `string` | `"Bharatiya Nyaya Sanhita, 2023"` |
| `act_name_te` | `string` | Workbook `చట్టం పేరు`: `"భారతీయ న్యాయ సంహిత-2023"` |
| `section_number` | `string` | `"1"`–`"358"` (preserved as string) |
| `chapter_number` | `string` | Workbook chapter digits (`"1"`–`"15"`, `"17"`–`"20"`) |
| `chapter_number_supplied` | `string` | Workbook `అధ్యాయం_సంఖ్య` (`"అధ్యాయం-1"`, etc.) |
| `chapter_name` | `string` | Workbook section-level `అధ్యాయం_పేరు` (36 distinct values across 19 chapters) |
| `heading_en` | `string` | Canonical `sections.json` English section heading |
| `text_en` | `string` | Canonical `sections.json` complete English statutory text |
| `heading_te` | `string` | Workbook `సెక్షన్_పేరు` (Telugu section heading) |
| `text_te` | `string` | Workbook `వివరణ ` (full Telugu statutory section text) |
| `keywords` | `list[string]` | Parsed deduplicated keyword tokens (2–80 per section; 3,422 total) |
| `keywords_raw` | `string` | Verbatim raw workbook `కీవర్డ్స్ (Search Terms)` cell (max 1,406 chars) |
| `related_ipc_sections` | `list[string]` | Parsed IPC reference tokens (e.g., `["54", "55"]`, `["2-52"]`, `[]`) |
| `ipc_original` | `string \| null` | Raw workbook `పాత IPC సెక్షన్` cell (`.strip()` on Sec 48; `null` on Sec 358) |
| `is_new_provision` | `bool` | `true` for 15 new BNS provisions (`కొత్త సెక్షన్` / `క్రొత్తగా చేర్చబడింది`) |
| `translation_status` | `string` | `"supplied"` across all 358 records |
| `source` | `string` | `"DATA for BNS APP mainworkbook.xlsx"` |
| `official_chapter_number_ref` | `string` | Internal-only reference from canonical `sections.json` |
| `official_chapter_name_ref` | `string` | Internal-only reference from canonical `chapters.json` |
| `official_chapter_reference_source` | `string` | Internal-only citation (`source.pdf` & `chapters.json`) |

### B. `bns_chapters_prepared.json` (19 Chapter Objects: `"1"`–`"15"`, `"17"`–`"20"`)
| Field | JSON Type | Purpose & Provenance |
|---|---|---|
| `act_code` | `string` | `"bns"` |
| `chapter_number` | `string` | Workbook chapter digits (`"1"`–`"15"`, `"17"`–`"20"`) |
| `chapter_number_supplied` | `string` | `"అధ్యాయం-1"`–`"అధ్యాయం-15"`, `"అధ్యాయం-17"`–`"అధ్యాయం-20"` |
| `chapter_name` | `string` | Primary workbook name (first encountered) |
| `chapter_name_aliases` | `list[string]` | Other distinct workbook names (`[]` if single name) |
| `all_supplied_chapter_names` | `list[string]` | Full ordered set of distinct workbook names |
| `primary_name_selection_rule` | `string` | `"first_encountered_workbook_chapter_name"` |
| `has_multiple_names` | `bool` | `true` for 9 chapters with 2–4 distinct names |
| `section_start`, `section_end` | `string` | Workbook chapter section bounds |
| `section_count` | `int` | Count of sections assigned by workbook |
| `sections` | `list[string]` | Ordered section numbers in chapter |
| `official_chapter_number` | `string \| null` | Internal-only ref (`null` when workbook spans 2 official chapters) |
| `official_chapter_name` | `string \| null` | Internal-only ref (`null` when workbook spans 2 official chapters) |
| `official_chapter_references` | `list[object]` | Internal-only breakdown of official chapters mapped by section range |
| `official_chapter_reference_source` | `string` | Internal-only citation |

---

## 5. Field-by-Field Compatibility Matrix

| Prepared Field | Target / Concept | Classification | Notes & Compatibility Detail |
|---|---|---|---|
| `act_code` (`"bns"`) | `acts.act_code`, `chapters.act_code`, `sections.act_code` | **Already supported by the existing schema** | `'bns'` row already exists in `acts` (`is_active = 1`). |
| `act_name` | `acts.official_title` | **Already supported by the existing schema** | Matches `"Bharatiya Nyaya Sanhita, 2023"` in `acts`. |
| `act_name_te` | Telugu act name | **Requires a new column** *(or **Retained in JSON without DB change**)* | `acts` table has no `official_title_te` column; constant across all 358 BNS records. |
| `section_number` | `sections.section_number` | **Already supported by the existing schema** | `TEXT` PK supports `"1"`–`"358"` as strings. Legacy `bns_sections.section_number` is `INTEGER` (safe for BNS 1–358, not alphanumeric). |
| `chapter_number` (workbook) | `chapters.chapter_number`, `sections.chapter_number` | **Supported through an existing field with no information loss** | `TEXT` supports `"1"`–`"15"`, `"17"`–`"20"`; existing BNS DB data must be replaced/re-linked from 20 official chapters to 19 workbook chapters. |
| `chapter_number_supplied` (`అధ్యాయం-1`) | Workbook chapter label | **Requires a new column** *(or derivable/retained in JSON)* | No existing column on `chapters` or `sections`. |
| `chapter_name` (chapter-level primary) | `chapters.heading_te` | **Supported through an existing field with no information loss** | Maps cleanly to `chapters.heading_te`. Note: `chapters.heading_en` requires careful policy handling (see Section 6). |
| `chapter_name_aliases` / `all_supplied_chapter_names` | Chapter-level alias names | **Requires a new column** or **Requires a related table** + **Requires an API response-model adjustment** | Existing `chapters` holds only a single `heading_te`. Cannot preserve 17 non-primary aliases without schema + API updates. |
| `chapter_name` (section-level on `bns_prepared.json`) | Section-level workbook topic name | **Requires a new column** *(on `sections`)* | 9 chapters vary `chapter_name` per section; storing only on `chapters` loses section-level distinctions (e.g., `"వివాహ సంబంధిత నేరాలు"` vs `"మహిళలు & పిల్లలు"` in Ch 5). |
| `heading_en` | `sections.heading_en` | **Already supported by the existing schema** | Importing clean `sections.json` headings fixes the truncated snippets currently in `lexindia.db`. |
| `text_en` | `sections.text_en` | **Already supported by the existing schema** | Full English statutory text fits in `TEXT` with zero truncation. |
| `heading_te` | `sections.heading_te` | **Already supported by the existing schema** | Replaces legacy machine translations with authoritative workbook headings. |
| `text_te` | `sections.text_te` | **Already supported by the existing schema** | Replaces legacy translations with verbatim workbook Telugu statutory text. |
| `keywords` & `keywords_raw` | Section search keywords | **Requires a new column** *(or **Requires a related table** / FTS5)* + **Requires an API response-model adjustment** | No `keywords` storage or search exists in `lexindia.db` or `section_routes.py`. |
| `ipc_original` | Raw workbook IPC string | **Requires a new column** | No IPC column exists in `sections` or `bns_sections`. Essential to preserve raw values (`425,426,427,440.`, `428429`, `430,`). |
| `related_ipc_sections` | Structured IPC section tokens | **Requires a new column** *(JSON array)* or **Requires a related table** + **Requires an API response-model adjustment** | Must expose IPC section numbers only (not descriptions) in future UI. |
| `is_new_provision` | New BNS section indicator | **Requires a new column** *(or derivable from `ipc_original`)* + **Requires an API response-model adjustment** | Distinguishes the 15 intentionally new provisions (`కొత్త సెక్షన్` / `క్రొత్తగా చేర్చబడింది`) from Sec 358 (`null`). |
| `translation_status` (`"supplied"`) | `sections.translation_status` | **Requires further investigation** *(and/or status mapping to `"translated"`)* | `database.py`, `test_api.py`, and Flutter `bns_section.dart` hardcode `"translated"`. Needs explicit mapping or code updates. |
| `source` | `sections.source`, `chapters.source` | **Already supported by the existing schema** | `"DATA for BNS APP mainworkbook.xlsx"` fits directly. |
| `official_chapter_*_ref` | Internal legal reference | **Could be retained in JSON without a database schema change** | Internal-only metadata; must not override workbook display fields. |

*(Import mapping accuracy note: `bns_import_mapping.md` v2.0 accurately reflects the Task 1.3 JSON schema, except its `bns_prepared.json` table maps `chapter_name -> chapters.heading_te` while noting section-level preservation — clarifying that section-level `chapter_name` needs a column on `sections` if preserved in SQLite.)*

---

## 6. Workbook Chapter Compatibility Findings

1. **19 Chapters (`1–15`, `17–20`) & Sections `298–302`:**
   - The existing SQLite composite primary key `(act_code, chapter_number)` and `FOREIGN KEY (act_code, chapter_number) REFERENCES chapters(act_code, chapter_number)` impose **no structural restriction** against 19 BNS chapters or omitting Chapter `'16'`.
   - Sections `298–302` can reference `chapter_number = '15'` (`మతపరమైన నేరాలు`) as long as `('bns', '15')` exists in `chapters` and `('bns', '16')` is removed from `chapters` after updating Sections `298–302` away from `'16'`.
2. **Conflict with Existing `chapters.heading_en` and Flutter UI (`ChapterSummary`):**
   - Currently, `lexindia.db` stores official English titles in `chapters.heading_en` (e.g., Ch 15 = `'OF OFFENCES AFFECTING THE PUBLIC HEALTH...'`) and `''` in `chapters.heading_te`.
   - Meanwhile, Flutter (`frontend/lib/features/sections/models/chapter.dart` line 29 and `expandable_chapter_card.dart` line 77) renders **only** `'Chapter ${chapter.chapterNumber}: ${chapter.headingEn}'` and ignores `headingTe`!
   - Under workbook-first policy:
     - Retaining old official `heading_en` values in `chapters` would produce **false pairings** on Chapters 6–15 (e.g., Chapter 15 would show *"Public Health..."* in English for Sections 298–302, which are Religious Offences!).
     - Clearing `heading_en` to `''` without updating Flutter's `ChapterSummary` / `ExpandableChapterCard` would display blank titles (`"Chapter 1: "`).
3. **Alias & Section-Level Chapter Name Loss Risk:**
   - `chapters` cannot hold `chapter_name_aliases` (17 non-primary Telugu names across Chapters 3, 4, 5, 6, 7, 13, 17, 18, 19) or `all_supplied_chapter_names` (36 total distinct names) in its current schema.
   - Because Chapters 12 (`203–205`) and 13 (`206–269`) share the exact same primary `chapter_name` (`"ప్రభుత్వ సేవకుల ధిక్కరణ"`), any UI must display `chapter_number` (or `chapter_number_supplied`) alongside `chapter_name` to prevent ambiguous chapter cards.

---

## 7. Keywords & IPC Compatibility Findings

1. **No Existing Storage or Search Support:**
   - Neither `sections` nor `bns_sections` has columns for keywords or IPC references.
   - `section_routes.py` (`GET /sections/?search=...`) searches only `heading_en`, `heading_te`, `text_en`, `text_te`. Workbook keywords (3,422 bilingual search terms, up to 80 terms / 1,406 chars on Section 2) are currently completely unsearchable in SQLite/API.
2. **Preservation of Raw IPC Anomalies:**
   - Inspecting the actual workbook (`ORIGINAL DATA`) confirmed these exact raw values that **must not** be silently altered or discarded:
     - Sec `324`: `'425,426,427,440.'` (missing comma spacing + trailing period)
     - Sec `325`: `428429` (stored as a single 6-digit integer `428429` in Excel; the only numeric IPC value > 511 in the dataset, likely missing a separator between `428` and `429`)
     - Sec `326`: `'430,'` (trailing comma)
     - Sec `47`, `80`, `85`, `86`: internal spaces (`'108 A'`, `'304 B'`, `'498 A'`)
     - Sec `73`: subsection format (`'228A(3)'`)
     - Sec `2`, `3`, `334`: range strings (`'2 నుండి 52'`, `'6 నుండి 52'`, `'461 TO 462'`)
     - 15 intentional new provisions (`కొత్త సెక్షన్` / `క్రొత్తగా చేర్చబడింది`, Sec 48 with trailing space in raw cell) and 1 blank cell (Sec 358).
   - Storing **both** `ipc_original TEXT` (verbatim raw cell value) and `related_ipc_sections` (structured array / child rows) guarantees zero information loss while enabling clean section-number-only display (with no IPC descriptions).
   - **Important note on `Sec 325` (`428429`):** Because `related_ipc_sections` currently holds `["428429"]`, displaying `related_ipc_sections` directly to end users would show `"428429"` unless reviewed/clarified with the data owner prior to UI display.

---

## 8. API Compatibility Findings

| Endpoint | Current Behavior (`section_routes.py` / `chapter_routes.py`) | Compatibility with Workbook-First BNS Data |
|---|---|---|
| **`GET /sections/`** | Returns `{total, page, page_size, total_pages, sections: [{section_number, heading_en, text_en, heading_te, text_te, translation_status}]}`. Searches only `heading_en/te` & `text_en/te`. | **Compatible for core fields**, **except**: (1) `translation_status="supplied"` breaks Flutter's `hasValidTelugu` check (`== 'translated'`); (2) does not search `keywords` or `related_ipc_sections`; (3) does not expose `chapter_number`, `keywords`, or IPC fields. |
| **`GET /sections/{section_number}`** | Runs `SELECT s.*, c.heading_en AS chapter_heading_en, c.heading_te AS chapter_heading_te FROM sections s LEFT JOIN chapters c ...` + prev/next calculation. | **Partially compatible:** `SELECT s.*` automatically returns any new columns added to `sections`, which **requires** deserialization in Python if JSON-encoded strings (for `keywords`/`related_ipc_sections`) are stored, so API returns JSON arrays rather than raw JSON strings. Returns `chapter_heading_te` from `chapters`, not section-level `chapter_name` or aliases. |
| **`GET /sections/{section_number}/language/{language}`** | Returns `{section_number, language, heading, text}` (+ `translation_status` for `'te'`). | **Compatible except `translation_status`:** Flutter `BnsLanguageSection.isAvailableTelugu` requires `translation_status == 'translated'`. |
| **`GET /chapters/`** | Returns `{act, total, chapters: [{act_code, chapter_number, heading_en, heading_te, chapter_order, source}]}` ordered by `chapter_order ASC, CAST(chapter_number AS INTEGER)`. | **SQL gap handling works**, **but**: (1) returns `19` chapters instead of `20`, breaking existing `test_list_chapters_endpoint` (`assert data["total"] == 20`); (2) does not return `chapter_name_aliases`, `all_supplied_chapter_names`, `chapter_number_supplied`, `section_count`, or `section_range`; (3) `heading_en` mismatch/blank breaks Flutter's `ChapterSummary.displayTitle`. |
| **`GET /chapters/{chapter_number}`** | Returns chapter metadata + `sections: [{section_number, heading_en, heading_te, translation_status}]` + `total_sections`. | **Compatible with `15` / `404` on `16`:** `GET /chapters/15?act=bns` will return Sections `298–302`; `GET /chapters/16?act=bns` will return `404` (desired under workbook-first); does not return aliases. |

*(No Pydantic response models are used in `section_routes.py` or `chapter_routes.py`; endpoints return plain Python `dict`s constructed directly from `sqlite3.Row`.)*

---

## 9. Data-Loss & Regression Risks

1. **Silent Loss of Chapter Aliases & Section-Level Subheadings:** Importing only `chapter_name` into `chapters.heading_te` discards 17 chapter-name aliases and all section-level chapter-name transitions across 9 chapters.
2. **Silent Loss of Keywords & IPC Cross-References:** Existing `sections` table drops `keywords`, `keywords_raw`, `related_ipc_sections`, `ipc_original`, and `is_new_provision` if imported as-is.
3. **`translation_status = "supplied"` Breaking Telugu Display:** Directly writing `"supplied"` into `sections.translation_status` causes Flutter to treat all 358 BNS sections as untranslated (`isMissingTelugu == true`) and `GET /sections/translation/progress` to return `0 / 358`.
4. **Silent Overwrite Protection in `database.py`:** `import_sections()` only accepts incoming Telugu if `has_telugu(heading_te) and has_telugu(text_te)` AND does not downgrade `'translated'` to `'supplied'` — in fact, lines 946–950 would preserve old `translation_status = 'translated'` while replacing `heading_te`/`text_te` if `incoming_status == 'supplied'`! Furthermore, `BNS_LEGACY_JSON_PATH` in `database.py` still points to `sections_legacy_translations.json`, and `initialize_database()` / `migrate_bns_to_sections()` still interact with legacy `bns_sections`.
5. **Misaligned `chapters.heading_en`:** Leaving existing official `heading_en` strings on BNS `chapters` 6–15 while assigning workbook sections to `1–15` creates contradictory English/Telugu chapter headers (e.g., Chapter 15 showing Public Health in English and Religious Offences in Telugu).
6. **Trailing Space Normalization Note:** In Task 1, 102 workbook `అధ్యాయం_పేరు` cells, 3 `సెక్షన్_పేరు` cells, and Sec 48's `పాత IPC సెక్షన్` had trailing Excel spaces `.strip()`-ed (while `text_te`, `keywords_raw`, and internal spacing were preserved verbatim).

---

## 10. Recommended Minimal Integration Design (Recommendations Only)

### Design Principles
- Keep BNSS (`531` sections, `39` chapters) and BSA (`170` sections, `12` chapters) completely unaffected.
- Preserve 100% of workbook source values without loss.
- Maintain backward compatibility for existing API consumers and Flutter models.

### Option Comparison

| Dimension | Option A: Minimal Additive Columns (JSON Strings on Existing Tables) | Option B: Normalized Child Tables (`chapter_aliases`, `section_keywords`, `section_ipc_refs`) |
|---|---|---|
| **Preservation of source data** | **Full** (`keywords_raw`, `keywords_json`, `ipc_original`, `related_ipc_json`, `chapter_aliases_json`, `section_chapter_name`) | **Full** (plus relational normalization) |
| **BNSS / BSA compatibility** | **High** — nullable/`DEFAULT ''` columns leave all BNSS & BSA rows untouched | **High** — child tables simply have 0 rows for BNSS/BSA until populated |
| **Schema complexity** | **Minimal** — 0 new tables, ~7 additive `ALTER TABLE` columns | **Moderate** — 2–3 new tables + foreign keys + join queries |
| **API backward compatibility** | **High** — existing keys untouched; new fields added optionally in Python | **High** — requires extra joins or batch queries in routes |
| **Future translation & search** | Good with SQLite `LIKE` / FTS5 virtual table over `keywords_raw` | Excellent for exact IPC reverse-lookup (`WHERE ipc_section = '302'`) and FTS5 |

### Recommended Minimal Viable Path: **Hybrid (Minimal Additive Columns + Optional Lightweight IPC Lookup)**
1. **`chapters` table (additive columns, nullable/defaulted so BNSS/BSA remain intact):**
   - `chapter_number_supplied TEXT NOT NULL DEFAULT ''` (e.g., `"అధ్యాయం-1"`)
   - `heading_te_aliases TEXT NOT NULL DEFAULT '[]'` *(JSON array of non-primary aliases)*
   - `all_supplied_names TEXT NOT NULL DEFAULT '[]'` *(JSON array of all distinct workbook names)*
   - Populate `chapters.heading_te` with workbook primary `chapter_name`; set `chapters.heading_en` per explicit decision (empty `''` with Flutter fallback to `headingTe`, or explicitly handled in UI), and remove BNS Chapter `'16'` row (`chapters` for BNS = 19 rows: `'1'`–`'15'`, `'17'`–`'20'`).
2. **`sections` table (additive columns, nullable/defaulted):**
   - `chapter_name_te TEXT NOT NULL DEFAULT ''` *(preserves section-level workbook `chapter_name` across the 9 multi-name chapters)*
   - `keywords_json TEXT NOT NULL DEFAULT '[]'` *(parsed deduplicated list)*
   - `keywords_raw TEXT NOT NULL DEFAULT ''` *(verbatim raw cell; also searchable via `LIKE` or future FTS5)*
   - `related_ipc_json TEXT NOT NULL DEFAULT '[]'` *(parsed IPC section numbers list)*
   - `ipc_original TEXT` *(nullable; verbatim raw cell value including `'425,426,427,440.'`, `'428429'`, `'430,'`)*
   - `is_new_provision INTEGER NOT NULL DEFAULT 0`
   - `data_provenance TEXT NOT NULL DEFAULT ''` *(or store `"supplied"` here while keeping `translation_status = 'translated'` for backward compatibility with Flutter and `get_translation_progress()`)*
3. **API Serialization Adjustments (for future integration task):**
   - Keep existing response keys intact; add `keywords` (parsed `list[str]`), `related_ipc_sections` (parsed `list[str]`), `ipc_original`, `is_new_provision`, and `section_chapter_name` to `GET /sections/{section_number}` (and optionally `GET /sections/`).
   - Extend `GET /sections/?search=` to also match `keywords_raw LIKE ?` and `ipc_original LIKE ?` (or exact IPC token lookup).
   - Add `chapter_name_aliases`, `all_supplied_chapter_names`, and `chapter_number_supplied` (parsed lists/strings) to `GET /chapters/` and `GET /chapters/{chapter_number}`.
4. **Retain in JSON Only (No DB Change Needed):**
   - `official_chapter_number_ref`, `official_chapter_name_ref`, `official_chapter_reference_source`, `primary_name_selection_rule`, `act_name_te`.

---

## 11. Unresolved Questions Requiring Explicit Decision Before Integration

1. **`translation_status` Strategy:** Should DB integration store `"translated"` in `sections.translation_status` (preserving compatibility with `database.py`, `test_api.py`, and Flutter `hasValidTelugu`) while recording `"supplied"` in a separate provenance column, OR update backend + tests + Flutter to accept both `"translated"` and `"supplied"`?
2. **`chapters.heading_en` Policy for BNS:** Under workbook-first (where the workbook provides Telugu chapter names only and chapters 6–15 differ from official BNS), should `chapters.heading_en` for BNS be set to `''` (requiring Flutter `ChapterSummary` / `ExpandableChapterCard` to display `headingTe` when `headingEn` is empty or when `act == 'bns'`) rather than keeping misaligned official English titles?
3. **Section 325 IPC Value (`428429`):** Confirm whether `related_ipc_sections` should retain `["428429"]` verbatim or whether an editorial review of the Excel cell (`428429` -> likely `428, 429`) will be done in the source workbook before UI display.
4. **Legacy `bns_sections` Table & `sections_legacy_translations.json`:** Confirm whether legacy `bns_sections` should also be updated with workbook Telugu text or frozen/deprecated, and fix the duplicate `update_section_translation` definitions (referencing missing `section_number_int`) in `backend/database.py`.
5. **Existing API Test Assertions:** `backend/tests/test_api.py` (`test_list_chapters_endpoint`, `test_get_chapter_detail_endpoint`) asserts `20` BNS chapters and Chapter `20` as `REPEAL AND SAVINGS` at index `19`. Under workbook-first (19 chapters, Chapter 16 absent), those test assertions will need updating during integration.
6. **Duplicate Directory Cleanup:** `backend/data/bns/` still contains the Task 1 duplicate `prepared/` folder and awaits separate approval for deletion.

---

## 12. Final Confirmation & Non-Interference Verification

It is explicitly confirmed that **no source files, prepared JSONs, SQLite database records/schema, backend API contracts, tests, BNSS/BSA datasets, or frontend files were modified** during Task 1.4. Only this report file (`backend/data/laws/bns/prepared/bns_task_1_4_database_compatibility_report.md`) was created.

*(Post-report verification hashes and checks are executed immediately after saving this file and reported in the completion summary.)*
