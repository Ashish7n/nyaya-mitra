# BNS Data Import Mapping Specification (Workbook-First Chapter Policy)

**Document Version:** 2.0 (Task 1.3 Revised)  
**Updated:** 2026-12-01  
**Project:** Nyaya Mitra  
**Scope:** Workbook & Canonical English JSON to Prepared Dataset to SQLite & API Mapping Specification  

---

## 1. Authoritative Source-of-Truth Policy (Workbook-First)

Per Task 1.3, the original Excel workbook (`backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx`, worksheet `ORIGINAL DATA`) is the **single authoritative source of truth** for all chapter metadata, Telugu content, search keywords, and IPC cross-references displayed in the application.

| Application Information | Authoritative Source |
|---|---|
| **Chapter number** | Workbook (`అధ్యాయం_సంఖ్య` -> `"1"`–`"15"`, `"17"`–`"20"`) |
| **Chapter name** | Workbook (`అధ్యాయం_పేరు` — primary name = first encountered) |
| **Chapter aliases** | Workbook (`అధ్యాయం_పేరు` — all other distinct supplied names) |
| **Section-to-chapter relationship** | Workbook (`సెక్షన్_సంఖ్య` <-> `అధ్యాయం_సంఖ్య`) |
| **Section heading (Telugu)** | Workbook (`సెక్షన్_పేరు`) |
| **Telugu section text** | Workbook (`వివరణ `) |
| **Keywords** | Workbook (`కీవర్డ్స్ (Search Terms)`) |
| **Related IPC references** | Workbook (`పాత IPC సెక్షన్`) |
| **English statutory heading & text** | Existing canonical English JSON (`backend/data/laws/bns/sections.json`) |

