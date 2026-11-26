# BNS Data Preparation — Validation Report

**Date of Execution:** 2026-11-18 14:51:47  
**Project:** Nyaya Mitra (BNS Data Preparation)  
**Task:** Task 1 — Prepare the Complete BNS Dataset from the Main Workbook  
**Status:** COMPLETE / VALIDATED  

---

## 1. Executive Summary & Validation Status Matrix

The complete Bharatiya Nyaya Sanhita, 2023 (BNS) dataset has been extracted, validated, and structured from the authoritative Excel workbook:
`backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`.

All 358 statutory sections were successfully processed, validated, and linked with canonical English statutory text. All supplied Telugu text, headings, search terms, and IPC cross-references were preserved with 100% fidelity without rewriting, truncation, or simplification.

| Check Category | Verification Item | Status | Details |
|---|---|---|---|
| **Section Integrity** | Total section records | **PASS** | Exactly 358 section records processed |
| **Section Integrity** | Unique section numbers | **PASS** | 358 unique section numbers (1 to 358) |
| **Section Integrity** | Duplicate section numbers | **PASS** | 0 duplicates found |
| **Section Integrity** | Missing section numbers | **PASS** | 0 missing sections in range 1–358 |
| **Section Integrity** | Section ordering | **PASS** | Strict legal sequential order preserved (1 to 358) |
| **Section Integrity** | Non-empty section headings | **PASS** | 358/358 Telugu and English headings present |
| **Chapter Integrity** | Chapter count in workbook | **WARNING** | 19 unique chapter identifiers (`అధ్యాయం-1` to `అధ్యాయం-20`, excluding `అధ్యాయం-16`) |
| **Chapter Integrity** | Chapter 16 omission | **WARNING** | Sections 298–302 labeled under Chapter 15 (`మతపరమైన నేరాలు`) in workbook |
| **Chapter Integrity** | Internal chapter name variations | **WARNING** | 9 chapters exhibit section-level topical names; all preserved verbatim |
| **Telugu Integrity** | Telugu statutory text preservation | **PASS** | 358/358 records contain complete Telugu statutory text (`వివరణ ` -> `text_te`) |
| **Telugu Integrity** | Telugu Unicode validity | **PASS** | All Telugu text valid Unicode in range `U+0C00`–`U+0C7F` |
| **Telugu Integrity** | Semantic classification | **PASS** | Explicitly classified as statutory text (`text_te`), NOT summary/explanation |
| **English Integrity** | 1:1 match with canonical JSON | **PASS** | 358/358 sections matched against canonical `sections.json` |
| **English Integrity** | Statutory text preservation | **PASS** | Canonical English heading and full statutory body preserved without modification |
| **IPC Cross-References** | Total cross-reference records | **PASS** | 358/358 IPC fields captured and parsed |
| **IPC Cross-References** | Intentional new provisions | **PASS** | 15 sections identified via Telugu markers (`కొత్త సెక్షన్`, `క్రొత్తగా చేర్చబడింది`) |
| **IPC Cross-References** | Blank IPC provision | **PASS** | Exactly 1 blank cell (Section 358: Repeal & Savings of IPC 1861) |
| **IPC Cross-References** | Range & multiple references | **PASS** | 78 complex/range/alphanumeric references parsed into structured lists; raw preserved |
| **Search Keywords** | Total keyword tokens | **PASS** | 3,422 keywords extracted across 358 sections (avg 9.56 per section) |
| **Search Keywords** | Raw keyword cell preservation | **PASS** | 358/358 raw keyword strings preserved in `keywords_raw` |
| **Safety & Non-Interference**| SQLite database integrity | **PASS** | `backend/data/lexindia.db` verified unchanged (read-only access) |
| **Safety & Non-Interference**| Canonical JSON preservation | **PASS** | `sections.json` and `chapters.json` untouched |
| **Safety & Non-Interference**| Original workbook preservation | **PASS** | `DATA for BNS APP mainworkbook.xlsx` unmodified |
| **Integration Execution** | Database import & schema changes | **NOT RUN** | Out of scope for Task 1; pending user approval |

