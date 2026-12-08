# Task 2.1 — Reusable Excel-to-Telugu Importer Implementation Report

**Date:** 2026-12-03  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Execution Mode:** Code, Proposed Schema Migration Script, and Isolated Tests Only  
**Real Database (`backend/data/lexindia.db`):** **UNTOUCHED** (`745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f`)

---

## 1. Files Created and Modified

### Modified Files
1. `backend/database.py`
   - Fixed the `update_section_translation()` defect (removed duplicate definitions and replaced non-existent `section_number_int` query with Python `isdigit()` check).

### Created Files
2. `backend/scripts/database/workbook_profiles.py`
   - Configurable `WorkbookMappingConfig` dataclass, `BNS_WORKBOOK_PROFILE`, generic `build_generic_act_profile()` factory for BNSS/BSA, and `load_profile_from_json()` loader.
3. `backend/scripts/database/import_telugu_workbook.py`
   - Reusable preview-first Excel-to-Telugu importer supporting configurable Act codes, sheets, header aliases, strict duplicate/ambiguous/missing header detection, verbatim cell preservation (including whitespace), row-order-independent numeric/alphanumeric matching, Telugu Unicode validation, Section 325 IPC override (`["428", "429"]` with `ipc_original = "428429"`), optional chapter sync, legacy `bns_sections` mirroring, English immutability checks, and transactional rollback.
4. `backend/scripts/database/migrate_workbook_schema.py`
   - Prepared (unexecuted) minimal additive migration script adding 3 columns to `chapters` and 7 columns to `sections` idempotently.
5. `backend/tests/test_workbook_importer.py`
   - Focused isolated-database unit & integration tests (9 new tests covering `update_section_translation()` and the full workbook importer).
6. `backend/data/laws/bns/prepared/task_2_1_importer_implementation_report.md`
   - This implementation report.

---

## 2. Translation Update Defect (`database.py`) & Fix

### Defect Identified
- `backend/database.py` defined `update_section_translation()` **three times** identically (lines 193, 1056, and 1146).
- All three definitions queried `SELECT section_number, section_number_int, translation_status FROM sections ...`, referencing a non-existent `section_number_int` column on `sections` (`sqlite3.OperationalError: no such column: section_number_int`).
- Existing callers (`translate_law.py`) worked around this by using a local `update_database_section()` helper instead of calling `database.update_section_translation()`.

### Fix Applied
- Consolidated to **one** canonical `update_section_translation()` implementation in `backend/database.py`.
- Updated query to `SELECT section_number, translation_status FROM sections WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))`.
- Computed `sec_num_int = int(exact_num_str) if str(exact_num_str).isdigit() else None` in Python so numeric BNS rows mirror cleanly to `bns_sections` while alphanumeric BNS rows (e.g., `'107A'`) and BNSS/BSA rows succeed without error.
- Verified with 3 focused tests in `backend/tests/test_workbook_importer.py`.

---

## 3. Test Results & Dry-Run Verification

### A. Full Pytest Suite (`pytest backend/tests/ -v`)
- **Result:** **68 passed** (`59` existing tests + `9` new tests in `test_workbook_importer.py`) in `8.89s`.
- **New Tests Verified on Isolated DB Copies:**
  - `test_update_section_translation_numeric_bns_and_legacy_sync` — PASS
  - `test_update_section_translation_alphanumeric_bns_no_section_number_int_error` — PASS
  - `test_update_section_translation_bnss_does_not_touch_legacy_and_missing_raises` — PASS
  - `test_custom_headers_and_json_profile_for_bnss_and_bsa` — PASS (shuffled rows, JSON profile, approval gate, English immutability, cross-act isolation)
  - `test_missing_required_columns_raises` — PASS
  - `test_ambiguous_and_duplicate_headers_raise` — PASS
  - `test_telugu_unicode_validation_and_duplicate_and_unmatched` — PASS (alphanumeric `107A` + whitespace + duplicate + non-Telugu + unknown section)
  - `test_real_bns_workbook_preview_and_isolated_apply` — PASS (full real BNS workbook migrated & imported on isolated DB: 358 sections, 19 chapters, no Chapter 16, Secs 298–302 in Ch 15, Sec 325 `ipc_original="428429"` & `["428", "429"]`, exact trailing/internal whitespace preserved, English unchanged, BNSS/BSA unchanged)
  - `test_transaction_rollback_on_failure` — PASS

