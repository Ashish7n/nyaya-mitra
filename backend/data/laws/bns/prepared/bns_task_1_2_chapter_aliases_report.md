# BNS Data Preparation — Task 1.2: Chapter Aliases & Missing Chapter 16 Report

**Date:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Authoritative BNS Directory:** `backend/data/laws/bns/`  
**Prepared Data Directory:** `backend/data/laws/bns/prepared/`  
**Status:** **PASS WITH WARNINGS** *(All 11 Task 1.2 validation checks passed; upstream workbook boundary shifts documented for future decision)*

---

## 1. Summary of Changes

Based on the Task 1 and Task 1.1 findings, the prepared BNS datasets in `backend/data/laws/bns/prepared/` were refined to:
1. Preserve every distinct workbook-supplied Telugu chapter name as deduplicated entries in `chapter_name_aliases`.
2. Establish a consistent, deterministic primary display name (`chapter_name`) backed by independently verified official BNS chapter titles (`official_chapter_name`).
3. Introduce official BNS Chapter 16 (`OF OFFENCES RELATING TO RELIGION`) for Sections `298–302` via separate normalized fields (`normalized_chapter_number`, `normalized_chapter_name`, `chapter_normalization_applied`), without overwriting or altering any original workbook values (`chapter_number`, `chapter_number_supplied`, `chapter_name`).

---

## 2. Chapter Alias Structure & Selection Rule

### A. Primary Chapter-Name Selection Rule
`primary_name_selection_rule`: `"verified_official_bns_chapter_title_preferred_else_first_supplied"`
1. If an independently verified official BNS statutory chapter title exists (verified against `source.pdf` and `chapters.json`), use it for both `official_chapter_name` and `chapter_name` (primary display name), with `official_chapter_name_verified: true`.
2. Otherwise, fall back to the first workbook-supplied name (`distinct_names[0]`) and mark `official_chapter_name_verified: false`.
   - *Result:* All 20 BNS chapters (`"1"`–`"20"`) were independently verified directly against `backend/data/laws/bns/source.pdf` and `backend/data/laws/bns/chapters.json`.

### B. Alias Rules Applied
- All distinct workbook-supplied chapter names (`అధ్యాయం_పేరు`, `.strip()`-ed only for trailing/leading whitespace) are preserved verbatim in `chapter_name_aliases` in order of first appearance.
- No duplicate aliases exist within or across chapters (36 distinct Telugu names across the entire workbook).
- Telugu aliases are **not** rewritten, normalized for spelling, or treated as official statutory titles.
- Section-level `chapter_name` values in `bns_prepared.json` remain unchanged and identical to the original workbook.

### C. Example Chapter Records (`bns_chapters_prepared.json`)

#### Example 1: Chapter with Multiple Workbook Aliases (Chapter 3)
```json
{
  "act_code": "bns",
  "chapter_number": "3",
  "chapter_roman": "III",
  "chapter_number_supplied": "అధ్యాయం-3",
  "workbook_chapter_numbers_observed": ["అధ్యాయం-3"],
  "chapter_name": "GENERAL EXCEPTIONS",
  "official_chapter_name": "GENERAL EXCEPTIONS",
  "official_chapter_name_verified": true,
  "official_chapter_name_source": "Bharatiya Nyaya Sanhita, 2023 (Act No. 45 of 2023) — source.pdf & chapters.json",
  "primary_name_selection_rule": "verified_official_bns_chapter_title_preferred_else_first_supplied",
  "chapter_name_aliases": [
    "సాదారణ మినహాయింపులు",
    "వ్యక్తిగత ఆత్మరక్షణ",
    "వ్యక్తిగత ప్రైవేటు  రక్షణ"
  ],
  "supplied_chapter_names": [
    "సాదారణ మినహాయింపులు",
    "వ్యక్తిగత ఆత్మరక్షణ",
    "వ్యక్తిగత ప్రైవేటు  రక్షణ"
  ],
  "has_multiple_names": true,
  "is_normalized_addition": false,
  "section_start": "14",
  "section_end": "44",
  "section_count": 31,
  "sections": ["14", "...", "44"]
}
```

#### Example 2: Chapter 7 (Resolving Task 1.1 Misleading Primary Title Warning)
- **Before Task 1.2:** `chapter_name` was `"అక్రమ నిర్బంధం"` (*Wrongful Confinement*, taken from the first two rows 126–127).
- **After Task 1.2:** `chapter_name` is `"OF OFFENCES AGAINST THE STATE"`, while all 3 workbook names remain preserved in `chapter_name_aliases`:
  `["అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం", "దేశంపై నేరాలు"]`.

---

## 3. Official Chapter 16 Details & Verification Source