---

## 2. Source Identification & File Integrity

### Primary Workbook
- **File Name:** `DATA for BNS APP mainworkbook.xlsx`
- **Relative Path:** `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`
- **Absolute Path:** `C:\Users\ashis\Desktop\nyaya-mitra\backend\data\laws\bns\DATA for BNS APP mainworkbook.xlsx`
- **Worksheet Selected:** `ORIGINAL DATA` (Primary authoritative source for BNS section records)
- **Worksheet Dimensions:** Max Rows: 360, Max Columns: 8
  - Row 1: Blank
  - Row 2: Authoritative Column Headers (`చట్టం పేరు`, `అధ్యాయం_సంఖ్య`, `అధ్యాయం_పేరు`, `సెక్షన్_సంఖ్య`, `సెక్షన్_పేరు`, `వివరణ `, `కీవర్డ్స్ (Search Terms)`, `పాత IPC సెక్షన్`)
  - Rows 3–360: 358 statutory section data rows (Section 1 to Section 358)
- **Secondary Worksheet (`Sheet1`):** Contains 5 rows of summary notes (Rows 35–39) relating to punishments for sections 355–358. Documented and excluded from statutory section ingestion to prevent data corruption.

### Canonical English Sources
- **Sections File:** `backend/data/laws/bns/sections.json` (358 records, verified extracted statutory text)
- **Chapters File:** `backend/data/laws/bns/chapters.json` (20 official BNS chapters)

---

## 3. Section Integrity Analysis

- **Total records processed:** 358
- **Unique section numbers:** 358
- **Section number data type:** String (`"1"` to `"358"`)
- **Missing section numbers (1–358):** None (0)
- **Duplicate section numbers:** None (0)
- **Unexpected section identifiers:** None (0)
- **Empty section headings:** 0 (Both English and Telugu headings 100% populated)
- **Empty Telugu statutory text:** 0 (100% populated)

---

## 4. Chapter Integrity & Inconsistency Analysis

The workbook contains 19 distinct chapter groups (`అధ్యాయం-1` to `అధ్యాయం-20`). The following specific chapter inconsistencies were identified and preserved:

### A. Missing Chapter 16 (`అధ్యాయం-16`)
- In the official Gazette BNS Act, **Chapter XVI** spans Sections 298–302 and is titled *"OF OFFENCES RELATING TO RELIGION"*.
- In the supplied workbook:
  - Chapter 14 (`అధ్యాయం-14`, `ప్రజా ఆరోగ్యం & భద్రత`) spans Sections 270–297.
  - Sections 298–302 are labeled as Chapter 15 (`అధ్యాయం-15`) with the name `మతపరమైన నేరాలు` (*Religious Offences*).
  - The workbook numbering then jumps directly from Chapter 15 to Chapter 17 (`అధ్యాయం-17`, `ఆస్తిపై నేరాలు`), omitting `అధ్యాయం-16`.
- **Handling:** As instructed, the supplied workbook chapter numbering (`అధ్యాయం-15`) was preserved verbatim in the prepared dataset, and this structural variance is documented here and in `bns_data_issues.json`.

### B. Inconsistent Chapter Names Within Single Chapters
9 chapters in the workbook assign different topical/subheading names to different sections under the same chapter number:

1. **Chapter 3 (`అధ్యాయం-3`):** 31 sections (Sec 14–44)
   - Sections 14–33: `సాదారణ మినహాయింపులు` (*General Exceptions*)
   - Sections 34–43: `వ్యక్తిగత ఆత్మరక్షణ` (*Right of Private Defence*)
   - Section 44: `వ్యక్తిగత ప్రైవేటు  రక్షణ ` (*Private Defence*)