### B. Read-Only Dry-Run Previews Against `lexindia.db`
- `migrate_workbook_schema.py` (dry-run): Planned 3 `ALTER TABLE chapters` + 7 `ALTER TABLE sections` statements; 0 writes executed.
- `import_telugu_workbook.py --act bns` (preview):
  - Parsed rows: **358** | Sections to update: **358** | Unmatched: **0** | Missing: **0**
  - Workbook chapters: **19** (`1–15`, `17–20`; Chapter `16` absent)
  - Section-to-chapter diffs vs current DB: **105** (Sections `126–146`, `168`, `176–177`, `198–202`, `227–269`, `270–297`, `298–302`)
  - Validation Errors: **0** | Warnings: **114** (9 conflicting chapter names + 105 chapter assignment diffs)

---

## 4. Proposed Schema Changes (`migrate_workbook_schema.py`)

Prepared as an idempotent additive migration (not yet executed on `lexindia.db`):

### `chapters` Table (+3 columns)
- `chapter_number_supplied TEXT NOT NULL DEFAULT ''`
- `heading_te_aliases TEXT NOT NULL DEFAULT '[]'`
- `all_supplied_chapter_names TEXT NOT NULL DEFAULT '[]'`

### `sections` Table (+7 columns)
- `chapter_name_te TEXT NOT NULL DEFAULT ''`
- `keywords_json TEXT NOT NULL DEFAULT '[]'`
- `keywords_raw TEXT NOT NULL DEFAULT ''`
- `related_ipc_json TEXT NOT NULL DEFAULT '[]'`
- `ipc_original TEXT`
- `is_new_provision INTEGER NOT NULL DEFAULT 0`
- `translation_provenance TEXT NOT NULL DEFAULT ''`

**Compatibility:** All columns are additive with safe defaults (`''`, `'[]'`, `0`, `NULL`), preserving 100% compatibility with existing BNSS (531 sections, 39 chapters) and BSA (170 sections, 12 chapters) records and creating zero separate translation tables.

---

## 5. Legacy `bns_sections` Usage Findings

- **Where `bns_sections` is used:**
  - `backend/database.py`: `create_tables()`, `migrate_bns_to_sections()`, `verify_bns_migration()`, `import_sections()`, and `update_section_translation()`.
  - `backend/scripts/translation/translate_law.py`: mirrors numeric BNS updates to `bns_sections` (`line 255–265`).
  - `backend/scripts/database/sync_bns_chapters.py`, `sync_bsa.py`, `verify_database_integrity.py`, and `backend/tests/test_migration.py`: assert `bns_sections` remains intact with 358 numeric rows.
- **Where `bns_sections` is NOT used:**
  - FastAPI routes (`section_routes.py`, `chapter_routes.py`) and Flutter frontend read exclusively from `sections`, `chapters`, and `acts`.
- **Importer Synchronization Behavior:**
  - `import_telugu_workbook.py` preserves `bns_sections` (does not drop it) and mirrors `heading_te`, `text_te`, `translation_status = 'translated'`, `source`, and `updated_at` for numeric BNS sections only (never inserting BNSS, BSA, or alphanumeric sections, and never altering `heading_en`/`text_en`).

---

## 6. BNS Chapter Display Compatibility Findings (Decision #4)