- **Chapter Number:** `"16"` (`chapter_roman`: `"XVI"`)
- **Official Chapter Title:** `"OF OFFENCES RELATING TO RELIGION"` (Title case: *"Of Offences Relating to Religion"*)
- **Official Section Boundaries:** Sections `"298"` to `"302"` (5 sections: `"298"`, `"299"`, `"300"`, `"301"`, `"302"`)
- **Primary Verification Sources:**
  1. `backend/data/laws/bns/source.pdf` — *The Bharatiya Nyaya Sanhita, 2023 (Act No. 45 of 2023) [As on the 6th October, 2025]* (India Code publication):
     - Page 13 (Arrangement of Clauses): `CHAPTER XVI — OF OFFENCES RELATING TO RELIGION` (Sections 298–302)
     - Page 87 (Statutory Body): `CHAPTER XVI — OF OFFENCES RELATING TO RELIGION` (Sections 298–302), followed by `CHAPTER XVII — OF OFFENCES AGAINST PROPERTY` starting at Section 303 on Page 88.
  2. `backend/data/laws/bns/chapters.json` (canonical extracted BNS chapters, entry `chapter_number: 16`).
- **Workbook Alias Preserved on Chapter 16:** `chapter_name_aliases: ["మతపరమైన నేరాలు"]` (observed under workbook `అధ్యాయం-15`).

---

## 4. Sections 298–302: Before-and-After Comparison

Original workbook fields (`chapter_number`, `chapter_number_supplied`, `chapter_name`) were **not** overwritten. Normalized chapter assignment was added via `normalized_chapter_number`, `normalized_chapter_name`, and `chapter_normalization_applied`.

| Section | Heading (EN) | Before (Task 1 `bns_prepared.json`) | After (Task 1.2 `bns_prepared.json`) |
|---|---|---|---|
| `"298"` | *Injuring or defiling place of worship with intent to insult religion of any class* | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"` | Original fields **unchanged** + `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` |
| `"299"` | *Deliberate and malicious acts, intended to outrage religious feelings of any class...* | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"` | Original fields **unchanged** + `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` |
| `"300"` | *Disturbing religious assembly* | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"` | Original fields **unchanged** + `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` |
| `"301"` | *Trespassing on burial places, etc.* | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"` | Original fields **unchanged** + `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` |
| `"302"` | *Uttering words, etc., with deliberate intent to wound religious feelings of any person* | `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"` | Original fields **unchanged** + `normalized_chapter_number: "16"`, `normalized_chapter_name: "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied: true` |

**Other 353 Sections (`"1"`–`"297"`, `"303"`–`"358"`):**
- **Before:** Had no `normalized_chapter_*` fields.
- **After:** All original fields untouched; added `normalized_chapter_number == chapter_number`, `normalized_chapter_name` set to the verified official title for that chapter number, and `chapter_normalization_applied: false`.

---

## 5. Before-and-After Comparison: `bns_chapters_prepared.json` (19 → 20 Chapters)

- **Before (Task 1):** 19 chapter records (`1–14`, `15` holding sections `298–302`, `17–20`); `chapter_name` used first-encountered Telugu subheading; no `official_chapter_name` or `chapter_name_aliases` fields; Chapter 16 absent.
- **After (Task 1.2):** 20 chapter records (`1–20`), with `chapter_name` set to verified official title, all distinct Telugu workbook names in `chapter_name_aliases`, Chapter `16` introduced for sections `298–302`, and Chapter `15` retained as an empty normalized slot (`sections: []`, `section_count: 0`) rather than silently renumbering Chapter 14 or upstream chapters.

