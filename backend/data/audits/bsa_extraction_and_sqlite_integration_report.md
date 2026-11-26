# BSA Official Legal Extraction and SQLite Integration Report

**Execution Date:** 2026-11-08  
**Act Under Audit:** Bharatiya Sakshya Adhiniyam, 2023 (BSA) — Act No. 47 of 2023  
**Auditor / Engineer:** LexIndia-AI Backend Team  
**Database File:** `backend/data/lexindia.db`  
**Status:** Completed and Verified (Transaction Committed)

---

## 1. Executive Summary

The third major statute of the Indian criminal justice reform, the **Bharatiya Sakshya Adhiniyam, 2023 (BSA, Act No. 47 of 2023)**, has been extracted, validated, and integrated into the LexIndia-AI unified database and multi-law API system.

Following this integration:
- LexIndia-AI now contains all **three criminal statutes**:
  1. **BNS (2023)**: 20 chapters, 358 sections (100% with Telugu translations).
  2. **BNSS (2023)**: 39 chapters, 531 sections (English canonical baseline).
  3. **BSA (2023)**: 12 chapters, 170 sections (English canonical baseline).
  - **Grand Total in Unified Database:** **71 chapters** and **1,059 statutory sections**.
- All **170 substantive BSA sections** and **12 BSA chapters** were extracted from the official statutory publication with 100% boundary isolation.
- `THE SCHEDULE` (Certificate under section 63(4)(c), Parts A & B) and the `STATEMENT OF OBJECTS AND REASONS` were excluded from substantive provisions.
- Existing BNS data (including all 358 Telugu translations) and BNSS data remain 100% preserved.
- Full multi-law isolation across BNS, BNSS, and BSA was verified via API and automated tests.

---

## 2. Official Source PDF Verification

Two official publications were inspected, downloaded, and cross-verified:

### A. Primary Official Source: Gazette of India Extraordinary
- **Publisher:** Government of India Press / Controller of Publications (Ministry of Law and Justice, Legislative Department)
- **Publication Details:** The Gazette of India Extraordinary, Part II — Section 1, No. 55, New Delhi, Monday, December 25, 2023 / Pausha 4, 1945 (Saka)
- **Gazette Identifier:** `CG-DL-E-25122023-250882` (Gazette Issue No. 250882)
- **Source URL:** `https://egazette.gov.in/WriteReadData/2023/250882.pdf`
- **Assent Date:** 25th December, 2023
- **Page Count:** 47 pages
- **File Size:** 1,218,408 bytes
- **SHA-256:** `31ee68ea57b5303bf6697b5d8cb2004b9eb9180d7e9cbcbbdbf5bccab7cda5c1`
- **Archival Location:** `backend/data/laws/bsa/gazette_source.pdf`

### B. Supplementary & Extraction Source: India Code Consolidated Publication
- **Publisher:** India Code Digital Repository (Ministry of Law and Justice)
- **Document Title:** The Bharatiya Sakshya Adhiniyam, 2023 (ACT NO. 47 OF 2023)
- **Source URL:** `https://www.indiacode.nic.in/indiacode/bitstream/123456789/20063/1/aa202347.pdf`
- **Page Count:** 54 pages (Pages 1–9: Table of Contents / Arrangement of Sections; Pages 10–51: Substantive Sections 1–170; Pages 52–53: The Schedule; Page 54: Statement of Objects and Reasons)
- **File Size:** 525,216 bytes
- **SHA-256:** `993882ad0ae7ded6ae8087351edd61caeb6faa1a2d6c8fff8c269a9cf149b9ac`
- **Canonical Location:** `backend/data/laws/bsa/source.pdf`

*Note on Source Comparison:* In the Gazette layout, section headings appear as marginal side-notes, whereas the India Code consolidation places section titles inline (`1. Short title, application and commencement.–– (1)...`). This follows the exact pattern used for BNS (`bns/source.pdf`) and BNSS (`bnss/source.pdf`). Both publications were cross-compared to guarantee statutory textual fidelity.

---

## 3. Extraction Engine Configuration

Configured via `ActExtractionConfig` in `backend/extraction/config.py`:
- `act_code`: `"bsa"`
- `official_title`: `"THE BHARATIYA SAKSHYA ADHINIYAM, 2023"`
- `short_name`: `"BSA"`
- `enactment_year`: `2023`
- `pdf_path`: `backend/data/laws/bsa/source.pdf`
- `section_one_phrase`: `"Short title, application and commencement"`
- `expected_sections_count`: `170`
- `expected_chapters_count`: `12`
- `document_ending_markers`: `["THE SCHEDULE", "STATEMENT OF OBJECTS AND REASONS"]`
- `watermark_patterns`: `[]` (0 watermarks detected in BSA source)
- `page_number_y_threshold`: `720.0`

