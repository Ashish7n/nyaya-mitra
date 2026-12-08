# Task 2.8 — BNS Importer Corrections, Schema Migration & Replacement Workbook Import Report

**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Status:** Completed and verified (database and importer scope only; API/Flutter updates deferred to Task 2.9)

---

## 1. Authoritative Source & Unmodified Baselines

| Artifact | Path | Size (Bytes) | SHA-256 |
|---|---|---:|---|
| Replacement Workbook (`ORIGINAL DATA`) | `backend/data/laws/bns/DATA for BNS APP mainworkbook 05.12.2026.xlsx` | 346,079 | `c245d458a64358f1beef1bcd05060b3f039b0607fa5f015004985d835d34011f` |
| Canonical Sections JSON (unchanged) | `backend/data/laws/bns/sections.json` | 1,271,886 | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` |
| Canonical Chapters JSON (unchanged) | `backend/data/laws/bns/chapters.json` | 5,654 | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` |

---

## 2. Importer Corrections Applied

1. **`backend/scripts/database/workbook_profiles.py` (`build_bns_profile`)**
   - Updated the default workbook path to `LAWS_DIR / "bns" / "DATA for BNS APP mainworkbook 05.12.2026.xlsx"`.
   - Changed `exclude_chapters={"16"}` to `exclude_chapters=set()` so all 20 canonical chapters (`1` through `20`), including Chapter 16 (`మతపరమైన నేరాలు`, Sections `298–302`), are imported without renumbering.
   - Kept `ipc_split_overrides={"325": ["428", "429"]}`.
2. **`backend/scripts/database/import_telugu_workbook.py` (`parse_ipc_references`)**
   - Added handling for non-applicable IPC labels (`'వర్తించదు'`, `'వర్తించదు.'`, and case-folded English `'n/a'`, `'na'`, `'none'`, `'nil'`, `'not applicable'`) to return `([], ipc_original, False)`.
   - Prevents BNS Section `358` (`ipc_original = 'వర్తించదు '`) from being stored as a spurious IPC citation token.

No API route files, Flutter source files, test files, canonical JSON files, or source workbooks were modified in Task 2.8.

---

## 3. Database Backups & Checksums

No `python` or `uvicorn` processes were running prior to creating backups or executing the migration and import.

| Database Artifact | Path | Size (Bytes) | SHA-256 | Integrity / FK Check |
|---|---|---:|---|---|
| Pre-task live DB baseline | `backend/data/lexindia.db` (before Task 2.8) | 4,464,640 | `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` | `ok` / `0` rows |
| Pre-task safety backup (SQLite Online Backup API) | `backend/data/backups/lexindia_before_task_2_8_20261206_174653.db` | 4,464,640 | `e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3` | `ok` / `0` rows |
| Pre-import backup (created after schema migration) | `backend/data/backups/lexindia_pre_workbook_import_20261206_174703.db` | 4,464,640 | `c032da6c6fc5d9b9073cbbc5012825e3b1f3164d07b14d250dff05746dc18f58` | `ok` / `0` rows |
| Post-import live DB | `backend/data/lexindia.db` | 5,107,712 | `cea2cad370999a79b20308def53a757893ffa58ab45305d97f89d6fca5b8f952` | `ok` / `0` rows |

---

## 4. Schema Migration & Import Execution Summary

1. **Dry-run migration** (`migrate_workbook_schema.py`): planned 3 additive columns on `chapters` and 7 additive columns on `sections`.
2. **Import preview** (`import_telugu_workbook.py --act bns`):
   - Total workbook rows parsed: **358** (`ORIGINAL DATA`)
   - Sections to update: **358** | Unchanged: **0** | Unmatched: **0** | Missing from workbook: **0**
   - Workbook chapters detected: **20** | Section-to-chapter diffs vs DB: **0**
   - Validation Errors: **0** | Validation Warnings: **8** (`CONFLICTING_CHAPTER_NAMES` across the 8 multi-heading chapters)
