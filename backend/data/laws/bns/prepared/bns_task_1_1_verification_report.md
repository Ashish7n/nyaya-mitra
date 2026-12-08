# BNS Data Preparation — Task 1.1: Directory Verification & Data Audit Report

**Date of Audit:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Authoritative BNS Data Directory:** `backend/data/laws/bns/`  
**Task Scope:** Inspection, Verification, and Audit Only (No file moves/deletions, no rewrites, no database integration)  
**Final Audit Status:** **PASS WITH WARNINGS**

---

## 1. Actual Project Root & Verified Paths

| Resource | Verified Path | Status |
|---|---|---|
| **Project Root** | `C:\Users\ashis\Desktop\nyaya-mitra` | Verified |
| **Target BNS Root** | `C:\Users\ashis\Desktop\nyaya-mitra\backend\data\laws\bns` | Verified (Authoritative) |
| **Duplicate BNS Directory** | `C:\Users\ashis\Desktop\nyaya-mitra\backend\data\bns` | Verified (Contains only duplicate `prepared/` outputs) |
| **Main Excel Workbook** | `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx` | Verified (`ORIGINAL DATA` worksheet, rows 3–360) |
| **Canonical English Sections JSON** | `backend/data/laws/bns/sections.json` | Verified (358 records) |
| **Canonical English Chapters JSON** | `backend/data/laws/bns/chapters.json` | Verified (20 chapters) |
| **Legacy Telugu Translations JSON** | `backend/data/laws/bns/sections_legacy_translations.json` | Verified (referenced by `backend/database.py` as `BNS_LEGACY_JSON_PATH`) |
| **Pre-Translation Backup JSON** | `backend/data/laws/bns/bns_sections_translation_backup.json` | Verified (byte-identical to `sections.json`) |
| **Original English BNS PDF** | `backend/data/laws/bns/source.pdf` | Verified |
| **Active SQLite Database** | `backend/data/lexindia.db` | Verified via `backend/database.py` (`DATABASE_PATH = DATA_DIR / "lexindia.db"`) |
| **Prepared Outputs Directory** | `backend/data/laws/bns/prepared/` | Verified (5 Task 1 files + this Task 1.1 report) |

---

## 2. Complete Directory Comparison

Both `backend/data/bns/` and `backend/data/laws/bns/` were inspected recursively.

### A. Contents of `backend/data/bns/` (Duplicate Location)

| Relative Path | Classification | Size (bytes) | Last Modified | SHA-256 |
|---|---|---:|---|---|
| `prepared/` | Directory | — | — | — |
| `prepared/bns_chapters_prepared.json` | Duplicate Prepared Output | 14,554 | `2026-11-18T14:49:59.351166` | `bff7fc841b819898891b829b2d197c8369c36a1464d40d5c58d702f90e6c3b8d` |
| `prepared/bns_data_issues.json` | Duplicate Prepared Output | 18,441 | `2026-11-18T14:49:59.353169` | `a3f8671af9daa153cbaf24eff12075d43fe39781e597794e14dbeaf2a84ae6b5` |
| `prepared/bns_data_validation_report.md` | Duplicate Prepared Report | 15,221 | `2026-11-18T14:51:47.504084` | `651dd358e36ae7c1329f1bae48955d33c76da8c490a02115a1c9040cef9943ad` |
| `prepared/bns_import_mapping.md` | Duplicate Prepared Report | 8,229 | `2026-11-18T14:51:47.505084` | `c88ab8a1a9545f2c4a2289456f12478886de043528903929848327cf24427dbd` |
| `prepared/bns_prepared.json` | Duplicate Prepared Output | 1,875,891 | `2026-11-18T14:49:59.350156` | `673d63087e6fd51cf215588710c68bd9a43215e6da513d0116926a3737d7863e` |

**Finding:** There are **no** original source files, canonical files, backups, or unique BNS artifacts under `backend/data/bns/`. It contains strictly the duplicate `prepared/` folder of 5 files.

### B. Contents of `backend/data/laws/bns/` (Authoritative Location)

