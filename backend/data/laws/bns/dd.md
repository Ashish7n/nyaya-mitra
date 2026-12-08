# TASK — Audit One Law's Replacement Workbook

## Project
`C:\Users\ashis\Desktop\nyaya-mitra`

## Law to audit
LAW_CODE: [BNS / BNSS / BSA]

## Objective

I have placed the replacement Excel workbook inside the corresponding law folder.

Automatically discover the replacement workbook, inspect its chapter structure, calculate chapter-wise section ranges, and validate its section identifiers against the existing canonical English statutory data.

This is a READ-ONLY audit.

## 1. Determine the correct folder

Use LAW_CODE to select exactly one folder:

- BNS → `backend/data/laws/bns/`
- BNSS → `backend/data/laws/bnss/`
- BSA → `backend/data/laws/bsa/`

Do not inspect or modify the other law folders except when reading shared project information is necessary.

## 2. Discover the replacement workbook

1. Find Excel workbooks in the selected law folder.
2. Ignore temporary files beginning with `~$`.
3. Ignore prepared folders, JSON, CSV, PDFs and Markdown reports.
4. Identify the replacement workbook.
5. If multiple candidate workbooks exist, report their filenames and STOP. Do not guess.
6. Record filename, SHA-256, worksheet names and selected worksheet.
7. Do not modify the workbook.

## 3. Extract chapter structure

For every chapter number, extract:

- Chapter number.
- Every distinct chapter name associated with that number.
- Starting section number.
- Ending section number.

Preserve supplied chapter names exactly, including Telugu characters, punctuation, internal spaces and trailing spaces.

If multiple names belong to one chapter number, display all names in the same chapter row.

Do not invent, merge, translate, normalize or correct names.

## 4. Calculate section ranges

The primary output must have exactly these columns:

| Chapter number | Chapter name(s) | Section range |
|---|---|---|

Rules:

- One row per chapter number.
- Range contains only the first and last section identifiers.
- Example: `1–5`, `6–12`, `13–20`.
- Use actual section-to-chapter assignments.
- Do not list individual section numbers or headings in this table.
- Preserve alphanumeric identifiers where applicable.
- If assignments are discontinuous, duplicated, out of order or ambiguous, flag the chapter separately rather than inventing a misleading continuous range.
- Do not assume chapter numbers are sequential.

## 5. Validate against canonical English data

Use the existing canonical English section data for this law.

For every workbook section, internally check:

1. Section number against canonical English section number.
2. Section heading against canonical English heading, only if comparable English heading data exists in the workbook.
3. English statutory text against canonical English statutory text, only if the workbook contains English statutory text.

Do not compare Telugu headings or Telugu text against English content.

Classify results as:

- MATCH
- MISMATCH
- MISSING
- REVIEW

If the workbook has only Telugu headings and text, report that English heading/text comparison is not possible. Do not claim a comparison was completed.

Preserve both original values when reporting mismatches.

## 6. Check structural issues

Identify:

- Duplicate section identifiers.
- Missing section identifiers.
- Invalid section identifiers.
- Sections without chapter assignments.
- Multiple chapter names under one chapter number.
- Discontinuous or ambiguous section assignments.
- Workbook sections absent from canonical English data.
- Canonical English sections absent from the workbook.
- Heading mismatches, where comparable.
- English-text mismatches, where comparable.

Do not automatically classify multiple chapter names as errors.

## 7. Create the audit report

Save the report in:

`backend/data/laws/[LAW_CODE]/prepared/workbook_audit_report.md`

Use these sections:

### A. Workbook details
Filename, SHA-256, worksheet and detected columns.

### B. Chapter summary

| Chapter number | Chapter name(s) | Section range |
|---|---|---|

This is the main output. Do not add individual sections to this table.

### C. Validation statistics
Total workbook rows, unique sections, canonical matches, mismatches, missing mappings and review items.

### D. Exception register
List actual structural and content issues requiring attention.

### E. Conclusion
State whether the workbook is structurally ready for further review or still contains unresolved issues.

## 8. Strict safety restrictions

- Do not modify the database.
- Do not run migrations or importers.
- Do not modify the workbook.
- Do not modify canonical English JSON.
- Do not modify prepared JSON.
- Do not modify backend code or API routes.
- Do not modify Flutter files or tests.
- Do not modify other law folders.
- Do not correct or reconstruct source data.
- Do not import anything.

Only create or update the audit report for the selected law.

## 9. Final response

Tell me:

1. Which workbook was discovered.
2. Which worksheet was selected.
3. Number of chapters and section rows.
4. The chapter summary table.
5. Important discrepancies.
6. Report location.
7. Confirmation that the database and all source files remained unchanged.

STOP after this audit. Wait for my review and explicit approval before making any corrections or importing data.