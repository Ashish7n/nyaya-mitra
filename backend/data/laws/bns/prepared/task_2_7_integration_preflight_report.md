# BNS Task 2.7 — Integration Preflight Report (Read-Only)

**Date:** 2026-12-06  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Authoritative Replacement Workbook:** `backend/data/laws/bns/DATA for BNS APP mainworkbook 05.12.2026.xlsx` (`ORIGINAL DATA`)  
**Verified Workbook SHA-256:** `c245d458a64358f1beef1bcd05060b3f039b0607fa5f015004985d835d34011f` *(exact match)*  
**Current Database (`backend/data/lexindia.db`) SHA-256:** `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` *(unchanged)*

---

## 1. Existing Implementation Assessment

### A. SQLite Database & Baseline Backup
- **Live Database (`backend/data/lexindia.db`):** Currently holds the clean pre-workbook baseline restored in Task 2.6 (`PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`).
  - Schema: Original unmigrated tables (`acts`, `chapters` [`6` columns], `sections` [`10` columns], legacy `bns_sections` [`8` columns]).
  - Counts: `acts = 3`; BNS `358` sections / `20` chapters (`1–20`, empty `chapters.heading_te`); BNSS `531` sections / `39` chapters; BSA `170` sections / `12` chapters; `bns_sections = 358`.
  - All `20` BNS `chapters.heading_en` titles in `lexindia.db` already match canonical `bns/chapters.json` (Chapters `14`, `15`, and `16` are intact in the restored baseline).
- **Pre-Workbook Baseline Backup:** `backend/data/backups/lexindia_before_bns_import_20261204_213026.db` (`SHA-256: e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3`) is preserved intact.

### B. Schema Migration & Workbook Importer (`backend/scripts/database/`)
- **`migrate_workbook_schema.py`:** Idempotent, transaction-safe additive migration (`CHAPTER_ADDITIVE_COLUMNS` + `SECTION_ADDITIVE_COLUMNS`). Dry-run plan against current restored `lexindia.db` requires all `10` additive columns (`3` on `chapters`, `7` on `sections`).
- **`workbook_profiles.py`:** **Not yet aligned with the replacement workbook:**
  - `build_bns_profile()` points to missing `DATA for BNS APP mainworkbook.xlsx` instead of `DATA for BNS APP mainworkbook 05.12.2026.xlsx`.
  - `build_bns_profile()` still sets `exclude_chapters={"16"}`, which would raise `5` `EXCLUDED_CHAPTER` errors on the replacement workbook's restored Chapter `16` (`298–302`).
- **`import_telugu_workbook.py`:** Reuses preview-first architecture, preserves verbatim cell values and whitespace, preserves primary heading = first encountered (`heading_te`) and secondary headings (`heading_te_aliases`), links each section to its exact `chapter_name_te`, keeps English `heading_en`/`text_en` immutable, keeps BNSS/BSA untouched, and handles Section `325` (`428429` → `["428", "429"]`).
  - **One importer parsing bug found in dry-run:** `parse_ipc_references()` only checks `కొత్త`/`క్రొత్త` (`is_new_provision`), so Section `358`'s newly populated `పాత IPC సెక్షన్ = 'వర్తించదు '` was misclassified as `related_ipc_sections = ["వర్తించదు"]` instead of `[]`.
- **`verify_database_integrity.py`:** Already expects `20` BNS chapters (`1–20`), `358` BNS sections, `531` BNSS sections, `170` BSA sections, and `358` legacy `bns_sections`.

### C. FastAPI Routes (`backend/chapter_routes.py`, `backend/section_routes.py`)
- Both routers already guard against missing columns via `PRAGMA table_info`, normalize `section_number`/`chapter_number`, parse JSON lists safely, expose `heading_te`, `chapter_name_aliases`, `all_supplied_chapter_names`, `chapter_number_supplied`, `chapter_name_te`, `keywords`, `related_ipc_sections`, `ipc_original`, `is_new_provision`, `chapter_heading_en`, `chapter_heading_te`, `previous_section_number`, `next_section_number`, and strip internal DB-only columns (`keywords_json`, `keywords_raw`, `related_ipc_json`, `translation_provenance`).
- **Minor enhancement needed for section-grouped multi-heading display:** `GET /chapters/{chapter_number}` already includes `chapter_name_te` on each item in `sections[]`, but neither `GET /chapters/` nor `GET /chapters/{chapter_number}` explicitly emits pre-grouped heading-to-section-range associations (`heading_te` + section ranges/numbers) in occurrence order.