| Relative Path | Classification | Size (bytes) | Last Modified | SHA-256 |
|---|---|---|---|---|
| `DATA for BNS APP mainworkbook.xlsx` | Original Source Workbook | 283,903 | `2026-11-11T14:03:08.638446` | `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c` |
| `source.pdf` | Original English BNS PDF | 896,392 | `2026-10-20T14:22:10.649848` | `ff92dcc72778944011807644b6033b1140ddbe6d7e9f82ac32fd419dae03aa86` |
| `sections.json` | Canonical English Sections JSON | 1,271,886 | `2026-11-05T00:07:13.350206` | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` |
| `chapters.json` | Canonical English Chapters JSON | 5,654 | `2026-11-05T00:07:13.350206` | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` |
| `bns_sections_translation_backup.json` | Backup (identical to `sections.json`) | 1,271,886 | `2026-11-05T00:07:13.350206` | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` |
| `sections_legacy_translations.json` | Previous Translation Dataset | 1,457,432 | `2026-10-29T17:11:11.981781` | `4f91422056793b1ce02b2863d190d32a6782a0dfd9fde0afae5e8db17481cd4d` |
| `prepared/` | Directory | — | — | — |
| `prepared/bns_chapters_prepared.json` | Prepared Chapter Dataset | 14,554 | `2026-11-18T14:49:59.370469` | `bff7fc841b819898891b829b2d197c8369c36a1464d40d5c58d702f90e6c3b8d` |
| `prepared/bns_data_issues.json` | Prepared Issues Registry | 18,441 | `2026-11-18T14:49:59.371507` | `a3f8671af9daa153cbaf24eff12075d43fe39781e597794e14dbeaf2a84ae6b5` |
| `prepared/bns_data_validation_report.md` | Task 1 Validation Report | 15,221 | `2026-11-18T14:51:47.505084` | `651dd358e36ae7c1329f1bae48955d33c76da8c490a02115a1c9040cef9943ad` |
| `prepared/bns_import_mapping.md` | Task 1 Import Mapping Spec | 8,229 | `2026-11-18T14:51:47.506091` | `c88ab8a1a9545f2c4a2289456f12478886de043528903929848327cf24427dbd` |
| `prepared/bns_prepared.json` | Prepared Section Dataset | 1,875,891 | `2026-11-18T14:49:59.369171` | `673d63087e6fd51cf215588710c68bd9a43215e6da513d0116926a3737d7863e` |

*(No references to `backend/data/bns` exist in backend `.py` source files, which consistently use `LAWS_DIR = DATA_DIR / "laws"`.)*

---

## 3. Duplicate-File Comparison Results

SHA-256 checksums and exact byte sizes were computed for all 5 prepared files in both directories:

| File | Size Match | SHA-256 Match | Result |
|---|---|---|---|
| `bns_prepared.json` | 1,875,891 == 1,875,891 | `673d6308...` == `673d6308...` | **Byte-identical** |
| `bns_chapters_prepared.json` | 14,554 == 14,554 | `bff7fc84...` == `bff7fc84...` | **Byte-identical** |
| `bns_data_issues.json` | 18,441 == 18,441 | `a3f8671a...` == `a3f8671a...` | **Byte-identical** |
| `bns_data_validation_report.md` | 15,221 == 15,221 | `651dd358...` == `651dd358...` | **Byte-identical** |
| `bns_import_mapping.md` | 8,229 == 8,229 | `c88ab8a1...` == `c88ab8a1...` | **Byte-identical** |

**Conclusion:** All five complete prepared outputs already exist under `backend/data/laws/bns/prepared/`, and the copies under `backend/data/bns/prepared/` are 100% byte-identical duplicates created because Task 1 wrote outputs to both paths.

---

## 4. Recommended Single BNS Directory Structure

No files or directories were moved, renamed, or deleted during Task 1.1. Upon your explicit approval, `backend/data/bns/` can be safely removed so that `backend/data/laws/bns/` serves as the sole BNS directory:

```text
backend/
└── data/
    └── laws/
        └── bns/
            ├── DATA for BNS APP mainworkbook.xlsx
            ├── source.pdf
            ├── sections.json
            ├── chapters.json
            ├── bns_sections_translation_backup.json
            ├── sections_legacy_translations.json
            └── prepared/
                ├── bns_prepared.json
                ├── bns_chapters_prepared.json
                ├── bns_data_validation_report.md
                ├── bns_import_mapping.md
                ├── bns_data_issues.json
                └── bns_task_1_1_verification_report.md
