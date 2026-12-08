# Task 2.3 — BNS Database Migration & Telugu Workbook Import Report

**Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Live Database:** `backend/data/lexindia.db`  
**Final Live DB SHA-256:** `cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8` *(5,099,520 bytes)*  
**Final Status:** **SUCCESS**

---

## 1. Pre-Execution Snapshot & Backup

- **Pre-Execution Live DB SHA-256:** `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` *(4,464,640 bytes)*
- **Pre-Migration Backup Path:** `backend/data/backups/lexindia_before_bns_import_20261204_213026.db`
- **Backup Method:** SQLite Online Backup API (`sqlite3.Connection.backup()`)
- **Backup SHA-256:** `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` *(4,464,640 bytes)*
- **Backup Integrity:** `PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`
- *(Additional automatic pre-import backup created by `import_telugu_workbook.py`: `backend/data/backups/lexindia_pre_workbook_import_20261204_213107.db`. Both backups are preserved.)*

---

## 2. Additive Schema Migration Result

Executed `backend/scripts/database/migrate_workbook_schema.py --apply --confirm`:
- **`chapters` columns added:** `3` (`chapter_number_supplied`, `heading_te_aliases`, `all_supplied_chapter_names`)
- **`sections` columns added:** `7` (`chapter_name_te`, `keywords_json`, `keywords_raw`, `related_ipc_json`, `ipc_original`, `is_new_provision`, `translation_provenance`)
- **Post-migration checks:** `PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`

### Final Verified Schema (`lexindia.db`)
- `acts`: `act_code`, `official_title`, `short_name`, `enactment_year`, `source`, `is_active`
- `chapters`: `act_code`, `chapter_number`, `heading_en`, `heading_te`, `chapter_order`, `source`, `chapter_number_supplied`, `heading_te_aliases`, `all_supplied_chapter_names`
- `sections`: `act_code`, `section_number`, `heading_en`, `text_en`, `heading_te`, `text_te`, `translation_status`, `chapter_number`, `source`, `updated_at`, `chapter_name_te`, `keywords_json`, `keywords_raw`, `related_ipc_json`, `ipc_original`, `is_new_provision`, `translation_provenance`
- `bns_sections` *(legacy)*: `section_number`, `heading_en`, `text_en`, `heading_te`, `text_te`, `translation_status`, `source`, `updated_at`

---

## 3. Two Approved English Chapter-Title Corrections

Executed in a controlled transaction prior to workbook import (verified `rowcount = 1` each; exact 2 rows changed):

| Act | Chapter | Before `chapters.heading_en` | After `chapters.heading_en` |
|---|---|---|---|
| `bns` | `"14"` (`270–297`) | `OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE` | `OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS` |
| `bns` | `"15"` (`298–302`) | `OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS` | `OF OFFENCES RELATING TO RELIGION` |

- **Preserved unchanged as instructed:**
  - BNS Chapter `"7"`: `OF OFFENCES AGAINST THE STATE`
  - BNS Chapter `"13"`: `OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS`
  - All other BNS chapters and all BNSS/BSA chapters.

---

## 4. Workbook Import Result & Counts

Executed `backend/scripts/database/import_telugu_workbook.py --act bns --apply --confirm` using `BNS_WORKBOOK_PROFILE` (`DATA for BNS APP mainworkbook.xlsx`, sheet `ORIGINAL DATA`):

| Metric | Value |
|---|---:|
| Total BNS sections updated | **358** |
| Total BNS chapters synchronized | **19** (`"1"`–`"15"`, `"17"`–`"20"`) |
| Obsolete BNS Chapter `"16"` deleted | **1** |
| Unmatched / missing / duplicate BNS sections | **0** |
| `translation_status` set | `"translated"` (all 358 BNS sections) |
| `translation_provenance` | `"excel_workbook_supplied"` (JSON metadata per row) |

---

## 5. Post-Import Verification Results