### D. Flutter Application (`frontend/lib/...`)
- Models (`ChapterSummary`, `ChapterDetail`, `BnsSectionSummary`, `BnsSectionDetail`), `SectionRepository`, `ExpandableChapterCard`, `ExploreLawsScreen`, `SectionCard`, and `SectionDetailScreen` already implement Task 2.5 parsing, English-only closed chapter cards, English-only section cards, bilingual Section Detail display, and `428, 429` IPC rendering (`LawMetadata.bns.totalChapters = 20` already matches the replacement workbook).
- **UI enhancements needed for Task 2.7 multi-heading display:**
  - `ExpandableChapterCard` (opened chapter panel) currently shows only the main Telugu heading (`_resolvedHeadingTe`) and does not display secondary headings (`chapterNameAliases`) in smaller text associated with their respective sections.
  - `SectionDetailScreen` breadcrumb (`_buildBreadcrumb`) currently shows `resolvedChapterNameTe` (`chapterNameTe` or fallback `chapterHeadingTe`) alone; when a section belongs to a secondary heading (e.g., Chapter `12` Sections `203–205`), it should display the chapter's main Telugu heading prominently and the section's secondary heading in smaller text clearly linked to that section.

### E. Existing Tests (`backend/tests/` & `frontend/test/`)
- Backend `test_api.py`, `test_bns_api_integration.py`, and `test_workbook_importer.py` still assert the old `19`-chapter structure (BNS Ch `16` = `404`, `total == 19`, Sections `298–302` under Ch `15`, old filename `DATA for BNS APP mainworkbook.xlsx`).
- Frontend `bns_workbook_integration_test.dart` and `bns_workbook_ui_test.dart` mock the old `15 → 17` gap and do not yet test main + secondary Telugu heading display tied to section ranges (e.g., Chapter `12` and Chapter `16`).

---

## 2. Required Database Schema Changes

Execute existing `backend/scripts/database/migrate_workbook_schema.py` without adding extra tables or altering existing columns:
- **`chapters` (+3 additive columns):**
  - `chapter_number_supplied TEXT NOT NULL DEFAULT ''` (e.g. `'అధ్యాయం-12'`)
  - `heading_te_aliases TEXT NOT NULL DEFAULT '[]'` (JSON array of secondary headings in occurrence order)
  - `all_supplied_chapter_names TEXT NOT NULL DEFAULT '[]'` (JSON array `[main] + secondary` in occurrence order)
  - *(Existing `chapters.heading_te` stores the main Telugu heading = first encountered in workbook order.)*
- **`sections` (+7 additive columns):**
  - `chapter_name_te TEXT NOT NULL DEFAULT ''` *(preserves exact 1:1 association between every section and its exact Telugu chapter heading, verbatim)*
  - `keywords_json TEXT NOT NULL DEFAULT '[]'`
  - `keywords_raw TEXT NOT NULL DEFAULT ''`
  - `related_ipc_json TEXT NOT NULL DEFAULT '[]'`
  - `ipc_original TEXT`
  - `is_new_provision INTEGER NOT NULL DEFAULT 0`
  - `translation_provenance TEXT NOT NULL DEFAULT ''`

**Assessment:** **No additional schema columns beyond Task 2.1/2.3 are needed.** Grouping sections by `sections.chapter_name_te` preserves exact heading-to-section mapping without redundant columns.

---

## 3. Required API Changes

- Preserve all existing endpoints and response fields (`/sections/`, `/sections/{section_number}`, `/sections/{section_number}/language/{language}`, `/sections/translation/progress`, `/chapters/`, `/chapters/{chapter_number}`).
- **Additive update in `backend/chapter_routes.py`:**
  - In `GET /chapters/{chapter_number}` (and optionally `GET /chapters/` when `sections.chapter_name_te` exists), build and return an additive list `chapter_heading_groups` ordered by first occurrence in section order, where each entry holds:
    - `heading_te`: verbatim supplied Telugu heading string (preserved even if repeated in another chapter, e.g., `'ప్రజా ప్రశాంతత'` in Ch `11` and Ch `12`)
    - `is_main`: `true` for the first heading (`chapters.heading_te`), `false` for secondary headings
    - `start_section`: first section identifier under that heading
    - `end_section`: last section identifier under that heading
    - `section_count`: integer count
  - Keep existing `heading_te`, `chapter_name_aliases`, `all_supplied_chapter_names`, `heading_en`, and `sections[*].chapter_name_te` unchanged.