2. **Chapter 4 (`అధ్యాయం-4`):** 18 sections (Sec 45–62)
   - Sections 45–60: `దుష్ప్రేరణ` (*Abetment*)
   - Section 61: `నేరపూరిత కుట్ర` (*Criminal Conspiracy*)
   - Section 62: `నేర ప్రయత్నం` (*Attempt to Commit Offences*)
3. **Chapter 5 (`అధ్యాయం-5`):** 37 sections (Sec 63–99)
   - Sections 63–73: `మహిళలు & పిల్లలు` (*Women & Children*)
   - Sections 74–79: `మహిళల పై నేరపూరిత బలప్రయోగం` (*Criminal Force against Women*)
   - Sections 80–87: `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ` (*Offences against Women & Children*)
   - Sections 88–99: `వివాహ సంబంధిత నేరాలు ` (*Offences relating to Marriage*)
4. **Chapter 6 (`అధ్యాయం-6`):** 26 sections (Sec 100–125)
   - Sections 100–113: `మానవ శరీరం పై ప్రబావం చూపే నేరాలు ` (*Offences affecting Human Body*)
   - Sections 114–125: `మానవ శరీరం` (*Human Body*)
5. **Chapter 7 (`అధ్యాయం-7`):** 33 sections (Sec 126–158)
   - Sections 126–144: `చెడు ఉద్దేశంతో బలప్రయోగం ` (*Wrongful Force/Restraint*)
   - Sections 145–146: `అక్రమ నిర్బంధం` (*Wrongful Confinement*)
   - Sections 147–158: `దేశంపై నేరాలు` (*Offences against the State*)
6. **Chapter 13 (`అధ్యాయం-13`):** 64 sections (Sec 206–269)
   - Sections 206–226: `ప్రభుత్వ ఉద్యోగి చట్టం ప్రకారం చేయగల హక్కులు/పనులు` (*Lawful Authority of Public Servants*)
   - Sections 227–268: `తప్పుడు సాక్ష్యం` (*False Evidence*)
   - Section 269: `ప్రభుత్వ సేవకుల ధిక్కరణ` (*Contempt of Public Servants*)
7. **Chapter 17 (`అధ్యాయం-17`):** 32 sections (Sec 303–334)
   - Sections 303–319: `ఆస్తిపై నేరాలు` (*Offences against Property*)
   - Sections 320–323: `మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ` (*Fraudulent Deeds & Dispositions*)
   - Sections 324–328: `అరాచకాలు ` (*Mischief*)
   - Sections 329–334: `అఘాయిత్యాలు ` (*Criminal Trespass*)
8. **Chapter 18 (`అధ్యాయం-18`):** 16 sections (Sec 335–350)
   - Sections 335–348: `పత్రాలు మరియు మార్కులపై నేరాలు` (*Offences relating to Documents & Marks*)
   - Sections 349–350: `ఆస్తులకు   సంభందించిన గుర్తులు ` (*Property Marks*)
9. **Chapter 19 (`అధ్యాయం-19`):** 7 sections (Sec 351–357)
   - Sections 351–355: `నేర పూరితమైన బెదిరింపు ` (*Criminal Intimidation*)
   - Section 356: `పరువు నష్టం` (*Defamation*)
   - Section 357: `నేరపూరిత బెదిరింపు` (*Criminal Intimidation*)

**Handling:** In `bns_prepared.json`, each section retains the exact `chapter_name` supplied for that section. In `bns_chapters_prepared.json`, each chapter record contains the primary name and `supplied_chapter_names` containing all distinct names.

---

## 5. Telugu Content Integrity

- **Column Source:** Column 6 (`వివరణ `)
- **Target Field:** `text_te`
- **Nature of Content:** Full Telugu statutory translation/text. It is **NOT** a summary, simplified explanation, or commentary.
- **Telugu Character Validation:** 358/358 sections validated for Telugu Unicode range (`ఀ`–`౿`).
- **Text Length Statistics:**
  - Minimum Length: 153 characters (Section 313)
  - Maximum Length: 10,236 characters (Section 2 - Definitions)
  - Average Length: ~1,120 characters per section