3. **Applied migration** (`migrate_workbook_schema.py --apply --confirm`):
   - Added 3 columns to `chapters`: `chapter_number_supplied`, `heading_te_aliases`, `all_supplied_chapter_names`.
   - Added 7 columns to `sections`: `chapter_name_te`, `keywords_json`, `keywords_raw`, `related_ipc_json`, `ipc_original`, `is_new_provision`, `translation_provenance`.
4. **Applied workbook import** (`import_telugu_workbook.py --act bns --apply --confirm`):
   - `act_code`: `'bns'`
   - `updated_sections`: `358`
   - `chapters_synced`: `True`
   - `integrity_check`: `'ok'`
   - `translation_progress`: `{'total_sections': 358, 'translated_sections': 358, 'remaining_sections': 0}`

---

## 5. Post-Import Database Verification Results

### 5.1 Structural Counts & Immutability

Verified with `verify_database_integrity.py` (exit code 0) and a reopened read-only SQLite connection (`file:...?mode=ro`) compared directly against `backend/data/backups/lexindia_before_task_2_8_20261206_174653.db` and `DATA for BNS APP mainworkbook 05.12.2026.xlsx`:

- **SQLite integrity:** `PRAGMA integrity_check` = `ok`; `PRAGMA foreign_key_check` = `0` violations.
- **Act / Chapter / Section counts:**
  - `acts`: **3** (`bns`, `bnss`, `bsa`)
  - `bns`: **20** chapters (`1–20`), **358** sections (`1–358`), **358** translated, **0** untranslated, **0** failed; legacy `bns_sections` synced (**358** rows, all `'translated'`).
  - `bnss`: **39** chapters, **531** sections (**0** translated, **531** not translated).
  - `bsa`: **12** chapters, **170** sections (**0** translated, **170** not translated).
- **Non-BNS immutability:** `0` row differences across all shared columns of `acts`, `bnss`/`bsa` `chapters`, and `bnss`/`bsa` `sections`.
- **English immutability (BNS):** `0` diffs across `chapters.heading_en`, `sections.heading_en`, `sections.text_en`, `sections.chapter_number`, and `bns_sections.heading_en` / `bns_sections.text_en`.
- **Cell-by-cell workbook parity:** `0` mismatches across all `358` rows for `chapter_number`, `chapter_name_te`, `heading_te`, `text_te`, `keywords_raw`, `ipc_original`, `translation_status`, and legacy `bns_sections` Telugu columns (including exact leading/trailing spaces and punctuation).
- **Field completeness across BNS (`358` rows):**
  - Empty/NULL `heading_te`, `text_te`, or `chapter_name_te`: **0**
  - Non-empty `keywords_raw` and `keywords_json`: **358**
  - Non-empty `related_ipc_json`: **342**
  - `is_new_provision = 1`: **15**
  - Empty/NULL `ipc_original`: **0**
  - `source = 'DATA for BNS APP mainworkbook 05.12.2026.xlsx'` across all **20** BNS chapters, all **358** BNS `sections` rows, and all **358** `bns_sections` rows.

### 5.2 All 20 BNS Chapters & Multi-Heading Associations Verified