```

**Recommended cleanup (pending approval):** Remove the redundant `backend/data/bns/` directory and its 5 duplicate files once approved. All source, canonical, legacy, backup, and prepared BNS files remain intact inside `backend/data/laws/bns/`.

---

## 5. Exact IPC Classification Discrepancy & Explanation

### A. Reported vs. Actual Total
Task 1 reported: `263 + 78 + 15 + 1 = 357` (short by **1** record out of **358**).

### B. Exact Omitted Section Identified
- **BNS Section Number:** `"326"` (Workbook Row `328`, `ORIGINAL DATA` worksheet)
- **Original Workbook Cell Value (`పాత IPC సెక్షన్`):** `'430,'` (Excel cell stored as Python `str` because of the trailing comma)
- **Prepared `bns_prepared.json` Values for Section `"326"`:**
  - `ipc_original`: `"430,"` (preserved)
  - `related_ipc_sections`: `["430"]`
  - `is_new_provision`: `false`

### C. Root Cause of the 357 vs. 358 Discrepancy
1. During initial workbook cell-type inspection, raw Excel cell types in Column 8 (`పాత IPC సెక్షన్`) were counted as:
   - `int` cells: **263**
   - `other_str` cells: **79** (which included `'430,'` at Section 326)
   - `new_label` cells: **15**
   - `None` cell: **1** (Section 358)
   - Raw cell sum: `263 + 79 + 15 + 1 = 358`.
2. During dataset generation (`bns_data_issues.json`), the parser split `'430,'` on `,` and stripped empty tokens, producing `related_ipc_sections = ["430"]` (length 1, no hyphen, `.isdigit() == True`).
3. Because the complex-IPC filter checked only the *parsed* list (`len(related_ipc) > 1 or '-' in related_ipc[0] or not related_ipc[0].isdigit()`), Section **326** (`'430,'`) was excluded from `complex_and_nonstandard_ipc_references` (**78** instead of **79**).
4. The Task 1 report then combined the raw Excel `int` count (**263**) with the post-parse `complex_ipc_count` (**78**) + **15** + **1** = **357**, silently dropping Section **326** from the summary count even though Section 326 was present in `bns_prepared.json`.

*(Note: By contrast, Section 324 `'425,426,427,440.'` had 4 items after stripping the trailing period, so `len > 1` kept it in the 78 count.)*

---

## 6. Corrected Mutually Exclusive IPC Classification (Total = 358)

Every section from `"1"` to `"358"` is classified into **exactly one** mutually exclusive primary category based on its **actual original workbook cell value** in `ORIGINAL DATA` (Column 8), with zero double-counting:

| Primary Mutually Exclusive Category | Definition (Based on Raw Workbook Cell) | Count | Percentage |
|---|---|---:|---:|
| **Single numeric reference** | Integer or pure digits only (e.g., `1`, `57`, `302`) | **263** | 73.46% |
| **Multiple numeric references** | Two or more pure digits separated cleanly by commas (e.g., `54, 55`) | **32** | 8.94% |
| **Range reference** | Explicit range using `-`, `TO`, or Telugu `నుండి` | **5** | 1.40% |
| **Alphanumeric or subsection reference** | Single reference containing letters or parentheses (e.g., `108 A`, `376AB`, `228A(3)`) | **36** | 10.06% |
| **Mixed reference (multiple alphanumeric)** | Comma-separated multiple entries where at least one is alphanumeric | **4** | 1.12% |
| **Non-standard punctuation / formatting anomaly** | Trailing period or trailing comma in raw cell | **2** | 0.56% |
| **Intentional new BNS provision** | Telugu label `కొత్త సెక్షన్` or `క్రొత్తగా చేర్చబడింది` | **15** | 4.19% |
| **Intentionally blank IPC reference** | Empty/null cell (Section 358: Repeal & savings of IPC) | **1** | 0.28% |
| **Unrecognized or unresolved source value** | Unparseable value | **0** | 0.00% |
| **TOTAL** | **All BNS sections (`"1"` to `"358"`)** | **358** | **100.00%** |

### Complete Registry of Non-Single-Numeric & Unusual IPC Records (95 Sections)

#### A. Range References (5 sections)
| BNS Sec | Original Cell Value | `ipc_original` | `related_ipc_sections` | Format Note |
|---|---|---|---|---|
| `2` | `'2 నుండి 52'` | `"2 నుండి 52"` | `["2-52"]` | Telugu range (`నుండి`) |
| `3` | `'6 నుండి 52'` | `"6 నుండి 52"` | `["6-52"]` | Telugu range (`నుండి`) |
| `139` | `'359-363'` | `"359-363"` | `["359-363"]` | Hyphenated range |
| `317` | `'421-424'` | `"421-424"` | `["421-424"]` | Hyphenated range |
| `334` | `'461 TO 462'` | `"461 TO 462"` | `["461-462"]` | Uppercase `TO` range |

#### B. Multiple Numeric References (32 sections)
- `5`: `'54, 55'` -> `["54", "55"]`
- `110`: `'310, 311'` -> `["310", "311"]`
- `114`: `'319, 323'` -> `["319", "323"]`
- `115`: `'320, 325'` -> `["320", "325"]`
- `118`: `'327, 329'` -> `["327", "329"]`
- `119`: `'332, 333'` -> `["332", "333"]`
- `120`: `'334, 335'` -> `["334", "335"]`
- `122`: `'337, 338'` -> `["337", "338"]`
- `126`: `'339, 341'` -> `["339", "341"]`
- `127`: `'340, 342'` -> `["340", "342"]`
- `132`: `'347, 348'` -> `["347", "348"]`
- `134`: `'350, 352'` -> `["350", "352"]`
- `135`: `'351, 352'` -> `["351", "352"]`
- `146`: `'370, 371'` -> `["370", "371"]`
- `161`: `'133, 134'` -> `["133", "134"]`
- `188`: `'261, 262, 263'` -> `["261", "262", "263"]`
- `189`: `'141, 143'` -> `["141", "143"]`
- `191`: `'146, 147'` -> `["146", "147"]`
- `202`: `'159, 160'` -> `["159", "160"]`
- `227`: `'191, 193'` -> `["191", "193"]`
- `228`: `'192, 193'` -> `["192", "193"]`
- `270`: `'268, 290'` -> `["268", "290"]`
- `303`: `'378, 379'` -> `["378", "379"]`
- `307`: `'383, 384'` -> `["383", "384"]`
- `308`: `'390, 392'` -> `["390", "392"]`
- `309`: `'391, 395'` -> `["391", "395"]`
- `311`: `'393, 395'` -> `["393", "395"]`
- `314`: `'405, 406'` -> `["405", "406"]`
- `316`: `'415, 417, 420'` -> `["415", "417", "420"]`
- `318`: `'425, 426'` -> `["425", "426"]`
- `319`: `'435, 436'` -> `["435", "436"]`
- `356`: `'499, 500'` -> `["499", "500"]`

#### C. Alphanumeric or Subsection References (36 sections)
- **Internal space formatting (4 sections):** `47` (`'108 A'`), `80` (`'304 B'`), `85` (`'498 A'`), `86` (`'498 A'`)
- **Subsection parenthesis (1 section):** `73` (`'228A(3)'`)
- **Standard alphanumeric (31 sections):** `61` (`'120A'`), `65` (`'376AB'`), `66` (`'376A'`), `67` (`'376B'`), `68` (`'376C'`), `70` (`'376D'`), `71` (`'376E'`), `72` (`'228A'`), `75` (`'354A'`), `76` (`'354B'`), `77` (`'354C'`), `78` (`'354D'`), `137` (`'354B'`), `145` (`'364A'`), `147` (`'124A'`), `149` (`'121A'`), `152` (`'124A'`), `168` (`'171A'`), `172` (`'171G'`), `173` (`'171H'`), `174` (`'171I'`), `177` (`'489A'`), `178` (`'489B'`), `179` (`'489C'`), `180` (`'489D'`), `181` (`'489E'`), `196` (`'153A'`), `197` (`'153B'`), `252` (`'216A'`), `255` (`'225B'`), `297` (`'294A'`)

#### D. Mixed / Multiple Alphanumeric References (4 sections)
- `124`: `'326A, 326B'` -> `["326A", "326B"]`
- `169`: `'171B, 171E'` -> `["171B", "171E"]`
- `170`: `'171C, 171F'` -> `["171C", "171F"]`
- `171`: `'171D, 171F'` -> `["171D", "171F"]`

#### E. Non-Standard Punctuation / Formatting Anomalies (2 sections)
- `324`: `'425,426,427,440.'` (missing spaces after commas + trailing period `.`) -> `ipc_original: "425,426,427,440."`, `related_ipc_sections: ["425", "426", "427", "440"]`
- `326`: `'430,'` (trailing comma `,`, **the exact section omitted in Task 1's 357 count**) -> `ipc_original: "430,"`, `related_ipc_sections: ["430"]`

#### F. Intentional New BNS Provisions (15 sections)
- `48`: `'క్రొత్తగా చేర్చబడింది '` (trailing space in raw Excel cell; `ipc_original: "క్రొత్తగా చేర్చబడింది"`, `is_new_provision: true`, `related_ipc_sections: []`)
- `69`, `95`, `96`, `97`, `106`, `111`, `112`, `113`, `175`, `198`, `222`, `223`, `226`, `248`: `'కొత్త సెక్షన్'` (`is_new_provision: true`, `related_ipc_sections: []`)

#### G. Intentionally Blank IPC Reference (1 section)
- `358`: `None` (Repeal and savings of IPC 1861; `ipc_original: null`, `is_new_provision: false`, `related_ipc_sections: []`)

---

## 7. Chapter Grouping & Primary Chapter-Name Selection Analysis

### A. Rule Used to Select Primary `chapter_name` in `bns_chapters_prepared.json`
By comparing all 19 entries in `bns_chapters_prepared.json` against the 358 workbook rows:

- **Exact Selection Rule:** **First-encountered chapter name in workbook row order** (`distinct_names[0]`, after `.strip()`).
- **Was the most frequent name selected?** **No.** In 4 chapters (Chapters 5, 6, 7, and 13), the first-encountered name is **not** the most frequent name in that chapter (e.g., Chapter 13 uses `'ప్రభుత్వ సేవకుల ధిక్కరణ'` [18 rows] instead of `'తప్పుడు సాక్ష్యం'` [43 rows]; Chapter 6 uses `'మానవ శరీరం'` [1 row] instead of `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు'` [25 rows]).
- **Was an official BNS chapter title substituted?** **No.** All names come strictly from workbook column `అధ్యాయం_పేరు`.

