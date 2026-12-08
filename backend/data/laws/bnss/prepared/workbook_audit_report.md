# BNSS Workbook Audit Report

**Audit Type:** Strictly Read-Only Automatic Audit  
**Audit Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Audit Status:** **BLOCKED / INCOMPLETE — No Excel workbook found**

---

## A. Workbook Information

- **Target Directory Scanned:** `backend/data/laws/bnss/`
- **Discovered Excel Workbooks (`.xlsx` / `.xlsm` / `.xls`, ignoring `~$...` temp files):** **None (`0` found)**
- **Files Present in `backend/data/laws/bnss/`:**
  - `bnss_sections_translation_backup.json`
  - `chapters.json`
  - `sections.json`
  - `source.pdf`
- **SHA-256 / Worksheet / Column Mappings:** Not applicable — no workbook file present to inspect.

---

## B. Main Chapter Summary

| Chapter number | Chapter name(s) | Section range |
|---|---|---|
| N/A | Audit not run — no BNSS Excel workbook present in `backend/data/laws/bnss/` | N/A |

*(No workbook chapter names or ranges were invented or copied from canonical English files.)*

---

## C. English Validation Summary

Canonical English reference baseline verified present at `backend/data/laws/bnss/sections.json` & `chapters.json`:

| Validation Metric | Count / Status | Notes |
|---|---:|---|
| Total workbook section rows | **0 (N/A)** | No BNSS workbook found |
| Unique workbook section identifiers | **0 (N/A)** | — |
| Canonical English reference chapters | **39** | Chapters `1–39` (`PRELIMINARY` through `MISCELLANEOUS`) in `bnss/chapters.json` |
| Canonical English reference sections | **531** | Sections `1–531` (`0` alphanumeric IDs) in `bnss/sections.json` |
| Canonical English sections matched | **0 (Audit incomplete)** | Cannot run until workbook is placed |
| Heading / English-text mismatches | **0 (Audit incomplete)** | — |
| Missing canonical sections / Manual review | **Audit blocked (`MISSING_WORKBOOK`)** | Place corrected `.xlsx` workbook in `backend/data/laws/bnss/` |

---

## D. Separate Exception Register

1. **`MISSING_WORKBOOK` (Blocker):** No Excel workbook exists inside `backend/data/laws/bnss/` (nor anywhere else in the workspace outside `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`). Re-run this audit after placing the BNSS Excel workbook inside `backend/data/laws/bnss/`.
