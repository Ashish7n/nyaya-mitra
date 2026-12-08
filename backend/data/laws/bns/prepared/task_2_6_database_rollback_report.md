# Task 2.6 — Database Rollback Report

**Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Restored Target Database:** `backend/data/lexindia.db`  
**Status:** **SUCCESS**

---

## 1. Approved Source Backup & Selection Rationale

- **Approved Backup Path:** `backend/data/backups/lexindia_before_bns_import_20261204_213026.db`
- **Verified Source Backup SHA-256:** `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` (`4,464,640` bytes)
- **Why Selected:**
  - Created via SQLite Online Backup API (`sqlite3.Connection.backup()`) from the pre-migration baseline (`745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f`, `4,464,640` bytes) immediately prior to Task 2.3 schema migration and workbook import.
  - Preserves the original pre-workbook schema (`10` columns on `sections`, `6` columns on `chapters`) and the original `20`-chapter BNS structure (`1–20`) with intact BNSS and BSA data.
  - Explicitly approved by user after pre-restoration inspection confirmed neither existing backup file held raw byte hash `745defb6...`.

---

## 2. Pre-Restoration Process Handling & Safety Backup

1. **Locking Backend Processes Identified & Stopped:**
   - PID `20248` (`python.exe -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload`, listening on port `8000`) and its child worker PID `12716` (`--multiprocessing-fork`) were confirmed to belong to this project's backend and stopped cleanly (`Stop-Process -Id 12716, 20248`). No unrelated processes were terminated.
   - Pre-rollback live database unlock was verified (`Get-FileHash backend\data\lexindia.db` → `CF9B1C167E473CEB077C693D95DC837FFC43CB27811D6A0AA5BE2C0C8D805CF8`).
2. **Safety Backup Created via SQLite Online Backup API:**
   - **Path:** `backend/data/backups/lexindia_before_rollback_20261204_2219.db`
   - **Size:** `5,099,520` bytes
   - **SHA-256:** `d47ba6d7aa4ea472029ae53730ec3d516c8786b3104ce08cf464d4a70d907a90`
   - **Verification:** Opened cleanly (`mode=ro`), `PRAGMA integrity_check = ok`, `PRAGMA foreign_key_check = []`, `358` BNS sections / `19` BNS chapters.
3. **Existing Backups Preserved Unmodified:**
   - `lexindia_before_bns_import_20261204_213026.db`: `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3`
   - `lexindia_pre_workbook_import_20261204_213107.db`: `c10f089af4752cc82be6a1bb6ef982cda562464cf44edf3b5d2eba351dc67d8f`

---

## 3. Restoration Hashes & Before/After Comparison

- **Pre-Rollback (Task 2.3 Workbook Import) `lexindia.db` SHA-256:** `cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8` (`5,099,520` bytes)
- **Approved Source Backup SHA-256:** `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` (`4,464,640` bytes)
- **Post-Restoration `lexindia.db` SHA-256:** `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` (**Exact match**)

| Metric / Table | Before Rollback | After Rollback (Restored) | Expected Baseline |
|---|---:|---:|---:|
| `acts` | 3 | **3** | 3 |
| BNS sections (`sections WHERE act_code='bns'`) | 358 | **358** | 358 |
| BNS chapters (`chapters WHERE act_code='bns'`) | 19 (`1–15, 17–20`) | **20 (`1–20`)** | 20 |
| BNSS sections (`sections WHERE act_code='bnss'`) | 531 | **531** | 531 |
| BNSS chapters (`chapters WHERE act_code='bnss'`) | 39 | **39** | 39 |
| BSA sections (`sections WHERE act_code='bsa'`) | 170 | **170** | 170 |
| BSA chapters (`chapters WHERE act_code='bsa'`) | 12 | **12** | 12 |
| Legacy `bns_sections` | 358 | **358** | 358 |
| Rows with `source LIKE '%mainworkbook%'` | 358 | **0** | 0 |

---

## 4. Schema, Integrity & Content Verification

- **SQLite Integrity (`PRAGMA integrity_check`):** **`ok`**
- **Foreign Keys (`PRAGMA foreign_key_check`):** **`[]`** (0 violations)
- **Original Pre-Workbook Schema Restored (0 workbook-migration columns present):**
  - `sections` (`10` columns): `act_code`, `section_number`, `heading_en`, `text_en`, `heading_te`, `text_te`, `translation_status`, `chapter_number`, `source`, `updated_at`
  - `chapters` (`6` columns): `act_code`, `chapter_number`, `heading_en`, `heading_te`, `chapter_order`, `source`
- **Original BNS Chapter Structure (`1–20`) Restored:**
  - Verified all `20` BNS chapters `["1".."20"]` present, including Chapter `14` (`OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE`), Chapter `15` (`OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS`), and Chapter `16` (`OF OFFENCES RELATING TO RELIGION`), with empty `chapters.heading_te` (`""`).
- **BNSS & BSA Intact:**
  - `bnss`: `531` sections across `39` chapters; `bsa`: `170` sections across `12` chapters; `0` translated BNSS/BSA sections (`bns: 358` translated from original baseline).

---

## 5. Non-Modification Confirmation

- No backend Python files, FastAPI routes, Flutter source files, or test suites were modified during Task 2.6.
- No existing backups were overwritten or deleted.
- Original Excel workbook and prepared JSON files remain completely unmodified:
  - `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`: `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c`
  - `backend/data/laws/bns/prepared/bns_prepared.json`: `ef6baa690b47b554b0487204133d7d2c19b3ca4d062156ec2a4ff852b799f106`
  - `backend/data/laws/bns/prepared/bns_chapters_prepared.json`: `1c14ff17ff7e8ea52fc626c6d1af8c7cc2c2f314dfd382734da33adc25c2633c`
