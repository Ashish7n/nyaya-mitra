# Task 2.4 — FastAPI BNS Telugu Integration Report

**Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Database:** `backend/data/lexindia.db`  
**Database SHA-256 (verified unchanged):** `cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8`

---

## 1. Summary of Changes

Connected the imported BNS workbook Telugu data and metadata in SQLite (`backend/data/lexindia.db`) to the existing FastAPI section and chapter endpoints without breaking existing API contracts, Flutter deserialization, or BNSS/BSA behavior.

### Modified / Added Files

1. `backend/section_routes.py`
   - Added defensive table-column inspection (`_get_section_columns`) and safe JSON list parsing (`_parse_json_list`) so routes work seamlessly on both migrated databases and unmigrated/fresh schemas.
   - Added `_normalize_section_payload()` to convert `section_number` to `int` when numeric, deserialize `keywords_json` → `keywords` (`list[str]`) and `related_ipc_json` → `related_ipc_sections` (`list[str]`), expose `chapter_name_te`, `ipc_original`, and `is_new_provision` (`bool`), and strip raw DB implementation columns (`keywords_json`, `keywords_raw`, `related_ipc_json`, `translation_provenance`).
   - Updated `GET /sections/` to include serialized BNS workbook fields and safely search `keywords_raw` (when present) after exact section-number lookup, preserving exact section search and BNSS/BSA non-regression.
   - Updated `GET /sections/{section_number}` to return normalized section metadata alongside `chapter_heading_en`, `chapter_heading_te`, `previous_section_number`, and `next_section_number`.
   - Preserved `GET /sections/{section_number}/language/{language}` and `GET /sections/translation/progress`.

2. `backend/chapter_routes.py`
   - Added `_get_table_columns`, `_parse_json_list`, `_chapter_select_clause`, and `_normalize_chapter_payload`.
   - Updated `GET /chapters/` and `GET /chapters/{chapter_number}` to expose `chapter_number_supplied`, `chapter_name_aliases` (parsed from `heading_te_aliases`), and `all_supplied_chapter_names`, while preserving `act_code`, `chapter_number`, `heading_en`, `heading_te`, `chapter_order`, `source`, `sections`, and `total_sections`.
   - Included `chapter_name_te` on section items returned inside `GET /chapters/{chapter_number}` (`[]`/empty defaults preserved safely for BNSS/BSA or unmigrated DBs).

3. `backend/tests/test_api.py`
   - Updated BNS chapter list assertions in `test_list_chapters_endpoint` from 20 chapters to the approved 19 workbook chapters (`1–15`, `17–20`; excluding Chapter 16).

4. `backend/tests/test_bns_api_integration.py` (new)
   - Added focused integration tests verifying:
     - 19-chapter BNS structure, `404` on `/chapters/16?act=bns`, English card titles and Telugu chapter aliases (Chapters 7, 14, 15).
     - `GET /chapters/15?act=bns` returning Sections `298–302` under Telugu heading `మతపరమైన నేరాలు`.
     - `GET /sections/325?act=bns` returning `ipc_original = "428429"`, `related_ipc_sections = ["428", "429"]`, `is_new_provision = False`, `chapter_name_te = "అరాచకాలు "`, parsed `keywords`, and no leaked raw DB columns.
     - `GET /sections/48?act=bns` returning `is_new_provision = True`, `related_ipc_sections = []`, and `ipc_original = "క్రొత్తగా చేర్చబడింది "`.
     - `GET /sections/{section_number}/language/en` and `/language/te` for BNS.
     - Exact section lookup and English/Telugu workbook keyword search (`GET /sections/?search=...`).
     - `GET /sections/translation/progress` (`BNS: 358/358`, `BNSS: 0/531`, `BSA: 0/170`) and BNSS/BSA endpoint non-regression.
     - Fallback safety on an unmigrated temporary DB created with `database.create_tables()`.

5. Existing DB-state test alignment
   - `backend/tests/test_unified_bns.py` (`test_repeated_import_idempotence`): updated to test two consecutive `import_sections()` calls on `fresh_temp_db` rather than assuming live `lexindia.db` still holds legacy JSON machine-translated BNS text.
   - `backend/tests/test_workbook_importer.py` (`test_real_bns_workbook_preview_and_isolated_apply`): updated migration count check (`in (0, 3)` / `in (0, 7)`) so the isolated test works cleanly against the already-migrated `lexindia.db`.

---

## 2. Live Endpoint Verification (`TestClient`)

- `GET /chapters/?act=bns`: `total = 19`, chapter numbers `[1..15, 17..20]`; Chapter 7 exposes `heading_en = "OF OFFENCES AGAINST THE STATE"`, `heading_te = "అక్రమ నిర్బంధం"`, `chapter_name_aliases = ["చెడు ఉద్దేశంతో బలప్రయోగం ", "దేశంపై నేరాలు"]`, `all_supplied_chapter_names = ["అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం ", "దేశంపై నేరాలు"]`.
- `GET /chapters/16?act=bns`: `404 Not Found`.
- `GET /chapters/15?act=bns`: `heading_en = "OF OFFENCES RELATING TO RELIGION"`, `heading_te = "మతపరమైన నేరాలు"`, `total_sections = 5`, `sections = [298, 299, 300, 301, 302]`.
- `GET /sections/325?act=bns`: `section_number = 325`, `translation_status = "translated"`, `chapter_number = "17"`, `chapter_name_te = "అరాచకాలు "`, `ipc_original = "428429"`, `related_ipc_sections = ["428", "429"]`, `is_new_provision = false`, `keywords` populated, `previous_section_number = 324`, `next_section_number = 326`.
- `GET /sections/48?act=bns`: `section_number = 48`, `ipc_original = "క్రొత్తగా చేర్చబడింది "`, `related_ipc_sections = []`, `is_new_provision = true`.
- `GET /sections/?act=bns&search=Cruelty to Animals`: `total = 1`, `sections = [325]`.
- `GET /sections/translation/progress`:
  - `bns`: `total_sections = 358`, `translated_sections = 358`, `remaining_sections = 0`
  - `bnss`: `total_sections = 531`, `translated_sections = 0`, `remaining_sections = 531`
  - `bsa`: `total_sections = 170`, `translated_sections = 0`, `remaining_sections = 170`

---

## 3. Verification Suite Result

Command run after final edits:

```powershell
$env:PYTHONPATH = "backend"; .\.venv\Scripts\python.exe -m pytest backend/tests/ -v
```

Result: **74 passed, 0 failed** (1 pre-existing Starlette `TestClient` `httpx` deprecation warning).

Database integrity check: `backend/data/lexindia.db` was not modified during Task 2.4 (`SHA-256 = cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8`).