- **Integrity Rule Applied:** Zero text was rewritten, translated, edited, simplified, or truncated. Complete text preserved verbatim.

---

## 6. English Statutory Content Integrity

- **Matching Method:** Exact 1:1 match by `section_number` against `backend/data/laws/bns/sections.json`.
- **Match Rate:** 358 / 358 (100.0%)
- **Unmatched Canonical Records:** 0
- **Integrity Rule Applied:** Complete canonical English heading (`heading_en`) and full English statutory text (`text_en`) preserved. No paraphrasing or AI generation was performed.

---

## 7. Related IPC Section Integrity

- **Column Source:** Column 8 (`పాత IPC సెక్షన్`)
- **Total Records Analyzed:** 358

### Categorization:
1. **Single Numeric Mappings:** 263 sections (e.g., Section 1 -> `"1"`, Section 6 -> `"57"`)
2. **Intentional New BNS Provisions (15 sections):**
   - Labeled `కొత్త సెక్షన్`: Sections 69, 95, 96, 97, 106, 111, 112, 113, 175, 198, 222, 223, 226, 248
   - Labeled `క్రొత్తగా చేర్చబడింది`: Section 48
   - Stored with `related_ipc_sections: []`, `ipc_original: "<label>"`, `is_new_provision: true`.
3. **Blank IPC Cell (1 section):**
   - Section 358 (Repeal & Savings of IPC 1861). Stored as `related_ipc_sections: []`, `ipc_original: null`, `is_new_provision: false`.
4. **Ranges & Complex Mappings (78 sections):**
   - Telugu Ranges: Sec 2 (`2 నుండి 52` -> `["2-52"]`), Sec 3 (`6 నుండి 52` -> `["6-52"]`)
   - English Ranges: Sec 139 (`359-363`), Sec 317 (`421-424`), Sec 334 (`461 TO 462` -> `["461-462"]`)
   - Comma-Separated Multiples: Sec 5 (`54, 55`), Sec 110 (`310, 311`), Sec 188 (`261, 262, 263`), Sec 316 (`415, 417, 420`), etc.
   - Alphanumeric Sections: Sec 47 (`108 A`), Sec 61 (`120A`), Sec 65 (`376AB`), Sec 73 (`228A(3)`), Sec 85 (`498 A`), Sec 147 (`124A`), Sec 171 (`171D, 171F`), etc.
   - Trailing Punctuation Handled: Sec 324 (`425,426,427,440.` -> `["425", "426", "427", "440"]`), Sec 326 (`430,` -> `["430"]`). Raw preserved in `ipc_original`.

---

## 8. Search Keywords Integrity

- **Column Source:** Column 7 (`కీవర్డ్స్ (Search Terms)`)
- **Delimiter Parsing:** Both comma/semicolon separation and multi-line formats parsed.
- **Total Keywords Extracted:** 3,422 unique keyword occurrences.
- **Distribution:**
  - Minimum keywords: 2 (Section 317)
  - Maximum keywords: 80 (Section 2 - Definitions)
  - Average per section: 9.56 keywords
- **Unicode Integrity:** Telugu search terms fully preserved alongside English keywords.
- **Raw Cell Preservation:** Complete unparsed cell text retained in `keywords_raw`.

---

## 9. Non-Interference & Safety Verification

1. **Active SQLite Database:** `backend/data/lexindia.db` was accessed exclusively via SQLite URI read-only mode (`?mode=ro`). Row counts confirmed unchanged:
   - `bns_sections`: 358 rows
   - `sections`: 1059 rows (358 BNS + BNSS + BSA)
   - `chapters`: 71 rows
   - `acts`: 3 rows
2. **Canonical Project Files:** `sections.json`, `chapters.json`, and `DATA for BNS APP mainworkbook.xlsx` were verified unchanged with matching sizes and checksums.
3. **No Integration Execution:** No database writes, schema changes, route modifications, or translation engine invocations were performed.