### B. Complete Chapter Grouping Table (Workbook vs. Prepared vs. Canonical BNS)

| WB `అధ్యాయం_సంఖ్య` | WB Sec Range (Count) | Prepared `chapter_name` (First Encountered) | All Distinct `supplied_chapter_names` (with Exact WB Section Ranges & Counts) | Official Canonical BNS Chapter (`chapters.json`) |
|---|---|---|---|---|
| `అధ్యాయం-1` | 1–3 (3) | `ప్రారంభం` | `ప్రారంభం` (1–3: 3) | Ch 1 `PRELIMINARY` (1–3) |
| `అధ్యాయం-2` | 4–13 (10) | `నేరాలు శిక్షలు` | `నేరాలు శిక్షలు` (4–13: 10) | Ch 2 `OF PUNISHMENTS` (4–13) |
| `అధ్యాయం-3` | 14–44 (31) | `సాదారణ మినహాయింపులు` | `సాదారణ మినహాయింపులు` (14–33: 20), `వ్యక్తిగత ఆత్మరక్షణ` (34–42: 9), `వ్యక్తిగత ప్రైవేటు  రక్షణ` (43–44: 2) | Ch 3 `GENERAL EXCEPTIONS` (14–44) |
| `అధ్యాయం-4` | 45–62 (18) | `దుష్ప్రేరణ` | `దుష్ప్రేరణ` (45–60: 16), `నేరపూరిత కుట్ర` (61: 1), `నేర ప్రయత్నం` (62: 1) | Ch 4 `OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT` (45–62) |
| `అధ్యాయం-5` | 63–99 (37) | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు` | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు` (63–73: 11), `మహిళల పై నేరపూరిత బలప్రయోగం` (74–79: 6), `వివాహ సంబంధిత నేరాలు` (80–87: 8), `మహిళలు & పిల్లలు` (88–99: 12) | Ch 5 `OF OFFENCES AGAINST WOMAN AND CHILD` (63–99) |
| `అధ్యాయం-6` | 100–125 (26) | `మానవ శరీరం` | `మానవ శరీరం` (100: 1), `మానవ శరీరం పై ప్రబావం చూపే నేరాలు` (101–125: 25) | Ch 6 `OF OFFENCES AFFECTING THE HUMAN BODY` (100–146) |
| `అధ్యాయం-7` | 126–158 (33) | `అక్రమ నిర్బంధం` | `అక్రమ నిర్బంధం` (126–127: 2), `చెడు ఉద్దేశంతో బలప్రయోగం` (128–146: 19), `దేశంపై నేరాలు` (147–158: 12) | Ch 6 (126–146) + Ch 7 `OF OFFENCES AGAINST THE STATE` (147–158) |
| `అధ్యాయం-8` | 159–167 (9) | `సైనిక దళాల నేరాలు` | `సైనిక దళాల నేరాలు` (159–167: 9) | Ch 8 `OF OFFENCES RELATING TO THE ARMY, NAVY AND AIR FORCE` (159–168) |
| `అధ్యాయం-9` | 168–175 (8) | `ఎన్నికల నేరాలు` | `ఎన్నికల నేరాలు` (168–175: 8) | Ch 8 (168) + Ch 9 `OF OFFENCES RELATING TO ELECTIONS` (169–177) |
| `అధ్యాయం-10` | 176–188 (13) | `నాణేలు, స్టాంపులు` | `నాణేలు, స్టాంపులు` (176–188: 13) | Ch 9 (176–177) + Ch 10 `OF OFFENCES RELATING TO COIN...` (178–188) |
| `అధ్యాయం-11` | 189–202 (14) | `ప్రజా ప్రశాంతత` | `ప్రజా ప్రశాంతత` (189–202: 14) | Ch 11 `PUBLIC TRANQUILLITY` (189–197) + Ch 12 (198–202) |
| `అధ్యాయం-12` | 203–205 (3) | `ప్రభుత్వ సేవకుల ధిక్కరణ` | `ప్రభుత్వ సేవకుల ధిక్కరణ` (203–205: 3) | Ch 12 `OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS` (198–205) |
| `అధ్యాయం-13` | 206–269 (64) | `ప్రభుత్వ సేవకుల ధిక్కరణ` | `ప్రభుత్వ సేవకుల ధిక్కరణ` (206–223: 18), `ప్రభుత్వ ఉద్యోగి చట్టం ప్రకారం చేయగల హక్కులు/పనులు` (224–226: 3), `తప్పుడు సాక్ష్యం` (227–269: 43) | Ch 13 `CONTEMPTS...` (206–226) + Ch 14 `FALSE EVIDENCE...` (227–269) |
| `అధ్యాయం-14` | 270–297 (28) | `ప్రజా ఆరోగ్యం & భద్రత` | `ప్రజా ఆరోగ్యం & భద్రత` (270–297: 28) | Ch 15 `PUBLIC HEALTH, SAFETY...` (270–297) |
| `అధ్యాయం-15` | 298–302 (5) | `మతపరమైన నేరాలు` | `మతపరమైన నేరాలు` (298–302: 5) | Ch 16 `OF OFFENCES RELATING TO RELIGION` (298–302) |
| *(Ch 16 absent)* | — | — | — | *(Covered by WB `అధ్యాయం-15`)* |
| `అధ్యాయం-17` | 303–334 (32) | `ఆస్తిపై నేరాలు` | `ఆస్తిపై నేరాలు` (303–319: 17), `మోసపూరిత చర్యలు...` (320–323: 4), `అరాచకాలు` (324–328: 5), `అఘాయిత్యాలు` (329–334: 6) | Ch 17 `OF OFFENCES AGAINST PROPERTY` (303–334) |
| `అధ్యాయం-18` | 335–350 (16) | `పత్రాలు మరియు మార్కులపై నేరాలు` | `పత్రాలు మరియు మార్కులపై నేరాలు` (335–344: 10), `ఆస్తులకు   సంభందించిన గుర్తులు` (345–350: 6) | Ch 18 `DOCUMENTS AND PROPERTY MARKS` (335–350) |
| `అధ్యాయం-19` | 351–357 (7) | `నేర పూరితమైన బెదిరింపు` | `నేర పూరితమైన బెదిరింపు` (351–355: 5), `పరువు నష్టం` (356: 1), `నేరపూరిత బెదిరింపు` (357: 1) | Ch 19 `CRIMINAL INTIMIDATION... DEFAMATION` (351–357) |
| `అధ్యాయం-20` | 358 (1) | `రద్దు చేయట భద్రపరచుట` | `రద్దు చేయట భద్రపరచుట` (358: 1) | Ch 20 `REPEAL AND SAVINGS` (358) |