### A. BNS Completeness & Exact Source Fidelity
- **Sections present:** **358 / 358** (`"1"`–`"358"`), 0 duplicates, 0 missing.
- **Byte-for-byte workbook match (no trimming):** All 358 rows in `sections` (`act_code='bns'`) match `ORIGINAL DATA` verbatim on `chapter_number`, `chapter_name_te`, `heading_te`, `text_te`, `keywords_raw`, and `ipc_original` (including all trailing and internal spaces).
- **19 workbook chapters & aliases:** `chapters` (`act_code='bns'`) contains exactly `["1".."15", "17".."20"]` with **no Chapter `16`**. All 36 globally distinct Telugu chapter names (37 per-chapter entries across the 19 chapters) are preserved verbatim in `heading_te`, `heading_te_aliases`, and `all_supplied_chapter_names`.

### B. Specific Chapter Checks
- **Sections `298–302`:** All 5 belong to `chapter_number = '15'` with `chapter_name_te = 'మతపరమైన నేరాలు'`.
- **Chapter `14` & `15` English headings:** Verified equal to the two approved titles above (not overwritten by importer).
- **Chapter `7` & `13` English headings:** Verified unchanged (`OF OFFENCES AGAINST THE STATE`, `OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS`).

### C. Section 325 IPC Verification
- `ipc_original` = `'428429'`
- `related_ipc_json` = `'["428", "429"]'`

### D. English Immutability & BNSS/BSA Non-Interference
- **BNS Sections (`358` rows):** 100% of `sections.heading_en` and `sections.text_en` are byte-identical before vs. after import.
- **Chapters:** Only the 2 approved BNS Chapters (`14` & `15`) changed `heading_en` (and BNS Chapter `16` was removed per workbook structure); all other 17 BNS chapters and all 51 BNSS/BSA chapters are unchanged.
- **BNSS (`531` sections, `39` chapters):** 100% identical before vs. after across every pre-existing column.
- **BSA (`170` sections, `12` chapters):** 100% identical before vs. after across every pre-existing column.
- **Legacy `bns_sections` (`358` rows):** Preserved; English `heading_en`/`text_en` unchanged; Telugu `heading_te`/`text_te` and `translation_status = 'translated'` mirrored cleanly.

### E. Translation Progress & Telugu Validation
Every one of the 358 BNS sections passed Telugu Unicode validation (`[\u0C00-\u0C7F]` present in both `heading_te` and `text_te`):

| Act | Total Sections | Translated Sections | Remaining | Translated % |
|---|---:|---:|---:|---:|
| **BNS** | 358 | **358** | 0 | **100.00%** |
| **BNSS** | 531 | 0 | 531 | 0.00% |
| **BSA** | 170 | 0 | 170 | 0.00% |

### F. SQLite Integrity & Source Non-Interference
- `PRAGMA integrity_check`: **`ok`**
- `PRAGMA foreign_key_check`: **`[]` (0 violations)**
- Source files SHA-256 unchanged:
  - `DATA for BNS APP mainworkbook.xlsx`: `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c`
  - `bns_prepared.json`: `ef6baa690b47b554b0487204133d7d2c19b3ca4d062156ec2a4ff852b799f106`
  - `bns_chapters_prepared.json`: `1c14ff17ff7e8ea52fc626c6d1af8c7cc2c2f314dfd382734da33adc25c2633c`
  - `sections.json`: `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79`
  - `chapters.json`: `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1`

---

## 6. Follow-Up Notes (Out of Scope for Task 2.3)

1. **Existing Tests & Integrity Scripts Expecting 20 BNS Chapters:** Because Task 2.3 forbade modifying API/test/verification code, `backend/tests/test_api.py` (`test_list_chapters_endpoint`), `backend/tests/test_unified_bns.py`, and `backend/scripts/database/verify_database_integrity.py` still expect `20` BNS chapters until updated in the API/test integration task.
2. **BNS `sections.heading_en` Legacy Snippets:** All pre-existing `sections.heading_en` values for BNS were preserved untouched per Task 2.3 immutability rules (currently holding legacy snippets from before this import rather than short titles from `sections.json`).
3. **API & Flutter Integration Pending Next Task:** API routes (`section_routes.py`, `chapter_routes.py`) and Flutter UI (`ExpandableChapterCard`, `SectionDetailScreen`) have not yet been updated to expose `keywords_json`, `related_ipc_json`, or opened-chapter Telugu names/aliases.
4. **Duplicate `backend/data/bns/` Directory:** Preserved untouched per scope boundaries.