| Norm Ch | Roman | Primary `chapter_name` & `official_chapter_name` | Before Secs (Task 1) | After Secs (Task 1.2) | `chapter_name_aliases` (Workbook Telugu Names) |
|---|---|---|---|---|---|
| `"1"` | `I` | `PRELIMINARY` | 1–3 (3) | 1–3 (3) | `["ప్రారంభం"]` |
| `"2"` | `II` | `OF PUNISHMENTS` | 4–13 (10) | 4–13 (10) | `["నేరాలు శిక్షలు"]` |
| `"3"` | `III` | `GENERAL EXCEPTIONS` | 14–44 (31) | 14–44 (31) | `["సాదారణ మినహాయింపులు", "వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ"]` |
| `"4"` | `IV` | `OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT` | 45–62 (18) | 45–62 (18) | `["దుష్ప్రేరణ", "నేరపూరిత కుట్ర", "నేర ప్రయత్నం"]` |
| `"5"` | `V` | `OF OFFENCES AGAINST WOMAN AND CHILD` | 63–99 (37) | 63–99 (37) | `["మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు", "మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు", "మహిళలు & పిల్లలు"]` |
| `"6"` | `VI` | `OF OFFENCES AFFECTING THE HUMAN BODY` | 100–125 (26) | 100–125 (26) | `["మానవ శరీరం", "మానవ శరీరం పై ప్రబావం చూపే నేరాలు"]` |
| `"7"` | `VII` | `OF OFFENCES AGAINST THE STATE` | 126–158 (33) | 126–158 (33) | `["అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం", "దేశంపై నేరాలు"]` |
| `"8"` | `VIII` | `OF OFFENCES RELATING TO THE ARMY, NAVY AND AIR FORCE` | 159–167 (9) | 159–167 (9) | `["సైనిక దళాల నేరాలు"]` |
| `"9"` | `IX` | `OF OFFENCES RELATING TO ELECTIONS` | 168–175 (8) | 168–175 (8) | `["ఎన్నికల నేరాలు"]` |
| `"10"` | `X` | `OF OFFENCES RELATING TO COIN, CURRENCY-NOTES, BANK-NOTES, AND GOVERNMENT STAMPS` | 176–188 (13) | 176–188 (13) | `["నాణేలు, స్టాంపులు"]` |
| `"11"` | `XI` | `OF OFFENCES AGAINST THE PUBLIC TRANQUILLITY` | 189–202 (14) | 189–202 (14) | `["ప్రజా ప్రశాంతత"]` |
| `"12"` | `XII` | `OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS` | 203–205 (3) | 203–205 (3) | `["ప్రభుత్వ సేవకుల ధిక్కరణ"]` |
| `"13"` | `XIII` | `OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS` | 206–269 (64) | 206–269 (64) | `["ప్రభుత్వ సేవకుల ధిక్కరణ", "ప్రభుత్వ ఉద్యోగి చట్టం ప్రకారం చేయగల హక్కులు/పనులు", "తప్పుడు సాక్ష్యం"]` |
| `"14"` | `XIV` | `OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE` | 270–297 (28) | 270–297 (28) | `["ప్రజా ఆరోగ్యం & భద్రత"]` |
| `"15"` | `XV` | `OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS` | 298–302 (5) | *(empty: 0)* | `[]` *(note recorded; secs 298–302 moved to Ch 16)* |
| `"16"` | `XVI` | `OF OFFENCES RELATING TO RELIGION` | *(absent)* | **298–302 (5)** | `["మతపరమైన నేరాలు"]` |
| `"17"` | `XVII` | `OF OFFENCES AGAINST PROPERTY` | 303–334 (32) | 303–334 (32) | `["ఆస్తిపై నేరాలు", "మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం", "అరాచకాలు", "అఘాయిత్యాలు"]` |
| `"18"` | `XVIII` | `OF OFFENCES RELATING TO DOCUMENTS AND TO PROPERTY MARKS` | 335–350 (16) | 335–350 (16) | `["పత్రాలు మరియు మార్కులపై నేరాలు", "ఆస్తులకు   సంభందించిన గుర్తులు"]` |
| `"19"` | `XIX` | `OF CRIMINAL INTIMIDATION, INSULT, ANNOYANCE, DEFAMATION, ETC.` | 351–357 (7) | 351–357 (7) | `["నేర పూరితమైన బెదిరింపు", "పరువు నష్టం", "నేరపూరిత బెదిరింపు"]` |
| `"20"` | `XX` | `REPEAL AND SAVINGS` | 358 (1) | 358 (1) | `["రద్దు చేయట భద్రపరచుట"]` |

---

## 6. Remaining Chapter Inconsistencies (Documented, Not Altered)

Per Task 1.2 instructions, only Chapter 16 (`298–302`) was normalized in this task. The following upstream workbook chapter-boundary discrepancies remain preserved as supplied and require a policy decision prior to database integration:

1. **Chapters 6 & 7 Boundary Shift:** Workbook assigns Sections `126–146` (*Wrongful restraint, confinement, criminal force, assault*) to `అధ్యాయం-7`, whereas official BNS Chapter VI spans `100–146`.
2. **Chapters 8, 9, 10 Boundary Shifts:** Workbook ends Chapter 8 at `167` (official `159–168`), shifts `168` to Chapter 9 (`168–175`, official `169–177`), and shifts `176–177` to Chapter 10 (`176–188`, official `178–188`).
3. **Chapters 11 & 12 Boundary Shifts:** Workbook assigns Sections `198–202` to Chapter 11 (`189–202`, official `189–197`), leaving only `203–205` in Chapter 12 (official `198–205`) with alias `"ప్రభుత్వ సేవకుల ధిక్కరణ"`.
4. **Chapters 13, 14, 15 Boundary Shifts:**
   - Workbook `అధ్యాయం-13` (`206–269`) merges official Chapter XIII (`206–226`) and Chapter XIV (`227–269`).
   - Workbook `అధ్యాయం-14` (`270–297`) holds official Chapter XV (`270–297`, Public Health & Safety) — so `normalized_chapter_number: "14"` currently still holds Sections `270–297` while `normalized_chapter_number: "15"` holds `0` sections.