### C. Verification of Preservation & Misleading Chapter Metadata
1. **Section-level preservation:** Verified **0 mismatches** between `bns_prepared.json` (`chapter_number_supplied`, `chapter_name`) and the workbook (with `.strip()` removing trailing whitespace on 102 cells).
2. **Distinct names preservation:** Verified every distinct supplied chapter name is preserved in `supplied_chapter_names` inside `bns_chapters_prepared.json`.
3. **Chapter metadata that would be misleading if displayed as official chapter titles:**
   - **Chapter 7 (`అధ్యాయం-7`):** Primary `chapter_name` is `'అక్రమ నిర్బంధం'` (*Wrongful Confinement*, from Secs 126–127), whereas Official BNS Chapter VII is *Offences Against the State* (`దేశంపై నేరాలు`, Secs 147–158). Displaying `'అక్రమ నిర్బంధం'` as the Chapter 7 title would be factually incorrect.
   - **Chapter 12 (`అధ్యాయం-12`):** Named `'ప్రభుత్వ సేవకుల ధిక్కరణ'` (*Contempt of Public Servants*), which is actually the Chapter XIII heading, and covers only Secs 203–205 (while Secs 198–202 were placed under `అధ్యాయం-11`).
   - **Chapter 13 (`అధ్యాయం-13`):** Primary name `'ప్రభుత్వ సేవకుల ధిక్కరణ'` omits *False Evidence & Offences Against Public Justice* (`తప్పుడు సాక్ష్యం`, 43 of the 64 sections merged into Chapter 13).
   - **Chapters 14 & 15 (`అధ్యాయం-14`, `అధ్యాయం-15`):** Chapter numbers are shifted down by 1 relative to official BNS (`అధ్యాయం-14` holds Official Ch 15; `అధ్యాయం-15` holds Official Ch 16).
   - **Chapters 3, 4, 5, 6, 17, 18, 19:** First-encountered names reflect partial topic headings (e.g., `దుష్ప్రేరణ` omits Conspiracy & Attempt; `నేర పూరితమైన బెదిరింపు` omits Defamation; `మానవ శరీరం` is an abbreviated label on Sec 100 only; minor spelling/spacing typos exist in `'సాదారణ'`, `'ప్రబావం'`, `'సంభందించిన'`, `'రద్దు చేయట'`).

