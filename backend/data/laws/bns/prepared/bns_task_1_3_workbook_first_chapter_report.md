# BNS Data Preparation — Task 1.3: Workbook-First Chapter Structure Report

**Date:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Authoritative BNS Directory:** `backend/data/laws/bns/`  
**Prepared Data Directory:** `backend/data/laws/bns/prepared/`  
**Status:** **PASS** *(All 13 Task 1.3 validation checks and non-interference checks passed)*

---

## 1. Workbook-First Chapter Policy

Per Task 1.3, the original Excel workbook (`backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`, worksheet `ORIGINAL DATA`) is established as the **single source of truth** for all chapter numbers, chapter names, chapter aliases, and section-to-chapter assignments displayed in the application:

- Workbook chapter numbers (`అధ్యాయం_సంఖ్య` $\rightarrow$ `"1"`–`"15"`, `"17"`–`"20"`) and workbook chapter names (`అధ్యాయం_పేరు`) are never overridden by official BNS statutory chapter titles or official BNS chapter numbering.
- Task 1.2's normalized application Chapter 16 assignment for Sections `298–302` (`normalized_chapter_number`, `normalized_chapter_name`, `chapter_normalization_applied`) has been **completely reversed and removed** from `bns_prepared.json`, and the synthetic application Chapter 16 record has been **removed** from `bns_chapters_prepared.json`.
- Official BNS chapter metadata (from `source.pdf` and `chapters.json`) is retained solely in clearly labeled internal-only reference fields (`official_chapter_number_ref`, `official_chapter_name_ref`, `official_chapter_references`, `official_chapter_reference_source`) and must never be used for user-facing navigation or display titles.

---

## 2. Chapter Identifiers Present in the Workbook

The workbook supplies exactly **19 chapter identifiers** covering all 358 BNS sections (`"1"`–`"358"`):

- Present: `"1"`, `"2"`, `"3"`, `"4"`, `"5"`, `"6"`, `"7"`, `"8"`, `"9"`, `"10"`, `"11"`, `"12"`, `"13"`, `"14"`, `"15"`, `"17"`, `"18"`, `"19"`, `"20"` (`"అధ్యాయం-1"` through `"అధ్యాయం-15"` and `"అధ్యాయం-17"` through `"అధ్యాయం-20"`).
- Absent: `"16"` (`"అధ్యాయం-16"`). No artificial Chapter 16 application record exists in `bns_chapters_prepared.json`.

---

## 3. Primary Chapter-Name Selection Rule & Alias Structure

- **Selection Rule (`primary_name_selection_rule`):** `"first_encountered_workbook_chapter_name"`
  - `chapter_name`: First encountered non-empty workbook `అధ్యాయం_పేరు` for that chapter number (in ascending section order).
  - `chapter_name_aliases`: All **other** distinct workbook-supplied names for that chapter (`[]` when only one distinct name was supplied).
  - `all_supplied_chapter_names`: Complete deduplicated list of distinct workbook names for that chapter, including the primary name (`[chapter_name] + chapter_name_aliases`).
- **Fidelity Rules:**
  - Zero official BNS titles substituted for `chapter_name`.
  - Zero translations, spelling corrections, or Telugu rewrites.
  - Meaningful internal spacing (e.g., `"వ్యక్తిగత ప్రైవేటు  రక్షణ"`, `"ఆస్తులకు   సంభందించిన గుర్తులు"`, `"నేర పూరితమైన బెదిరింపు"` vs `"నేరపూరిత బెదిరింపు"`) preserved verbatim.

---

## 4. Complete Workbook-First Chapter Names & Aliases (19 Chapters)