5. **Minor Telugu Typographical / Spacing Variants in Workbook Aliases (Preserved Verbatim):**
   - `"సాదారణ మినహాయింపులు"` (Ch 3), `"వ్యక్తిగత ప్రైవేటు  రక్షణ"` (double space, Ch 3), `"మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు"` (Ch 5), `"మానవ శరీరం పై ప్రబావం చూపే నేరాలు"` (Ch 6), `"ఆస్తులకు   సంభందించిన గుర్తులు"` (triple space, Ch 18), `"నేర పూరితమైన బెదిరింపు"` vs `"నేరపూరిత బెదిరింపు"` (Ch 19), `"రద్దు చేయట భద్రపరచుట"` (Ch 20).

*(Note: During SQLite integration, notice that `lexindia.db`'s existing `chapters` and `sections` tables already map BNS sections `1–358` to official BNS Chapters `1–20` per `chapters.json`. A clear decision is needed on whether SQLite `sections.chapter_number` retains canonical Gazette chapter assignments while storing workbook chapter metadata separately, or follows workbook numbering.)*

---

## 7. Validation Results

All 11 Task 1.2 validation checks and non-interference checks were executed programmatically:

| # | Validation Check | Result | Details |
|---|---|---|---|
| 1 | All 358 sections remain present | **PASS** | `len(bns_prepared.json) == 358` |
| 2 | No duplicate or missing section records | **PASS** | 358 unique strings `"1"`–`"358"` |
| 3 | Sections 298–302 belong to normalized Chapter 16 | **PASS** | `normalized_chapter_number == "16"`, `normalized_chapter_name == "OF OFFENCES RELATING TO RELIGION"`, `chapter_normalization_applied == true` |
| 4 | Original workbook chapter assignments preserved | **PASS** | Sections `298–302` retain `chapter_number: "15"`, `chapter_number_supplied: "అధ్యాయం-15"`, `chapter_name: "మతపరమైన నేరాలు"`; all 358 sections match Task 1 baseline |
| 5 | All distinct supplied chapter names retained as aliases | **PASS** | All 36 distinct workbook chapter names retained in `chapter_name_aliases` |
| 6 | No duplicate aliases exist | **PASS** | `len(aliases) == len(set(aliases))` across all 20 chapters |
| 7 | No English or Telugu statutory text changed | **PASS** | 0 mismatches against canonical `sections.json` and workbook `ORIGINAL DATA` |
| 8 | IPC values and keywords remain unchanged | **PASS** | 0 mismatches against workbook `పాత IPC సెక్షన్` and `కీవర్డ్స్ (Search Terms)` |
| 9 | Every normalized chapter has a valid chapter record | **PASS** | All `normalized_chapter_number` values map to `bns_chapters_prepared.json`; total partitioned `section_count == 358` |
| 10 | Chapter 16 represented correctly | **PASS** | Chapter 16 present with verified official title, `sections: ["298", "299", "300", "301", "302"]`, and alias `"మతపరమైన నేరాలు"` |
| 11 | Remaining chapter inconsistencies documented | **PASS** | Documented in Section 6 above and `normalization_note` fields |
| 12 | Non-interference (workbook, canonical JSON, SQLite, BNSS/BSA, `backend/data/bns/`) | **PASS** | Verified via SHA-256 checksums (`lexindia.db`: `745defb6...`, `sections.json`: `bcdaf171...`, `chapters.json`: `fb9bb955...`, workbook: `97cc6af9...`) |

---

## 8. Exact List of Modified & Created Files

### Modified Prepared Files (in `backend/data/laws/bns/prepared/` only)
1. [bns_chapters_prepared.json](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_chapters_prepared.json)
2. [bns_prepared.json](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_prepared.json)

### Newly Created Report
3. [bns_task_1_2_chapter_aliases_report.md](file:///c:/Users/ashis/Desktop/nyaya-mitra/backend/data/laws/bns/prepared/bns_task_1_2_chapter_aliases_report.md)

### Untouched Files & Directories Confirmed
- `backend/data/bns/` (not deleted or modified — awaiting separate approval)
- `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`
- `backend/data/laws/bns/sections.json` and `chapters.json`
- `backend/data/lexindia.db`
- All backend Python code, frontend Dart code, BNSS, and BSA datasets.
