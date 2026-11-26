# BNS Data Import Mapping Specification

**Document Version:** 1.0  
**Generated:** 2026-11-18  
**Project:** Nyaya Mitra  
**Scope:** Workbook to JSON to SQLite & API Mapping Specification  

---

## 1. Primary Field Mapping Matrix

| Original Workbook Column | Logical Meaning | Prepared Dataset Field (`bns_prepared.json`) | Canonical JSON Field (`sections.json`) | Existing SQLite DB Table & Column (`sections`) | Legacy DB Table & Column (`bns_sections`) | Current API Response Model (`GET /sections/{num}`) | Future Schema / Migration Requirement |
|---|---|---|---|---|---|---|---|
| `చట్టం పేరు` | Act Name | `act_name_te` / `act_name` | `act_code` (`"bns"`) | `sections.act_code` (`'bns'`) | N/A (implicit BNS) | `act_code` | Handled via foreign key to `acts.act_code`. |
| `అధ్యాయం_సంఖ్య` | Chapter Number | `chapter_number` (`"1"`..`"20"`) & `chapter_number_supplied` (`"అధ్యాయం-1"`) | `chapter_number` (int) | `sections.chapter_number` (TEXT) | N/A | `chapter_number` | Compatible with `sections.chapter_number`. |
| `అధ్యాయం_పేరు` | Chapter Name | `chapter_name` | `chapter_title` | `chapters.heading_te` | N/A | `chapter_heading_te` | Populated into `chapters` table. |
| `సెక్షన్_సంఖ్య` | Section Number | `section_number` (string) | `section_number` (string) | `sections.section_number` (TEXT) | `bns_sections.section_number` (INTEGER) | `section_number` | Fully compatible. Preserved as string. |
| `సెక్షన్_పేరు` | Section Heading (Telugu) | `heading_te` | `heading_te` (empty in canonical) | `sections.heading_te` (TEXT) | `bns_sections.heading_te` (TEXT) | `heading_te` | Replaces legacy machine translation with authoritative workbook heading. |
| *(Canonical Source)* | Section Heading (English) | `heading_en` | `heading_en` | `sections.heading_en` (TEXT) | `bns_sections.heading_en` (TEXT) | `heading_en` | Fully compatible. Sourced from canonical `sections.json`. |
| *(Canonical Source)* | Statutory Text (English) | `text_en` | `text_en` | `sections.text_en` (TEXT) | `bns_sections.text_en` (TEXT) | `text_en` | Fully compatible. Complete statutory text preserved. |
| `వివరణ ` | Statutory Text (Telugu) | `text_te` | `text_te` (empty in canonical) | `sections.text_te` (TEXT) | `bns_sections.text_te` (TEXT) | `text_te` | **CRITICAL:** Replaces legacy machine translation with authoritative workbook Telugu statutory text. |
| `కీవర్డ్స్ (Search Terms)` | Search Keywords | `keywords` (array of strings) & `keywords_raw` (string) | N/A | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (add column or search index). |
| `పాత IPC సెక్షన్` | Related IPC Section | `related_ipc_sections` (array) & `ipc_original` (raw string) | N/A | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (add column or mapping table). |
| *(Derived)* | New Provision Flag | `is_new_provision` (boolean) | N/A | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (add boolean column). |
| *(Derived)* | Translation Status | `translation_status` (`"supplied"`) | `translation_status` | `sections.translation_status` (TEXT) | `bns_sections.translation_status` (TEXT) | `translation_status` | Status value updated to `"supplied"` or `"translated"`. |

---

## 2. Semantic Analysis of Telugu Content

### Strict Legal Text Interpretation
The workbook column `వివరణ ` contains the complete Telugu translation/text provided for each BNS section.
- **Rule 1:** It is **NOT** a summary.
- **Rule 2:** It is **NOT** a simplified explanation.
- **Rule 3:** It is **NOT** additional commentary.
- **Rule 4:** It must be mapped directly to `text_te` across all database and API layers.
- **Rule 5:** The text must be preserved verbatim without paraphrase, re-translation, or truncation.

---

## 3. Chapter Dataset Mapping (`bns_chapters_prepared.json`)