| Ch # (`chapter_order`) | `chapter_number_supplied` | Sections | Canonical `heading_en` | Main `heading_te` | Secondary `heading_te_aliases` |
|---:|---|---|---|---:|---|
| 1 | `అధ్యాయం-1` | `1–3` (3) | `PRELIMINARY` | `ప్రారంభం` | `[]` |
| 2 | `అధ్యాయం-2` | `4–13` (10) | `OF PUNISHMENTS` | `నేరాలు శిక్షలు ` | `[]` |
| 3 | `అధ్యాయం-3` | `14–44` (31) | `GENERAL EXCEPTIONS` | `సాదారణ మినహాయింపులు` | `['వ్యక్తిగత ఆత్మరక్షణ', 'వ్యక్తిగత ప్రైవేటు  రక్షణ ']` |
| 4 | `అధ్యాయం-4` | `45–62` (18) | `OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT` | `దుష్ప్రేరణ` | `['నేరపూరిత కుట్ర', 'నేర ప్రయత్నం']` |
| 5 | `అధ్యాయం-5` | `63–99` (37) | `OF OFFENCES AGAINST WOMAN AND CHILD` | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ` | `['మహిళల పై నేరపూరిత బలప్రయోగం', 'వివాహ సంబంధిత నేరాలు ', 'మహిళలు & పిల్లలు']` |
| 6 | `అధ్యాయం-6` | `100–146` (47) | `OF OFFENCES AFFECTING THE HUMAN BODY` | `మానవ శరీరం` | `['మానవ శరీరం పై ప్రబావం చూపే నేరాలు ', 'అక్రమ నిర్బంధం', 'చెడు ఉద్దేశంతో బలప్రయోగం ']` |
| 7 | `అధ్యాయం-7` | `147–158` (12) | `OF OFFENCES AGAINST THE STATE` | `దేశంపై నేరాలు` | `[]` |
| 8 | `అధ్యాయం-8` | `159–168` (10) | `OF OFFENCES RELATING TO THE ARMY, NAVY AND AIR FORCE` | `సైనిక దళాల నేరాలు` | `[]` |
| 9 | `అధ్యాయం-9` | `169–177` (9) | `OF OFFENCES RELATING TO ELECTIONS` | `ఎన్నికల నేరాలు` | `[]` |
| 10 | `అధ్యాయం-10` | `178–188` (11) | `OF OFFENCES RELATING TO COIN, CURRENCY-NOTES, BANK-NOTES, AND GOVERNMENT STAMPS` | `నాణేలు, స్టాంపులు` | `[]` |
| 11 | `అధ్యాయం-11` | `189–197` (9) | `OF OFFENCES AGAINST THE PUBLIC TRANQUILLITY` | `ప్రజా ప్రశాంతత` | `[]` |
| 12 | `అధ్యాయం-12` | `198–205` (8) | `OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS` | `ప్రజా ప్రశాంతత` | `['ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ']` |
| 13 | `అధ్యాయం-13` | `206–226` (21) | `OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS` | `ప్రభుత్వ సేవకుల ధిక్కరణ` | `[]` |
| 14 | `అధ్యాయం-14` | `227–269` (43) | `OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE` | `తప్పుడు సాక్ష్యం` | `[]` |
| 15 | `అధ్యాయం-15` | `270–297` (28) | `OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS` | `ప్రజా ఆరోగ్యం & భద్రత` | `[]` |
| 16 | `అధ్యాయం-16` | `298–302` (5) | `OF OFFENCES RELATING TO RELIGION` | `మతపరమైన నేరాలు` | `[]` |
| 17 | `అధ్యాయం-17` | `303–334` (32) | `OF OFFENCES AGAINST PROPERTY` | `ఆస్తిపై నేరాలు` | `['మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ', 'అరాచకాలు ', 'అఘాయిత్యాలు ']` |
| 18 | `అధ్యాయం-18` | `335–350` (16) | `OF OFFENCES RELATING TO DOCUMENTS AND TO PROPERTY MARKS` | `పత్రాలు మరియు మార్కులపై నేరాలు` | `['ఆస్తులకు   సంభందించిన గుర్తులు ']` |
| 19 | `అధ్యాయం-19` | `351–357` (7) | `OF CRIMINAL INTIMIDATION, INSULT, ANNOYANCE, DEFAMATION, ETC.` | `నేర పూరితమైన బెదిరింపు ` | `['పరువు నష్టం', 'నేరపూరిత బెదిరింపు']` |
| 20 | `అధ్యాయం-20` | `358` (1) | `REPEAL AND SAVINGS` | `రద్దు చేయట భద్రపరచుట ` | `[]` |

Per-section `sections.chapter_name_te` associations verified across all **8 multi-heading chapters**:
- **Chapter 3:** `'సాదారణ మినహాయింపులు'` (`14–33`, 20), `'వ్యక్తిగత ఆత్మరక్షణ'` (`34–42`, 9), `'వ్యక్తిగత ప్రైవేటు  రక్షణ '` (`43–44`, 2)
- **Chapter 4:** `'దుష్ప్రేరణ'` (`45–60`, 16), `'నేరపూరిత కుట్ర'` (`61`, 1), `'నేర ప్రయత్నం'` (`62`, 1)
- **Chapter 5:** `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు '` (`63–73`, 11), `'మహిళల పై నేరపూరిత బలప్రయోగం'` (`74–79`, 6), `'వివాహ సంబంధిత నేరాలు '` (`80–87`, 8), `'మహిళలు & పిల్లలు'` (`88–99`, 12)
- **Chapter 6:** `'మానవ శరీరం'` (`100`, 1), `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు '` (`101–125`, 25), `'అక్రమ నిర్బంధం'` (`126–127`, 2), `'చెడు ఉద్దేశంతో బలప్రయోగం '` (`128–146`, 19)
- **Chapter 12:** `'ప్రజా ప్రశాంతత'` (`198–202`, 5) and `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '` (`203–205`, 3); repeated heading `'ప్రజా ప్రశాంతత'` is preserved independently on Chapter 11 (`189–197`) and Chapter 12 (`198–202`).
- **Chapter 17:** `'ఆస్తిపై నేరాలు'` (`303–319`, 17), `'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం '` (`320–323`, 4), `'అరాచకాలు '` (`324–328`, 5), `'అఘాయిత్యాలు '` (`329–334`, 6)
- **Chapter 18:** `'పత్రాలు మరియు మార్కులపై నేరాలు'` (`335–344`, 10), `'ఆస్తులకు   సంభందించిన గుర్తులు '` (`345–350`, 6)
- **Chapter 19:** `'నేర పూరితమైన బెదిరింపు '` (`351–355`, 5), `'పరువు నష్టం'` (`356`, 1), `'నేరపూరిత బెదిరింపు'` (`357`, 1)

