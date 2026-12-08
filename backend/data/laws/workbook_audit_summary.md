# Cross-Law Workbook Audit Summary

**Audit Type:** Strictly Read-Only Automatic Discovery & Audit  
**Audit Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Database (`backend/data/lexindia.db`):** Verified Unmodified (`SHA-256: e7cb34f2bc81377c0bd43a2e34182255c41259ee9c4d19d4ee3b7723236e60f3`)

---

## 1. Cross-Law Comparison

| Law | Workbook | Chapter count | Distinct chapter names | Section rows | English matches | Issues requiring review |
|---|---|---:|---:|---:|---:|---:|
| BNS | `DATA for BNS APP mainworkbook.xlsx` (`ORIGINAL DATA`) | 19 (`1–15, 17–20`) | 37 per-chapter / 36 global | 358 | 358 (section numbers only; no English heading/text columns) | 105 chapter-alignment diffs, Ch 16 omitted, 9 multi-name chapters, 358 non-comparable English headings/text, 102 trailing-space chapter names, `Sheet1` extraneous rows |
| BNSS | None found in `backend/data/laws/bnss/` | 0 *(N/A)* | 0 *(N/A)* | 0 *(N/A)* | 0 *(Audit blocked; canonical ref: 531 sections / 39 chapters)* | 1 (`MISSING_WORKBOOK` blocker) |
| BSA | None found in `backend/data/laws/bsa/` | 0 *(N/A)* | 0 *(N/A)* | 0 *(N/A)* | 0 *(Audit blocked; canonical ref: 170 sections / 12 chapters)* | 1 (`MISSING_WORKBOOK` blocker) |

---

## 2. Incomplete / Blocked Audits

- **BNSS (`backend/data/laws/bnss/`):** Audit could **not** be completed because no Excel workbook (`.xlsx`, `.xlsm`, `.xls`) exists in `backend/data/laws/bnss/`. Only canonical files (`sections.json`, `chapters.json`, `bnss_sections_translation_backup.json`, `source.pdf`) are present.
- **BSA (`backend/data/laws/bsa/`):** Audit could **not** be completed because no Excel workbook (`.xlsx`, `.xlsm`, `.xls`) exists in `backend/data/laws/bsa/`. Only canonical files (`sections.json`, `chapters.json`, `bsa_sections_translation_backup.json`, `gazette_source.pdf`, `source.pdf`) are present.
- **BNS Note:** The only workbook found across the workspace (`backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`, SHA-256 `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c`) is bit-identical to the pre-rollback BNS workbook audited in Tasks 1.5–2.3 and still contains the `105` chapter-number offsets, absent Chapter `16`, `9` multi-name chapters, and lacks English heading/text columns.

---

## 3. Individual Law Reports

- BNS: `backend/data/laws/bns/prepared/workbook_audit_report.md`
- BNSS: `backend/data/laws/bnss/prepared/workbook_audit_report.md`
- BSA: `backend/data/laws/bsa/prepared/workbook_audit_report.md`