- Confirm `GET /chapters/16?act=bns` returns `200 OK` with canonical `heading_en = "OF OFFENCES RELATING TO RELIGION"`, `heading_te = "మతపరమైన నేరాలు"`, and Sections `298–302`.
- Confirm canonical English `heading_en` / `text_en` are never overwritten or altered.

---

## 4. Required Flutter Changes

- **`frontend/lib/features/sections/models/chapter.dart`:**
  - Add a lightweight immutable `ChapterHeadingGroup` model (`headingTe`, `isMain`, `startSection`, `endSection`, `sectionCount`, formatting helper like `'Sections 203–205'`) parsed safely from `chapter_heading_groups` (defaulting to `const []` for BNSS/BSA or older payloads).
  - Add helper `List<ChapterHeadingGroup> get resolvedHeadingGroups` on `ChapterDetail`: uses API `chapterHeadingGroups` if present, or deterministically derives contiguous groups from `sections[*].chapterNameTe` in section order without modifying or combining strings.
- **`frontend/lib/features/browse/widgets/expandable_chapter_card.dart`:**
  - Closed chapter card header continues displaying **English title only** (`Chapter {chapterNumber}: {headingEn}`).
  - Inside opened chapter detail (`if (isExpanded)`), display:
    - **Main Telugu heading** (`heading_te`) prominently.
    - **Additional/secondary headings** (when present) in smaller text beneath it, each paired with its exact associated section range (e.g., `ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు  — Sections 203–205`), while keeping section rows' section headings English-only.
- **`frontend/lib/features/sections/screens/section_detail_screen.dart`:**
  - Inside `_buildBreadcrumb`, show the chapter's main Telugu heading (`chapterHeadingTe`) prominently when available; if the section's own `chapterNameTe` differs from `chapterHeadingTe` (i.e., belongs to a secondary heading), display that section-specific Telugu heading clearly in smaller text underneath/alongside so the section association is explicit without altering or merging headings.
- **No changes needed for:** `LawMetadata.bns.totalChapters` (already `20`), `SectionCard` (already English-only), IPC formatting (`428, 429`), or BNSS/BSA handling.

---

## 5. Telugu Chapter-Heading Preservation and Display Design

### Rules Followed Strictly
1. Preserve every string verbatim (`ch_name` stored raw without `.strip()`, punctuation removal, spelling edits, or Telugu text normalization).
2. First heading encountered per chapter in workbook order → `chapters.heading_te` (**Main heading**).
3. Additional distinct headings within that chapter → `chapters.heading_te_aliases` (**Secondary headings**, preserving occurrence order).
4. Repeated headings across chapters (e.g., `'ప్రజా ప్రశాంతత'` in Ch `11` [`189–197`] and Ch `12` [`198–202`]) are preserved independently per chapter and per section.
5. `sections.chapter_name_te` preserves the exact section-level association.

### Verified Multi-Heading Chapters in Replacement Workbook (`8` Chapters)