---

## 8. Chapter 16 Investigation

- **Why `అధ్యాయం-16` is missing:**
  1. In the workbook, `అధ్యాయం-13` did not end at Section 226 (official BNS Chapter XIII boundary). Instead, it continued through Section 269, absorbing all 43 sections of official BNS Chapter XIV (*Of False Evidence and Offences Against Public Justice*, Secs 227–269).
  2. Consequently, the next two chapter numbers in the workbook shifted down by 1:
     - Sections **270–297** (official Chapter XV) were numbered `అధ్యాయం-14` (`ప్రజా ఆరోగ్యం & భద్రత`).
     - Sections **298–302** (official Chapter XVI, *Of Offences Relating to Religion*) were numbered `అధ్యాయం-15` (`మతపరమైన నేరాలు`).
  3. At Section **303** (official Chapter XVII, *Of Offences Against Property*), the workbook switched to `అధ్యాయం-17`, skipping `అధ్యాయం-16` entirely.
- **Affected Sections:**
  - Directly missing `అధ్యాయం-16` label: Sections **298–302** (which carry `అధ్యాయం-15` in the workbook).
  - Upstream boundary-shifted chapters contributing to the offset: Sections **126–146** (in Ch 7 instead of Ch 6), **168** (in Ch 9 instead of Ch 8), **176–177** (in Ch 10 instead of Ch 9), **198–202** (in Ch 11 instead of Ch 12), **227–269** (in Ch 13 instead of Ch 14), and **270–297** (in Ch 14 instead of Ch 15).