| Field | Source | Meaning | DB Destination |
|---|---|---|---|
| `act_code` | Literal `"bns"` | Law code identifier | `chapters.act_code` |
| `chapter_number` | Normalized digit from `అధ్యాయం_సంఖ్య` | Numeric chapter identifier (`"1"` to `"20"`) | `chapters.chapter_number` |
| `chapter_number_supplied` | Workbook `అధ్యాయం_సంఖ్య` | Verbatim workbook chapter string | Auxiliary metadata |
| `chapter_name` | Primary workbook `అధ్యాయం_పేరు` | Authoritative Telugu chapter heading | `chapters.heading_te` |
| `supplied_chapter_names` | Unique set of names in chapter | All topical subheadings in chapter | Documentation & search |
| `has_multiple_names` | Boolean evaluation | Flag indicating multiple subheadings | Metadata |
| `section_start` | First section in chapter | Start of section range | `chapters.chapter_order` / metadata |
| `section_end` | Last section in chapter | End of section range | Metadata |
| `section_count` | Count of sections | Number of sections belonging to chapter | Metadata |
| `sections` | List of section numbers | Complete list of section identifiers | Section linking |

---

## 4. Schema Gap Analysis & Future Integration Strategy

### Fields Currently Accommodated by SQLite Schema:
1. `sections.act_code` -> `"bns"`
2. `sections.section_number` -> `"1"` .. `"358"`
3. `sections.heading_en` -> Canonical English heading
4. `sections.text_en` -> Canonical English statutory text
5. `sections.heading_te` -> Workbook `సెక్షన్_పేరు`
6. `sections.text_te` -> Workbook `వివరణ `
7. `sections.chapter_number` -> Normalized chapter number
8. `sections.translation_status` -> `"supplied"` / `"translated"`
9. `chapters.act_code`, `chapters.chapter_number`, `chapters.heading_te`

### New Fields Requiring Future Database Migration (Task 2 / Future Task):
The following valuable data points supplied in the workbook do not exist in the current SQLite schema:

1. **Search Keywords (`keywords`):**
   - *Option A (Lightweight column):* Add `keywords TEXT` column to `sections` storing JSON string array or comma-separated terms.
   - *Option B (Dedicated search index / FTS):* Create an SQLite FTS5 virtual table indexing `keywords`, `heading_te`, `text_te`, and `text_en`.
2. **Related IPC Sections (`related_ipc_sections` & `ipc_original`):**
   - *Option A (Direct columns):* Add `related_ipc_sections TEXT` (JSON array) and `ipc_original TEXT` to `sections` table.
   - *Option B (Relational mapping table):*
     ```sql
     CREATE TABLE IF NOT EXISTS section_cross_references (
         source_act TEXT NOT NULL,
         source_section TEXT NOT NULL,
         target_act TEXT NOT NULL, -- e.g. 'ipc'
         target_section TEXT NOT NULL,
         is_new_provision INTEGER DEFAULT 0,
         original_reference TEXT,
         PRIMARY KEY (source_act, source_section, target_act, target_section)
     );
     ```
3. **Intentional New Provision Indicator (`is_new_provision`):**
   - Add `is_new_provision INTEGER DEFAULT 0` to `sections`.

> **Note on Task 1 Scope:** As instructed in Section 13 of the project guidelines, **no database alterations, migrations, or table additions were executed during Task 1**. The prepared JSON dataset (`bns_prepared.json`) preserves all these structured fields in a lossless format, ready for immediate ingestion once the migration strategy is approved.

---

## 5. Alphanumeric & Identifier Conventions

- **Section Numbers:** Standardized as strings throughout (`"1"`, `"2"`, ... `"358"`). Never serialized as integers in the prepared dataset.
- **Related IPC Numbers:** Stored as arrays of strings (e.g., `["54", "55"]`, `["376AB"]`, `["2-52"]`).
- **New Provisions:** Stored with `related_ipc_sections: []`, `is_new_provision: true`, preserving raw label in `ipc_original`.
- **Blank Provision:** Section 358 stored with `related_ipc_sections: []`, `ipc_original: null`, `is_new_provision: false`.