| Ch # | Supplied Label | Primary `chapter_name` (First Encountered) | `chapter_name_aliases` (Other Distinct Names) | `all_supplied_chapter_names` Count | Sections (Count) | Internal Official Ref (`official_chapter_references`) |
|---|---|---|---|---:|---|---|
| `"1"` | `అధ్యాయం-1` | `ప్రారంభం` | `[]` | 1 | `1–3` (3) | Ch 1 (1–3) |
| `"2"` | `అధ్యాయం-2` | `నేరాలు శిక్షలు` | `[]` | 1 | `4–13` (10) | Ch 2 (4–13) |
| `"3"` | `అధ్యాయం-3` | `సాదారణ మినహాయింపులు` | `["వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ"]` | 3 | `14–44` (31) | Ch 3 (14–44) |
| `"4"` | `అధ్యాయం-4` | `దుష్ప్రేరణ` | `["నేరపూరిత కుట్ర", "నేర ప్రయత్నం"]` | 3 | `45–62` (18) | Ch 4 (45–62) |
| `"5"` | `అధ్యాయం-5` | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు` | `["మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు", "మహిళలు & పిల్లలు"]` | 4 | `63–99` (37) | Ch 5 (63–99) |
| `"6"` | `అధ్యాయం-6` | `మానవ శరీరం` | `["మానవ శరీరం పై ప్రబావం చూపే నేరాలు"]` | 2 | `100–125` (26) | Ch 6 (100–125) |
| `"7"` | `అధ్యాయం-7` | `అక్రమ నిర్బంధం` | `["చెడు ఉద్దేశంతో బలప్రయోగం", "దేశంపై నేరాలు"]` | 3 | `126–158` (33) | Ch 6 (126–146), Ch 7 (147–158) |
| `"8"` | `అధ్యాయం-8` | `సైనిక దళాల నేరాలు` | `[]` | 1 | `159–167` (9) | Ch 8 (159–167) |
| `"9"` | `అధ్యాయం-9` | `ఎన్నికల నేరాలు` | `[]` | 1 | `168–175` (8) | Ch 8 (168), Ch 9 (169–175) |
| `"10"` | `అధ్యాయం-10` | `నాణేలు, స్టాంపులు` | `[]` | 1 | `176–188` (13) | Ch 9 (176–177), Ch 10 (178–188) |
| `"11"` | `అధ్యాయం-11` | `ప్రజా ప్రశాంతత` | `[]` | 1 | `189–202` (14) | Ch 11 (189–197), Ch 12 (198–202) |
| `"12"` | `అధ్యాయం-12` | `ప్రభుత్వ సేవకుల ధిక్కరణ` | `[]` | 1 | `203–205` (3) | Ch 12 (203–205) |
| `"13"` | `అధ్యాయం-13` | `ప్రభుత్వ సేవకుల ధిక్కరణ` | `["ప్రభుత్వ ఉద్యోగి చట్టం ప్రకారం చేయగల హక్కులు/పనులు", "తప్పుడు సాక్ష్యం"]` | 3 | `206–269` (64) | Ch 13 (206–226), Ch 14 (227–269) |
| `"14"` | `అధ్యాయం-14` | `ప్రజా ఆరోగ్యం & భద్రత` | `[]` | 1 | `270–297` (28) | Ch 15 (270–297) |
| `"15"` | `అధ్యాయం-15` | `మతపరమైన నేరాలు` | `[]` | 1 | `298–302` (5) | Ch 16 (298–302) |
| `"17"` | `అధ్యాయం-17` | `ఆస్తిపై నేరాలు` | `["మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం", "అరాచకాలు", "అఘాయిత్యాలు"]` | 4 | `303–334` (32) | Ch 17 (303–334) |
| `"18"` | `అధ్యాయం-18` | `పత్రాలు మరియు మార్కులపై నేరాలు` | `["ఆస్తులకు   సంభందించిన గుర్తులు"]` | 2 | `335–350` (16) | Ch 18 (335–350) |
| `"19"` | `అధ్యాయం-19` | `నేర పూరితమైన బెదిరింపు` | `["పరువు నష్టం", "నేరపూరిత బెదిరింపు"]` | 3 | `351–357` (7) | Ch 19 (351–357) |
| `"20"` | `అధ్యాయం-20` | `రద్దు చేయట భద్రపరచుట` | `[]` | 1 | `358` (1) | Ch 20 (358) |

---

## 5. Sections 298–302 & Chapter 16 Reversal (Before-and-After Comparison)

### A. Section-Level Comparison (`bns_prepared.json`)

| Section | Task 1.2 State (Before) | Task 1.3 State (After — Workbook-First) |
|---|---|---|
| `"298"`–`"302"` | `chapter_number: "15"`, `chapter_name: "మతపరమైన నేరాలు"`, **plus** `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"`; `normalized_chapter_*` **removed**; internal-only ref retained in `official_chapter_number_ref: "16"`, `official_chapter_name_ref: "OF OFFENCES RELATING TO RELIGION"` |
| `"1"`–`"297"`, `"303"`–`"358"` | Had `normalized_chapter_number`, `normalized_chapter_name`, `chapter_normalization_applied: false` | `normalized_chapter_*` **removed**; workbook `chapter_number` and `chapter_name` unchanged; internal-only `official_chapter_*_ref` retained |

### B. Chapter-Level Comparison (`bns_chapters_prepared.json`)

| Item | Task 1.2 State (Before) | Task 1.3 State (After — Workbook-First) |
|---|---|---|
| Total chapter records | 20 (`"1"`–`"20"`) | **19** (`"1"`–`"15"`, `"17"`–`"20"`) |
| Chapter `"15"` | Empty (`sections: []`, `section_count: 0`, `chapter_name: "OF OFFENCES AFFECTING THE PUBLIC HEALTH..."`) | Restored to workbook (`sections: ["298", "299", "300", "301", "302"]`, `section_count: 5`, `chapter_name: "మతపరమైన నేరాలు"`, `chapter_name_aliases: []`) |
| Chapter `"16"` | Synthetic chapter (`"OF OFFENCES RELATING TO RELIGION"`, sections `298–302`) | **Removed from application chapter list** (confirmed absent per workbook) |
| Primary `chapter_name` (all chapters) | Official English BNS title | **First-encountered workbook Telugu chapter name** |
| `chapter_name_aliases` | Contained ALL workbook names (including primary) | Contains **all other distinct workbook names** excluding primary `chapter_name`; full set preserved in `all_supplied_chapter_names` |

---

## 6. Validation Results (All 13 Task 1.3 Checks + Non-Interference)