- **Preservation:** All workbook chapter numbers and names were preserved verbatim in `bns_prepared.json` and `bns_chapters_prepared.json` without reconstruction or renumbering.

---

## 9. Prepared JSON & Output Verification Results

All 5 existing files in `backend/data/laws/bns/prepared/` were re-verified read-only:

| File | Check | Result | Findings |
|---|---|---|---|
| `bns_prepared.json` | JSON syntax & load | **PASS** | Valid JSON array of 358 dicts |
| `bns_prepared.json` | Section count & IDs | **PASS** | 358 unique string IDs (`"1"`–`"358"`), ordered 1..358 |
| `bns_prepared.json` | Telugu content (`text_te`, `heading_te`) | **PASS** | 0 mismatches vs workbook (`text_te` 100% verbatim including newlines; 3 `heading_te` `.strip()`-ed) |
| `bns_prepared.json` | English content (`heading_en`, `text_en`) | **PASS** | 0 mismatches vs canonical `sections.json` |
| `bns_prepared.json` | Original IPC (`ipc_original`) | **PASS** | 0 mismatches vs workbook (`Sec 48` trailing space `.strip()`-ed; `Sec 358` `null`) |
| `bns_prepared.json` | Keywords (`keywords_raw`) | **PASS** | 0 mismatches vs workbook (`keywords_raw` 100% verbatim; `keywords` array parsed & deduplicated) |
| `bns_prepared.json` | Chapter values | **PASS** | 0 mismatches vs workbook (`.strip()` applied to trailing whitespace on 102 cells) |
| `bns_chapters_prepared.json` | JSON syntax & structure | **PASS** | Valid JSON array of 19 chapters covering all 358 sections |
| `bns_data_issues.json` | JSON syntax & accuracy | **PASS WITH WARNINGS** | Valid JSON; `complex_ipc_count: 78` omits Section `326` (`'430,'`) |
| `bns_data_validation_report.md` | Narrative accuracy | **WARNING** | Contains the `357` IPC sum omission (`263+78+15+1`), and Section 4B lists inaccurate sub-ranges for Chapters 3, 5, 6, 7, 13, and 18 (e.g., inverted Ch 5 & Ch 6 label ranges) |
| `bns_import_mapping.md` | Mapping documentation | **PASS** | Accurate field mapping and schema gap analysis |

---

## 10. Non-Interference Verification (Evidence)