### 5.3 Special IPC & New-Provision Cases Verified

- **Section 2:** `ipc_original = '2 నుండి 52'`, `related_ipc_json = '["2-52"]'`, `is_new_provision = 0`
- **Section 3:** `ipc_original = '6 నుండి 52'`, `related_ipc_json = '["6-52"]'`, `is_new_provision = 0`
- **Section 48:** `ipc_original = 'క్రొత్తగా చేర్చబడింది '`, `related_ipc_json = '[]'`, `is_new_provision = 1`
- **Section 325:** `ipc_original = '428429'`, `related_ipc_json = '["428", "429"]'`, `is_new_provision = 0`
- **Section 358:** `ipc_original = 'వర్తించదు '`, `related_ipc_json = '[]'`, `is_new_provision = 0`
- **All 15 intentional new-provision rows verified:** `['48', '69', '95', '96', '97', '106', '111', '112', '113', '175', '198', '222', '223', '226', '248']` (`is_new_provision = 1`, `related_ipc_json = '[]'`); all remaining `343` BNS rows have `is_new_provision = 0`.

---

## 6. Recommended Next Step (Task 2.9)

Database and importer changes are complete. Proceed with **Task 2.9** only upon explicit user authorization:
- Update FastAPI endpoints/tests (`test_workbook_importer.py`, `test_bns_api_integration.py`, `test_api.py`, and chapter/section route responses if multi-heading display / Chapter 16 expectations need adjustment).
- Update Flutter models, UI widgets (including displaying all distinct chapter headings + per-section `chapter_name_te`), and Flutter unit/widget tests to match the 20-chapter BNS dataset.