| # | Validation Requirement | Result | Details |
|---|---|---|---|
| 1 | All 358 sections remain present | **PASS** | `len(bns_prepared.json) == 358` |
| 2 | All section numbers remain unique | **PASS** | 358 unique strings `"1"`–`"358"` |
| 3 | Every section's chapter number matches original workbook | **PASS** | 0 mismatches across all 358 rows |
| 4 | Every section's chapter name matches original workbook | **PASS** | 0 mismatches after `.strip()` (trailing Excel cell space trimmed on 102 cells in Task 1; internal spacing & spelling 100% preserved) |
| 5 | All distinct workbook chapter names preserved | **PASS** | All 36 distinct names across 19 chapters preserved in `all_supplied_chapter_names` |
| 6 | All aliases traceable to original workbook cells | **PASS** | Every alias matches original workbook `అధ్యాయం_పేరు`; 0 duplicates; `chapter_name not in chapter_name_aliases` |
| 7 | Chapter records reflect workbook's actual chapter identifiers | **PASS** | Exactly `["1".."15", "17".."20"]` (19 records, sum `section_count == 358`) |
| 8 | No artificial Chapter 16 application chapter created | **PASS** | `"16"` is absent from `bns_chapters_prepared.json` |
| 9 | Sections 298–302 remain assigned to workbook Chapter 15 | **PASS** | All 5 sections have `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"`, and Chapter `"15"` lists `["298", "299", "300", "301", "302"]` |
| 10 | English statutory text remains unchanged | **PASS** | 0 mismatches vs canonical `sections.json` |
| 11 | Telugu content remains unchanged | **PASS** | 0 mismatches vs workbook `వివరణ ` & `సెక్షన్_పేరు` |
| 12 | IPC values remain unchanged | **PASS** | 0 mismatches vs workbook `పాత IPC సెక్షన్` and Task 1 baseline |
| 13 | Keywords remain unchanged | **PASS** | 0 mismatches vs workbook `కీవర్డ్స్ (Search Terms)` and Task 1 baseline |
| 14 | Non-interference (Workbook, canonical JSON, SQLite, `backend/data/bns/`, BNSS/BSA, code) | **PASS** | SHA-256 hashes verified unchanged (`lexindia.db`: `745defb6...`, `sections.json`: `bcdaf171...`, `chapters.json`: `fb9bb955...`, workbook: `97cc6af9...`, `backend/data/bns/prepared/bns_prepared.json`: `673d6308...`) |

---

## 7. Exact List of Modified & Created Files

### Modified Files (in `backend/data/laws/bns/prepared/` only)
1. [bns_chapters_prepared.json](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_chapters_prepared.json)
2. [bns_prepared.json](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_prepared.json)
3. [bns_import_mapping.md](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_import_mapping.md)

### Newly Created Report
4. [bns_task_1_3_workbook_first_chapter_report.md](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_task_1_3_workbook_first_chapter_report.md)

### Untouched Artifacts Confirmed
- `backend/data/bns/` (not deleted or modified)
- `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`
- `backend/data/laws/bns/sections.json` and `chapters.json`
- `backend/data/lexindia.db`
- All backend Python code, frontend Dart code, BNSS, and BSA datasets.

---

## 8. Remaining Issues & Ambiguities (For Future Integration)

1. **Duplicate Directory Cleanup:** `backend/data/bns/` still holds the stale Task 1 copy of the 5 prepared files and awaits your separate approval to remove.
2. **Duplicate Telugu Name Across Chapters 12 & 13:** In the workbook, Chapter 12 (`అధ్యాయం-12`, Secs 203–205) and the first 18 sections of Chapter 13 (`అధ్యాయం-13`, Secs 206–223) share the exact same primary `chapter_name`: `"ప్రభుత్వ సేవకుల ధిక్కరణ"`. Both are preserved faithfully per the workbook-first rule; UI navigation should display `chapter_number` alongside `chapter_name` (e.g., `అధ్యాయం-12` vs `అధ్యాయం-13`) so users can distinguish them cleanly.
3. **Trailing Cell Whitespace in Workbook:** 102 cells in workbook `అధ్యాయం_పేరు` end with a trailing space (`' '`); Task 1 `.strip()`-ed leading/trailing cell padding while preserving all meaningful internal spacing and spelling (`"వ్యక్తిగత ప్రైవేటు  రక్షణ"`, `"ఆస్తులకు   సంభందించిన గుర్తులు"`).
4. **Existing SQLite State vs. Workbook-First Target:** Currently `backend/data/lexindia.db` holds 20 canonical BNS chapters (`1–20`) in `chapters` and links `sections.chapter_number` to those 20 chapters. When database integration is approved, BNS records in `chapters` and `sections` will need to be synchronized to the 19 workbook-first chapters (and old Chapter 16 row removed/deactivated for BNS).
5. **Task 1 Report Artifacts:** `bns_data_issues.json` and `bns_data_validation_report.md` from Task 1 still reflect the pre-Task 1.3 `357` IPC summary note (already documented and corrected in [bns_task_1_1_verification_report.md](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_task_1_1_verification_report.md)).