| Chapter | Main Telugu Heading (`heading_te`, prominent) & Sections | Secondary Telugu Heading(s) (`chapter_name_aliases`, smaller text) & Sections |
|---:|---|---|
| **3** | `సాదారణ మినహాయింపులు` (`14–33`, `20` secs) | `వ్యక్తిగత ఆత్మరక్షణ` (`34–42`, `9` secs); `వ్యక్తిగత ప్రైవేటు  రక్షణ ` (`43–44`, `2` secs) |
| **4** | `దుష్ప్రేరణ` (`45–60`, `16` secs) | `నేరపూరిత కుట్ర` (`61`, `1` sec); `నేర ప్రయత్నం` (`62`, `1` sec) |
| **5** | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ` (`63–73`, `11` secs) | `మహిళల పై నేరపూరిత బలప్రయోగం` (`74–79`, `6` secs); `వివాహ సంబంధిత నేరాలు ` (`80–87`, `8` secs); `మహిళలు & పిల్లలు` (`88–99`, `12` secs) |
| **6** | `మానవ శరీరం` (`100`, `1` sec) | `మానవ శరీరం పై ప్రబావం చూపే నేరాలు ` (`101–125`, `25` secs); `అక్రమ నిర్బంధం` (`126–127`, `2` secs); `చెడు ఉద్దేశంతో బలప్రయోగం ` (`128–146`, `19` secs) |
| **12** | `ప్రజా ప్రశాంతత` (`198–202`, `5` secs) | `ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ` (`203–205`, `3` secs) |
| **17** | `ఆస్తిపై నేరాలు` (`303–319`, `17` secs) | `మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ` (`320–323`, `4` secs); `అరాచకాలు ` (`324–328`, `5` secs); `అఘాయిత్యాలు ` (`329–334`, `6` secs) |
| **18** | `పత్రాలు మరియు మార్కులపై నేరాలు` (`335–344`, `10` secs) | `ఆస్తులకు   సంభందించిన గుర్తులు ` (`345–350`, `6` secs) |
| **19** | `నేర పూరితమైన బెదిరింపు ` (`351–355`, `5` secs) | `పరువు నష్టం` (`356`, `1` sec); `నేరపూరిత బెదిరింపు` (`357`, `1` sec) |

*(Remaining `12` BNS chapters `1, 2, 7, 8, 9, 10, 11, 13, 14, 15, 16, 20` each have a single supplied Telugu heading covering their full canonical section range.)*

---

## 6. Import Mapping & Data Validation Plan

### Dry-Run Preview Result (Read-Only Simulation Against Restored `lexindia.db`)
- **Workbook rows parsed:** `358` (`1–358`, `0` unmatched, `0` missing DB sections, `0` chapter-assignment conflicts, `0` validation errors, `8` `CONFLICTING_CHAPTER_NAMES` multi-heading warnings).
- **Chapters synced:** `20` (`1–20`, preserving all existing DB `chapters.heading_en` titles untouched; `0` chapters deleted).
- **Section `325` IPC:** Raw `'428429'` preserved in `ipc_original`; structured `related_ipc_json = '["428", "429"]'`, `is_new_provision = 0`.
- **Intentional new-provision labels (`15` sections):** `48` (`'క్రొత్తగా చేర్చబడింది '`) and `14` sections (`69, 95, 96, 97, 106, 111, 112, 113, 175, 198, 222, 223, 226, 248` labeled `'కొత్త సెక్షన్'`), parsed cleanly as `related_ipc_sections = []`, `is_new_provision = True` (`1`) with exact `ipc_original` preserved.
- **Required Fix Before Import (`Section 358` IPC):**
  - Update `parse_ipc_references()` in `import_telugu_workbook.py` so Telugu `'వర్తించదు'` (`"not applicable"`) yields `related_ipc_sections = []`, `ipc_original = 'వర్తించదు '`, `is_new_provision = False` (preventing `'వర్తించదు'` from appearing as a bogus IPC section number in UI).
- **Post-Import Validation Gates:**
  1. `PRAGMA integrity_check == ok`, `PRAGMA foreign_key_check == []`.
  2. `chapters` (`bns`) = `20` (`1–20`, Ch `16` = `298–302`), `sections` (`bns`) = `358` (`358/358` `translation_status = 'translated'`, Telugu Unicode present in both `heading_te` and `text_te`).
  3. 100% English immutability verified (`sections.heading_en`, `sections.text_en`, `chapters.heading_en` identical pre vs post).
  4. `BNSS` (`531` secs / `39` chs) and `BSA` (`170` secs / `12` chs) 100% untouched.
  5. `bns_sections` legacy table (`358` rows) synced cleanly without altering English text.
  6. `backend/scripts/database/verify_database_integrity.py` exits `0`.
  7. Full `pytest backend/tests/` and `flutter test` + `flutter analyze` pass cleanly.

---

## 7. Backup and Rollback Procedure

1. **Before running migration or import in Prompt 2:**
   - Verify no Python/uvicorn process holds locks on `backend/data/lexindia.db`.
   - Record pre-execution `lexindia.db` SHA-256 (`e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3`).
   - Create an explicit SQLite Online Backup copy (`sqlite3.Connection.backup()`) in `backend/data/backups/` (the importer also creates a timestamped `lexindia_pre_workbook_import_<ts>.db` backup automatically — verify it opens cleanly and passes `PRAGMA integrity_check = ok`).
   - Never overwrite or delete `lexindia_before_bns_import_20261204_213026.db`, `lexindia_pre_workbook_import_20261204_213107.db`, or `lexindia_before_rollback_20261204_2219.db`.
2. **Rollback Plan (if any post-import check fails):**
   - Stop any running backend server process cleanly.
   - Restore `backend/data/backups/lexindia_before_bns_import_20261204_213026.db` into a staging file via `sqlite3.Connection.backup()`, atomically replace `backend/data/lexindia.db`, verify `SHA-256 == e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3`, `PRAGMA integrity_check == ok`, and original `20`-chapter baseline counts.

---

## 8. Exact Files Prompt 2 Will Need to Modify

1. `backend/scripts/database/workbook_profiles.py` *(point `build_bns_profile` to `DATA for BNS APP mainworkbook 05.12.2026.xlsx`; set `exclude_chapters=set()`)*
2. `backend/scripts/database/import_telugu_workbook.py` *(add `'వర్తించదు'` non-applicable IPC handling in `parse_ipc_references()`)*
3. `backend/chapter_routes.py` *(add `chapter_heading_groups` metadata in chapter responses while preserving existing fields)*
4. `backend/tests/test_api.py` *(update BNS chapter count from `19` back to `20`)*
5. `backend/tests/test_bns_api_integration.py` *(update tests for `20` chapters, Ch `16` = `298–302`, Ch `12` secondary heading, Sec `358` non-numeric `'వర్తించదు '` → `related_ipc_sections == []`)*
6. `backend/tests/test_workbook_importer.py` *(update real BNS workbook test for `05.12.2026.xlsx`, `20` chapters, Ch `16` present, Ch `12` multi-heading, Sec `358` IPC)*
7. `frontend/lib/features/sections/models/chapter.dart` *(add `ChapterHeadingGroup` parsing & deterministic `resolvedHeadingGroups`)*
8. `frontend/lib/features/browse/widgets/expandable_chapter_card.dart` *(render main Telugu heading prominently and secondary headings in smaller text with section ranges when expanded; keep header English-only)*
9. `frontend/lib/features/sections/screens/section_detail_screen.dart` *(show chapter's main Telugu heading prominently + section-specific secondary heading in smaller text when distinct)*
10. `frontend/test/unit/bns_workbook_integration_test.dart` & `frontend/test/widget/bns_workbook_ui_test.dart` *(cover `20`-chapter BNS data, Chapter `16`, Chapter `12` main + secondary Telugu headings linked to Sections `198–202` / `203–205`)*
11. **Database execution (upon approval):** `backend/data/lexindia.db` *(via `migrate_workbook_schema.py` + `import_telugu_workbook.py`)*

---

## 9. Risks & Unresolved Issues

1. **Chapter 12 Sections `198–202` Main Telugu Label (`'ప్రజా ప్రశాంతత'`):** Sections `198–202` under `అధ్యాయం-12` retain `'ప్రజా ప్రశాంతత'` (same string as Chapter `11`), while `203–205` carry `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '`. Per approved Task 2.7 rule, `'ప్రజా ప్రశాంతత'` will be preserved as Chapter `12`'s main heading and `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '` as its secondary heading without altering source text.
2. **Pre-existing `sections.heading_en` vs `sections.json` difference:** Restored `lexindia.db` `sections.heading_en` for BNS contains opening statutory sentence snippets (`358` rows) rather than the short extracted titles in `bns/sections.json`, whereas English statutory content (`heading_en`, `text_en`) in `lexindia.db` must remain untouched per immutability rules.
3. **Current API Test Drift While DB is Rolled Back:** Until Prompt 2 imports the replacement workbook and updates `test_api.py` / `test_bns_api_integration.py` back from `19` to `20` chapters, those backend tests expect `19` chapters against the `20`-chapter restored DB.
4. **Workbook Section `358` IPC `'వర్తించదు '`:** Requires the `parse_ipc_references()` update listed above before importing; otherwise `related_ipc_sections` would expose `'వర్తించదు'` in the UI.
5. **Workbook Column `పాత IPC సెక్షన్` Minor Internal Inconsistencies:** Earlier audit observed Chapter 12 rows (`199–202`) carry IPC values `153, 154, 158, 159, 160` in the source workbook; per read-only preservation rules, `ipc_original` and workbook values will be imported verbatim without editing workbook content.

---

## 10. Final Readiness Recommendation

**READY FOR PROMPT 2 UPON USER APPROVAL.**  
The replacement workbook `DATA for BNS APP mainworkbook 05.12.2026.xlsx` (`SHA-256: c245d458...`) passes dry-run compatibility with **0 validation errors**, **0 chapter-alignment conflicts**, and **20/20 canonical BNS chapter alignment**. With the small pre-import fixes identified in Section 8 (`workbook_profiles.py` filename + `exclude_chapters=set()`, `parse_ipc_references()` `'వర్తించదు'` rule, additive secondary-heading UI/API associations, and test updates), integration can proceed safely with full backup and zero impact on English statutory data or BNSS/BSA.