Per Decision #4: *"BNS chapter cards display English titles only; the opened chapter displays its supplied Telugu name."*
1. **Current `chapters.heading_en` Misalignment Risk on Chapters 6–15:**
   - Because `import_telugu_workbook.py` never fabricates or overwrites English titles, BNS `chapters.heading_en` in `lexindia.db` currently holds the canonical official BNS chapter headings (`chapters.json`).
   - Under the 19-chapter workbook structure, **Chapters 6–15** have shifted section boundaries compared to canonical BNS — most notably, workbook **Chapter 15** (`మతపరమైన నేరాలు`, Sections `298–302`) corresponds to canonical **Chapter 16** (*Of Offences Relating to Religion*), whereas `lexindia.db` currently stores `"OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS"` in `chapters('bns', '15').heading_en`! Similarly, workbook Chapter 14 (`270–297`) currently has `heading_en = "OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE"`.
2. **Current Flutter UI Behavior (`ChapterSummary` / `ExpandableChapterCard`):**
   - `frontend/lib/features/sections/models/chapter.dart` (`ChapterSummary.displayTitle`) and `expandable_chapter_card.dart` currently render `'Chapter ${chapter.chapterNumber}: ${chapter.headingEn}'` on the chapter card and do **not** render `headingTe` or `heading_te_aliases` when a chapter is expanded.
   - Because Task 2.1 forbids modifying Flutter or API contracts, no frontend/API edits were made; these UI and `heading_en` label updates are flagged below for explicit approval prior to integration.
3. **Existing BNS `heading_en` in `sections` Table:**
   - Separate from chapters, `lexindia.db` `sections` (`act_code='bns'`) currently holds legacy first-sentence snippets in `heading_en` (from `sections_legacy_translations.json`) rather than clean titles from `sections.json`.

---

## 7. Confirmation of Non-Interference

Verified via SHA-256 checksums and SQLite read-only `PRAGMA` checks that **all real database and source files remain 100% unchanged**:
- `backend/data/lexindia.db`: `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` (`PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`)
- `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`: `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c`
- `backend/data/laws/bns/sections.json`: `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79`
- `backend/data/laws/bns/chapters.json`: `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1`
- `backend/data/laws/bns/prepared/bns_prepared.json`: `ef6baa690b47b554b0487204133d7d2c19b3ca4d062156ec2a4ff852b799f106`
- `backend/data/laws/bns/prepared/bns_chapters_prepared.json`: `1c14ff17ff7e8ea52fc626c6d1af8c7cc2c2f314dfd382734da33adc25c2633c`
- No API routes or Flutter files were modified.

---

## 8. Remaining Issues Requiring Approval Before Live Integration

1. **Approval to Run Schema Migration & BNS Workbook Import:** Explicit approval to execute `migrate_workbook_schema.py --apply --confirm` and `import_telugu_workbook.py --act bns --apply --confirm` on `backend/data/lexindia.db` (with automatic backup).
2. **English `chapters.heading_en` Labels for Workbook Chapters 6–15:** Confirm what English card titles should appear on `chapters.heading_en` for BNS Chapters `6–15` (especially Chapter `14` [`270–297`] and Chapter `15` [`298–302`]) so English chapter cards do not mislabel the workbook's shifted chapter sections.
3. **BNS `sections.heading_en` Cleanup:** Confirm whether a separate approved step should also refresh BNS `sections.heading_en` in `lexindia.db` from canonical `sections.json` (fixing the legacy first-sentence snippets currently stored in `heading_en`).
4. **API & Flutter Updates (Subsequent Task):** Approval to update `chapter_routes.py` / `section_routes.py` (to expose `heading_te_aliases`, `keywords`, `related_ipc_sections`, `ipc_original`, `is_new_provision`), update `backend/tests/test_api.py` (`total == 19` BNS chapters), and update Flutter `ExpandableChapterCard` to display the opened chapter's supplied Telugu name.
5. **Duplicate `backend/data/bns/` Directory Cleanup:** Still awaiting separate approval to remove.