1. **Workbook, Canonical JSONs, Backups, PDF, BNSS & BSA Timestamps/Checksums:**
   - `DATA for BNS APP mainworkbook.xlsx`: `mtime=2026-11-11T14:03:08.638446`, SHA-256 `97cc6af9...` (unchanged)
   - `backend/data/laws/bns/sections.json`: `mtime=2026-11-05T00:07:13.350206`, SHA-256 `bcdaf171...` (unchanged)
   - `backend/data/laws/bns/chapters.json`: `mtime=2026-11-05T00:07:13.350206`, SHA-256 `fb9bb955...` (unchanged)
   - `backend/data/laws/bnss/sections.json`: `mtime=2026-11-05T00:40:36.970624`, SHA-256 `3ff1562b...` (untouched)
   - `backend/data/laws/bnss/chapters.json`: `mtime=2026-11-05T00:40:36.972145`, SHA-256 `38923291...` (untouched)
   - `backend/data/laws/bsa/sections.json`: `mtime=2026-11-08T10:48:21.943481`, SHA-256 `0b687892...` (untouched)
   - `backend/data/laws/bsa/chapters.json`: `mtime=2026-11-08T10:48:21.945496`, SHA-256 `6b765e28...` (untouched)
2. **SQLite Database (`backend/data/lexindia.db`):**
   - File state: `size=4,464,640`, `mtime=2026-11-08T10:50:18.013764`, SHA-256 `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` (unchanged since Nov 8, 2026).
   - Read-only connection (`?mode=ro`):
     - `PRAGMA integrity_check`: `ok`
     - `PRAGMA foreign_key_check`: `[]` (0 violations)
     - Row counts: `acts=3`, `chapters=71` (BNS 20, BNSS 39, BSA 12), `sections=1,059` (BNS 358, BNSS 531, BSA 170), `bns_sections=358`.
3. **Git Working Tree (`git status --short`):**
   - Only pre-existing uncommitted edit: ` M backend/extraction/config.py` (a single trailing space on `DATA_DIR = BASE_DIR / "data" ` present prior to this task).
   - Zero backend routes, database code, frontend code, or existing prepared files were modified. Only this new report (`backend/data/laws/bns/prepared/bns_task_1_1_verification_report.md`) was created.

---

## 11. Remaining Unresolved Issues (Pre-Integration Checklist)

1. **Duplicate Directory Cleanup:** `backend/data/bns/` still exists on disk containing 5 duplicate prepared files (awaiting approval to remove).
2. **Task 1 Report & Issues File Accuracy:** In `bns_data_issues.json` and `bns_data_validation_report.md`, `complex_ipc_count` is `78` (omitting Section `326` `'430,'`), and Section 4B of `bns_data_validation_report.md` lists inaccurate section sub-ranges for Chapters 3, 5, 6, 7, 13, and 18.
3. **Chapter Number & Name Policy Decision Needed Before Integration:**
   - The workbook's chapter numbering differs from the official Gazette BNS (`chapters.json` / existing SQLite `chapters` table) for sections 126–146, 168, 176–177, 198–202, 227–269, 270–297, and 298–302, and omits Chapter 16 (`అధ్యాయం-16`).
   - Using `bns_chapters_prepared.json`'s `chapter_name` directly as official UI chapter titles would display misleading headings (especially `'అక్రమ నిర్బంధం'` for Chapter 7 and `'ప్రభుత్వ సేవకుల ధిక్కరణ'` for Chapters 12 and 13).
4. **IPC Formatting Decisions Needed Before UI Display:**
   - Decide whether display formatting should normalize minor raw quirks (`'430,'`, `'425,426,427,440.'`, `'108 A'`, `'304 B'`, `'498 A'`, `'2 నుండి 52'`, `'461 TO 462'`, `'228A(3)'`) while keeping `ipc_original` untouched.
5. **SQLite Schema Extension Required Later:**
   - Existing `sections` table lacks columns/tables for `keywords`, `related_ipc_sections`, `ipc_original`, and `is_new_provision`.

---

## 12. Final Status

**FINAL AUDIT STATUS: PASS WITH WARNINGS**

- **PASS:** All 358 BNS sections are verified present, uniquely keyed as strings (`"1"`–`"358"`), losslessly paired with canonical English statutory text and verbatim workbook Telugu text/keywords/IPC raw values; all 5 prepared files in `backend/data/laws/bns/prepared/` are valid and byte-identical to the duplicate copies; and complete non-interference with SQLite, workbook, canonical JSONs, BNSS, BSA, and code is verified.
- **WARNINGS:** Duplicate directory `backend/data/bns/` awaits approval for removal; IPC classification discrepancy (`357` vs `358`) caused by Section `326` (`'430,'`) is identified and corrected above; and workbook chapter boundary shifts, missing Chapter 16, and misleading first-encountered chapter names require an explicit policy decision prior to database integration.