---

## 4. Extraction & Validation Results

Execution via `backend/extraction/runner.py bsa` generated canonical artifacts:
- Canonical Sections: `backend/data/laws/bsa/sections.json` (170 records, 545,038 bytes)
- Canonical Chapters: `backend/data/laws/bsa/chapters.json` (12 records, 3,354 bytes)
- Extraction Audit: `backend/data/audits/bsa_extraction_audit.json` (6,692 bytes, `is_valid: true`)

### Automated 10-Point Statutory Audit
1. **Section Count:** 170 / 170 `[PASS]`
2. **Chapter Count:** 12 / 12 `[PASS]`
3. **Sequential Section Range:** Strict sequence 1 to 170 without gaps `[PASS]`
4. **Duplicate Section Identifiers:** Zero duplicates detected `[PASS]`
5. **Chapter Coverage:** 100% of sections assigned to valid chapters `[PASS]`
6. **Non-Empty Content:** All 170 headings and provision bodies populated `[PASS]`
7. **Page Artifacts:** Zero running headers, page numbers, or watermark blocks leaked into bodies `[PASS]`
8. **Footnote Leaks:** Zero Gazette notification footnotes leaked into bodies `[PASS]`
9. **Provision Length Bounds:** All provisions within statutory thresholds (20 to 30,000 chars) `[PASS]`
10. **Chapter Boundary Isolation:** All 11 chapter transitions audited with 100% clean isolation `[PASS]`

### Chapter Breakdown
| Chapter | Roman | Title | Sections | Count | Pages |
| :---: | :---: | :--- | :---: | :---: | :---: |
| 1 | I | PRELIMINARY | 1 – 2 | 2 | 10 – 12 |
| 2 | II | RELEVANCY OF FACTS | 3 – 50 | 48 | 12 – 28 |
| 3 | III | FACTS WHICH NEED NOT BE PROVED | 51 – 53 | 3 | 28 – 29 |
| 4 | IV | OF ORAL EVIDENCE | 54 – 55 | 2 | 29 – 30 |
| 5 | V | OF DOCUMENTARY EVIDENCE | 56 – 93 | 38 | 30 – 39 |
| 6 | VI | OF THE EXCLUSION OF ORAL EVIDENCE BY DOCUMENTARY EVIDENCE | 94 – 103 | 10 | 39 – 42 |
| 7 | VII | OF THE BURDEN OF PROOF | 104 – 120 | 17 | 42 – 45 |
| 8 | VIII | ESTOPPEL | 121 – 123 | 3 | 45 – 46 |
| 9 | IX | OF WITNESSES | 124 – 139 | 16 | 46 – 48 |
| 10 | X | OF EXAMINATION OF WITNESSES | 140 – 168 | 29 | 48 – 51 |
| 11 | XI | OF IMPROPER ADMISSION AND REJECTION OF EVIDENCE | 169 – 169 | 1 | 51 – 51 |
| 12 | XII | REPEAL AND SAVINGS | 170 – 170 | 1 | 51 – 51 |
| **Total** | | | **1 – 170** | **170** | **10 – 51** |

### Manual Verification Highlights
- **Section 1**: `Short title, application and commencement` — Correctly extracted without preamble; 3 subsections intact.
- **Section 2**: `Definitions` — All clauses (`Court`, `conclusive proof`, `disproved`, `document`, `evidence`, `fact`, `facts in issue`, `proved`, `relevant`, `shall presume`, etc.) intact with illustrations.
- **Sections 61–63 (Electronic Records)**:
  - Section 61 (`Electronic or digital record`): Affirmation of legal effect, validity, and enforceability.
  - Section 62 (`Special provisions as to evidence relating to electronic record`).
  - Section 63 (`Admissibility of electronic records`): Subsections (1) to (5) intact, including hash algorithm requirements and cross-references to the certificate.
- **Section 170**: `Repeal and savings` — Repeal of the Indian Evidence Act, 1872 (1 of 1872) and savings clause cleanly extracted; `THE SCHEDULE` properly cut off without bleeding into the section body.

---

## 5. Database Integration & Pre-Migration Backup