### Strict Non-Substitution Rule
- **Explicit Prohibition:** Official BNS statutory chapter titles and official BNS chapter numbering (from `source.pdf` / `chapters.json`) **MUST NOT** be substituted for workbook-supplied chapter numbers, chapter names, or section-to-chapter assignments in application display or navigation.
- Specifically, Sections `298–302` remain assigned to workbook **Chapter 15** (`అధ్యాయం-15`, `"మతపరమైన నేరాలు"`), and **no user-facing Chapter 16** is created (reflecting the workbook's 19 supplied chapter identifiers).
- Official BNS chapter metadata (`official_chapter_number_ref`, `official_chapter_name_ref`, `official_chapter_references`, `official_chapter_reference_source`) is retained **strictly as internal-only legal reference metadata** and must never override workbook chapter data.

---

## 2. Primary Section Field Mapping Matrix (`bns_prepared.json`)

| Original Workbook / Canonical Column | Logical Meaning | Prepared Dataset Field (`bns_prepared.json`) | Existing SQLite DB Table & Column (`sections`) | Legacy DB Table & Column (`bns_sections`) | Current API Response Model (`GET /sections/{num}`) | Future Schema / Migration Requirement |
|---|---|---|---|---|---|---|
| `చట్టం పేరు` | Act Name | `act_name_te` / `act_name` | `sections.act_code` (`'bns'`) | N/A (implicit BNS) | `act_code` | Handled via foreign key to `acts.act_code`. |
| `అధ్యాయం_సంఖ్య` | Workbook Chapter Number | `chapter_number` (`"1"`–`"15"`, `"17"`–`"20"`) & `chapter_number_supplied` (`"అధ్యాయం-1"`) | `sections.chapter_number` (TEXT) | N/A | `chapter_number` | Must match workbook chapter assignments (`298–302` -> `"15"`). |
| `అధ్యాయం_పేరు` | Workbook Chapter Name | `chapter_name` | `chapters.heading_te` (primary) | N/A | `chapter_heading_te` | Section-level workbook name preserved verbatim. |
| `సెక్షన్_సంఖ్య` | Section Number | `section_number` (string `"1"`–`"358"`) | `sections.section_number` (TEXT) | `bns_sections.section_number` (INTEGER) | `section_number` | Preserved as string. |
| `సెక్షన్_పేరు` | Section Heading (Telugu) | `heading_te` | `sections.heading_te` (TEXT) | `bns_sections.heading_te` (TEXT) | `heading_te` | Replaces legacy machine translation with authoritative workbook heading. |
| *(Canonical `sections.json`)* | Section Heading (English) | `heading_en` | `sections.heading_en` (TEXT) | `bns_sections.heading_en` (TEXT) | `heading_en` | Preserved from canonical `sections.json`. |
| *(Canonical `sections.json`)* | Statutory Text (English) | `text_en` | `sections.text_en` (TEXT) | `bns_sections.text_en` (TEXT) | `text_en` | Complete English statutory text preserved. |
| `వివరణ ` | Statutory Text (Telugu) | `text_te` | `sections.text_te` (TEXT) | `bns_sections.text_te` (TEXT) | `text_te` | **CRITICAL:** Full Telugu statutory section text; NOT a summary or commentary. |
| `కీవర్డ్స్ (Search Terms)` | Search Keywords | `keywords` (array) & `keywords_raw` (string) | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (column or FTS5 index). |
| `పాత IPC సెక్షన్` | Related IPC Section | `related_ipc_sections` (array) & `ipc_original` (raw string) | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (column or cross-ref table). |
| *(Derived from IPC)* | New Provision Flag | `is_new_provision` (boolean) | *Not currently in schema* | *Not currently in schema* | *Not currently exposed* | **Requires schema change in future task** (boolean column). |
| *(Derived)* | Translation Status | `translation_status` (`"supplied"`) | `sections.translation_status` (TEXT) | `bns_sections.translation_status` (TEXT) | `translation_status` | Authoritative workbook text supplied. |
| *(Internal Reference Only)* | Official BNS Chapter Ref | `official_chapter_number_ref`, `official_chapter_name_ref`, `official_chapter_reference_source` | *Internal reference only* | N/A | *Do not override display* | Never used to override `chapter_number` or `chapter_name`. |

---

## 3. Semantic Analysis of Telugu Content

The workbook column `వివరణ ` contains the complete Telugu translation/text provided for each BNS section.
- It is **NOT** a summary, simplified explanation, or commentary.
- It must map directly to `text_te` across all database and API layers without paraphrasing, re-translation, or truncation.

---

## 4. Chapter Dataset Mapping (`bns_chapters_prepared.json`)

The prepared chapter dataset contains **19 chapter records** corresponding strictly to the workbook's 19 supplied chapter identifiers (`"1"`–`"15"`, `"17"`–`"20"`). Chapter 16 is **not** created as an application chapter.

| Field | Source / Rule | Meaning | Application / DB Usage |
|---|---|---|---|
| `act_code` | Literal `"bns"` | Law code identifier | `chapters.act_code` |
| `chapter_number` | Digits from workbook `అధ్యాయం_సంఖ్య` | Workbook chapter number (`"1"`–`"15"`, `"17"`–`"20"`) | `chapters.chapter_number` |
| `chapter_number_supplied` | Workbook `అధ్యాయం_సంఖ్య` | Verbatim workbook chapter label (`"అధ్యాయం-1"`, etc.) | Display / reference metadata |
| `chapter_name` | First encountered non-empty `అధ్యాయం_పేరు` | Primary workbook-selected chapter name | `chapters.heading_te` (primary display name) |
| `chapter_name_aliases` | All other distinct `అధ్యాయం_పేరు` values | Alternative workbook-supplied chapter names (`[]` if single name) | Future alias/search column or table |
| `all_supplied_chapter_names` | `[chapter_name] + chapter_name_aliases` | Complete deduplicated set of workbook names for this chapter | Search & audit completeness |
| `primary_name_selection_rule` | `"first_encountered_workbook_chapter_name"` | Documents deterministic primary name selection rule | Audit metadata |
| `has_multiple_names` | `len(all_supplied_chapter_names) > 1` | Flag indicating whether multiple names were supplied | Metadata |
| `section_start` | First section assigned in workbook | Starting section in workbook chapter | Ordering / display metadata |
| `section_end` | Last section assigned in workbook | Ending section in workbook chapter | Display metadata |
| `section_count` | Count of workbook-assigned sections | Number of sections in chapter | Chapter summary count |
| `sections` | Ordered list of workbook-assigned section strings | Sections belonging to chapter per workbook | `sections.chapter_number` linking |
| `official_chapter_*` *(optional ref)* | `source.pdf` & `chapters.json` | Internal-only official BNS chapter reference metadata | **Reference only — must never override workbook display** |

---

## 5. Schema Gap Analysis & Future Integration Notes

> **Task 1.3 Scope Restriction:** No modifications were made to `backend/data/lexindia.db`, database schemas, FastAPI routes, or Flutter frontend code during this preparation task.

When database integration is approved in a subsequent task:
1. Existing `chapters` (`bns`) and `sections.chapter_number` (`bns`) in `lexindia.db` currently reflect canonical `chapters.json` (`1`–`20`); under the workbook-first policy, BNS chapters in SQLite will need to be synchronized to the 19 workbook chapters (with `chapters.heading_te` populated from `chapter_name`, and `chapter_name_aliases` stored via a schema extension if exposed/searchable).
2. `sections` table will require future migration/extensions for `keywords`, `related_ipc_sections`, `ipc_original`, and `is_new_provision` (and optionally `chapter_name` per section if section-level workbook subheadings are surfaced separately).
3. Section identifiers remain strings (`"1"`–`"358"`), and IPC references remain preserved as both parsed string arrays (`related_ipc_sections`) and verbatim raw strings (`ipc_original`).