### Backup Details
- **Pre-Migration Backup Path:** `backend/data/lexindia_pre_bsa_sync_backup.db`
- **Pre-Migration DB SHA-256:** `66428021f63756494664739f91110f6b1647ba1071dbf87415846d14af35bacf`
- **Backup SHA-256:** `7678f0954ee5148fdeb03c60b1ed7d382ffc29257c28578a382f4772617fead1`
- **Integrity Status:** Verified `PRAGMA integrity_check = ok` and `PRAGMA foreign_key_check = 0 violations`.

### Live Database State Transition
| Entity / Metric | Before BSA Integration | After BSA Integration | Delta | Status |
| :--- | :---: | :---: | :---: | :--- |
| **Acts Registered** | 2 (`bns`, `bnss`) | **3 (`bns`, `bnss`, `bsa`)** | +1 | BSA Registered |
| **BNS Chapters** | 20 | **20** | 0 | 100% Preserved |
| **BNSS Chapters** | 39 | **39** | 0 | 100% Preserved |
| **BSA Chapters** | 0 | **12** | +12 | Inserted |
| **Total Chapters** | 59 | **71** | +12 | Clean |
| **BNS Sections** | 358 | **358** | 0 | 100% Preserved |
| **BNSS Sections** | 531 | **531** | 0 | 100% Preserved |
| **BSA Sections** | 0 | **170** | +170 | Inserted |
| **Total Sections** | 889 | **1,059** | +170 | Clean |
| **BNS Telugu Translations** | 358 | **358** | 0 | 100% Preserved |
| **BNSS Untranslated** | 531 | **531** | 0 | 100% Preserved |
| **BSA Untranslated** | 0 | **170** | +170 | Initialized (`not_translated`) |
| **Legacy `bns_sections`** | 358 | **358** | 0 | 100% Untouched |
| **FK Violations** | 0 | **0** | 0 | Clean |
| **Integrity Check** | `ok` | **`ok`** | — | Clean |
| **Database SHA-256** | `66428021f637...` | **`745defb6ead3...`** | — | Updated |

---

## 6. API Verification & Multi-Law Isolation

Verified against FastAPI endpoints via TestClient:
1. **Chapter Listing (`GET /chapters/?act=bsa`)**:
   - Status: `200 OK`
   - Response: `total: 12`, chapters 1 through 12 in strict order.
   - Isolation: Zero BNS or BNSS chapters present in response.
2. **Chapter Detail (`GET /chapters/1?act=bsa`, `GET /chapters/12?act=bsa`)**:
   - Status: `200 OK`
   - Chapter 1: `PRELIMINARY` (sections `[1, 2]`).
   - Chapter 12: `REPEAL AND SAVINGS` (section `[170]`).
3. **Section Listing (`GET /sections/?act=bsa`)**:
   - Status: `200 OK`
   - Response: `total: 170`, paginated.
4. **Section Detail (`GET /sections/1?act=bsa`, `GET /sections/63?act=bsa`, `GET /sections/170?act=bsa`)**:
   - Status: `200 OK`
   - Section 1: `heading_en: "Short title, application and commencement"`, `chapter_number: "1"`.
   - Section 63: `heading_en: "Admissibility of electronic records"`, `chapter_number: "5"`.
   - Section 170: `heading_en: "Repeal and savings"`, `chapter_number: "12"`.
5. **Section Search (`GET /sections/?search=electronic&act=bsa`)**:
   - Status: `200 OK`
   - Matches electronic records provisions under Chapter 5.
6. **Translation Progress (`GET /sections/translation/progress?act=bsa`)**:
   - Status: `200 OK`
   - Response: `total_sections: 170, translated_sections: 0, remaining_sections: 170`.

---

## 7. Test Suite Execution

- **Backend Pytest (`pytest -o pythonpath=. backend/`)**:
  - `backend/test_api.py`: 24 / 24 passed
  - `backend/test_extraction.py`: 13 / 13 passed
  - `backend/test_migration.py`: 9 / 9 passed
  - `backend/test_multilaw_alphanumeric.py`: 6 / 6 passed
  - `backend/test_unified_bns.py`: 7 / 7 passed
  - **Result:** **59 passed, 0 failures** in 4.69s.
- **Frontend Flutter (`flutter test`)**:
  - **Result:** **202 passed, 0 failures** in 14.0s.

---

## 8. Remaining Limitations

1. **Telugu Translations for BSA**: All 170 BSA provisions are currently in the canonical `not_translated` state with empty strings for `heading_te` and `text_te`. Translation will follow in subsequent translation workflows.
2. **The Schedule**: The certificate form under section 63(4)(c) is recorded in the source PDF and excluded from substantive provisions as designed. If an interactive certificate builder is needed in the future, it can be modeled as a supplementary feature.

