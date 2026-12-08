# Task 2.9 — Final FastAPI, Flutter Integration & Regression Testing Report

**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Status:** Completed and verified (no database modifications, migrations, or workbook imports performed)

---

## 1. Database & Unmodified Baseline Integrity

| Asset | Path | Pre-Task SHA-256 | Post-Task SHA-256 |
|---|---|---|---|
| Authoritative SQLite DB | `backend/data/lexindia.db` | `cea2cad370999a79b20308def53a757893ffa58ab45305d97f89d6fca5b8f952` | `cea2cad370999a79b20308def53a757893ffa58ab45305d97f89d6fca5b8f952` |
| Replacement BNS Workbook | `backend/data/laws/bns/DATA for BNS APP mainworkbook 05.12.2026.xlsx` | `c245d458a64358f1beef1bcd05060b3f039b0607fa5f015004985d835d34011f` | `c245d458a64358f1beef1bcd05060b3f039b0607fa5f015004985d835d34011f` |
| Canonical Sections JSON | `backend/data/laws/bns/sections.json` | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` |
| Canonical Chapters JSON | `backend/data/laws/bns/chapters.json` | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` |

Database row counts verified unchanged:
- **BNS:** `20` chapters, `358` sections (`358` translated)
- **BNSS:** `39` chapters, `531` sections (`0` translated)
- **BSA:** `12` chapters, `170` sections (`0` translated)

---

## 2. Files Inspected and Modified

### Modified Files
1. `backend/chapter_routes.py`
   - Added `_format_section_number()` and `_build_heading_groups()` and extended `_normalize_chapter_payload()`.
   - Updated `GET /chapters/` (`list_chapters`) and `GET /chapters/{chapter_number}` (`get_chapter`) to serialize `heading_groups` alongside `heading_te`, `chapter_name_aliases`, `all_supplied_chapter_names`, and section-level `chapter_name_te`.
2. `frontend/lib/features/sections/models/chapter.dart`
   - Added `ChapterHeadingGroup` model (`headingTe`, `isPrimary`, `sectionNumbers`) and `_parseHeadingGroups()` helper without trimming stored Telugu strings.
   - Extended `ChapterSummary` and `ChapterDetail` with `headingGroups` (`List<ChapterHeadingGroup>`) and `additionalTeluguHeadings` getter (preferring `chapterNameAliases` with fallback to `allSuppliedChapterNames.sublist(1)`).
3. `frontend/lib/features/browse/widgets/expandable_chapter_card.dart`
   - Preserved English-only closed chapter headers and single card per chapter (never duplicating chapters for secondary headings).
   - Updated expanded chapter header to display the main Telugu chapter heading prominently and render additional Telugu headings below it in smaller text when present.
   - Added section grouping (`_partitionSectionsByHeading`, `_buildSectionsContent`, `_buildGroupHeader`, `_ChapterSectionGroup`) for multi-heading chapters so each heading is displayed with its exact associated sections and section range badge, while single-heading chapters (including Chapter 16 and BNSS/BSA) retain the flat list layout and all section rows remain English-only.
4. `backend/tests/test_api.py`
   - Updated BNS chapter counts in `test_list_chapters_endpoint` from `19` to `20` (Chapters `1–20`, confirming `16 in bns_numbers`) and added Chapter `16` detail checks to `test_get_chapter_detail_endpoint`.
5. `backend/tests/test_bns_api_integration.py`
   - Rewrote chapter/section integration assertions for the 20-chapter BNS workbook: Chapters `1–20`, all `8` multi-heading chapters, explicit Chapter `12` & Chapter `16` checks, all `358` paginated sections, Section `325`/`358`/`203`/`298`/`48`, `heading_groups == []` for BNSS/BSA and unmigrated DB fallback.
6. `backend/tests/test_workbook_importer.py`
   - Aligned `test_real_bns_workbook_preview_and_isolated_apply` with the authoritative 20-chapter `DATA for BNS APP mainworkbook 05.12.2026.xlsx` workbook (Chapter 16 present with Sections `298–302`, Section `358` verified with `ipc_original = 'వర్తించదు '` and `related_ipc_json = '[]'`).
7. `frontend/test/unit/bns_workbook_integration_test.dart`
   - Updated model parsing tests for `ChapterHeadingGroup`, multi-heading aliases with preserved trailing spaces, Chapter `16`, Section `203` Chapter 12 sub-heading resolution, and Section `358` (`ipcOriginal = 'వర్తించదు '`, empty `relatedIpcSections`, `isNewProvision = false`).
8. `frontend/test/widget/bns_workbook_ui_test.dart`
   - Added widget verification for Chapters `3`, `5`, `6`, `12`, `16`, `17`, `18`, and `19` inside `ExploreLawsScreen`, plus `SectionDetailScreen` checks for Section `325` (`428, 429`), Section `48` (new provision label), Section `358` (no false IPC reference, `Previous (Section 357)` / disabled `Next`), and Section `203` (Chapter 12 secondary Telugu heading in breadcrumb).

### Inspected (Verified Compliant Without Modification)
- `backend/section_routes.py`
- `backend/main.py`
- `frontend/lib/features/sections/models/bns_section.dart`
- `frontend/lib/features/sections/models/law_metadata.dart` (`LawMetadata.bns.totalChapters == 20`, `totalSections == 358` now matches the API directly)
- `frontend/lib/features/sections/services/section_repository.dart`
- `frontend/lib/features/browse/screens/explore_laws_screen.dart`
- `frontend/lib/features/sections/widgets/section_card.dart`
- `frontend/lib/features/sections/screens/section_detail_screen.dart`
- `backend/data/laws/bns/prepared/task_2_4_api_integration_report.md`
- `backend/data/laws/bns/prepared/task_2_5_flutter_integration_report.md`
- `backend/data/laws/bns/prepared/task_2_8_database_import_report.md`

---

## 3. API Response Changes & Multi-Heading Serialization

### `GET /chapters/?act={act}` and `GET /chapters/{chapter_number}?act={act}`
- Returned fields preserved: `act_code`, `chapter_number` (`int` when numeric), `heading_en`, `heading_te`, `chapter_order`, `source`, `chapter_number_supplied`, `chapter_name_aliases`, `all_supplied_chapter_names` (plus `sections` and `total_sections` on `GET /chapters/{chapter_number}`).
- Added **`heading_groups`** on both endpoints: ordered list of `{"heading_te": <verbatim stored string>, "is_primary": <bool>, "section_numbers": [<int|str>, ...]}` computed from `sections.chapter_name_te` in workbook order.
- Untranslated acts (`bnss`, `bsa`) and unmigrated databases safely return `heading_groups: []`.

### Section Endpoints (`GET /sections/` & `GET /sections/{section_number}`)
- Verified exposed fields: `section_number`, `heading_en`, `text_en`, `heading_te`, `text_te`, `translation_status`, `chapter_number`, `chapter_name_te`, `keywords`, `related_ipc_sections`, `ipc_original`, `is_new_provision`, plus `chapter_heading_en`, `chapter_heading_te`, `previous_section_number`, and `next_section_number` on detail responses.
- Raw DB columns (`keywords_json`, `keywords_raw`, `related_ipc_json`, `translation_provenance`) remain stripped.

### Multiple-Heading Preservation Results (`Chapters 3, 4, 5, 6, 12, 17, 18, 19`)
Verified verbatim via `TestClient` against `backend/data/lexindia.db`:
- **Chapter 3 (3 headings):** `'సాదారణ మినహాయింపులు'` `[14–33]`, `'వ్యక్తిగత ఆత్మరక్షణ'` `[34–42]`, `'వ్యక్తిగత ప్రైవేటు  రక్షణ '` `[43–44]`
- **Chapter 4 (3 headings):** `'దుష్ప్రేరణ'` `[45–60]`, `'నేరపూరిత కుట్ర'` `[61]`, `'నేర ప్రయత్నం'` `[62]`
- **Chapter 5 (4 headings):** `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు '` `[63–73]`, `'మహిళల పై నేరపూరిత బలప్రయోగం'` `[74–79]`, `'వివాహ సంబంధిత నేరాలు '` `[80–87]`, `'మహిళలు & పిల్లలు'` `[88–99]`
- **Chapter 6 (4 headings):** `'మానవ శరీరం'` `[100]`, `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు '` `[101–125]`, `'అక్రమ నిర్బంధం'` `[126–127]`, `'చెడు ఉద్దేశంతో బలప్రయోగం '` `[128–146]`
- **Chapter 11 (1 heading):** `'ప్రజా ప్రశాంతత'` `[189–197]` preserved independently from Chapter 12.
- **Chapter 12 (2 headings):**
  - Main heading (`is_primary: true`): `'ప్రజా ప్రశాంతత'` → sections `[198, 199, 200, 201, 202]`
  - Secondary heading (`is_primary: false`): `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '` → sections `[203, 204, 205]`
- **Chapter 17 (4 headings):** `'ఆస్తిపై నేరాలు'` `[303–319]`, `'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం '` `[320–323]`, `'అరాచకాలు '` `[324–328]`, `'అఘాయిత్యాలు '` `[329–334]`
- **Chapter 18 (2 headings):** `'పత్రాలు మరియు మార్కులపై నేరాలు'` `[335–344]`, `'ఆస్తులకు   సంభందించిన గుర్తులు '` `[345–350]`
- **Chapter 19 (3 headings):** `'నేర పూరితమైన బెదిరింపు '` `[351–355]`, `'పరువు నష్టం'` `[356]`, `'నేరపూరిత బెదిరింపు'` `[357]`

---

## 4. Chapter 16 & Section 325 / 358 IPC Verification

### Chapter 16
- `GET /chapters/?act=bns` returns `total: 20` with `chapter_numbers: [1..20]`, matching `LawMetadata.bns` (`20 Chapters · 358 Sections`) with zero chapter count discrepancy.
- `GET /chapters/16?act=bns` returns `chapter_number: 16`, `heading_en: 'OF OFFENCES RELATING TO RELIGION'`, `heading_te: 'మతపరమైన నేరాలు'`, `chapter_number_supplied: 'అధ్యాయం-16'`, `total_sections: 5`, `sections: [298, 299, 300, 301, 302]`.
- `ExploreLawsScreen` displays `Chapter 16: OF OFFENCES RELATING TO RELIGION` cleanly and expands to show `'మతపరమైన నేరాలు'` and Sections `298–302`.

### Section 325 & Section 358 IPC Cases
- **Section 325:** API returns `ipc_original = '428429'`, `related_ipc_sections = ['428', '429']`, `is_new_provision = false`; `BnsSectionDetail.formattedIpcReferences` renders `'428, 429'` under `'Related IPC Sections:'` without rendering raw `'428429'` or IPC descriptions.
- **Section 358:** API returns `ipc_original = 'వర్తించదు '`, `related_ipc_sections = []`, `is_new_provision = false`, `previous_section_number = 357`, `next_section_number = null`; `SectionDetailScreen` displays English and Telugu statutory content with NO `'Related IPC Sections:'` block, NO false `'వర్తించదు'` IPC token, and NO new-provision badge.
- **Section 203:** Displays `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు'` in the statutory breadcrumb while preserving Chapter 12's English title `'OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS'`.

---

## 5. Verification, Testing & Static Analysis Results

1. **Exhaustive Live API Verification (`TestClient` against `backend/data/lexindia.db`):**
   - Verified HTTP `200` across all `20` `/chapters/{1..20}?act=bns` responses (`heading_groups` section counts matching `total_sections`) and all `358` `/sections/{1..358}?act=bns` responses (non-empty English/Telugu headings & statutory text, non-empty `chapter_name_te`, zero leaked raw DB columns).
2. **Backend Regression Test Suite (`pytest`):**
   - Command: `$env:PYTHONPATH = 'backend'; .\.venv\Scripts\python.exe -m pytest backend/tests/ -v`
   - Result: **74 passed, 0 failed, 1 pre-existing warning** (`StarletteDeprecationWarning` for `httpx` in `starlette.testclient`) in `6.28s`.
3. **Scoped Flutter Static Analysis:**
   - Command (inside `frontend/`): `flutter analyze lib/features/sections/ lib/features/browse/ test/unit/bns_workbook_integration_test.dart test/widget/bns_workbook_ui_test.dart`
   - Result: **Exit code 0 — `No issues found!`** (`2.1s`).
4. **Full Flutter Static Analysis:**
   - Command (inside `frontend/`): `flutter analyze`
   - Result: **Exit code 1 — 10 pre-existing `info` lints** (`deprecated_member_use` for `Radio.groupValue` / `Radio.onChanged` in untouched `lib\features\settings\screens\settings_screen.dart` lines `67, 71, 82, 86, 99, 103, 138, 142, 157, 161`); **0 errors, 0 warnings, 0 issues in any modified file**.
5. **Full Flutter Test Suite:**
   - Command (inside `frontend/`): `flutter test`
   - Result: **Exit code 0 — All 236 tests passed (`+236: All tests passed!`)**.

---

## 6. Unresolved Issues / Scope Notes

- **None for BNS integration.** All 20 chapters and all 358 BNS sections are accessible and verified end-to-end across SQLite, FastAPI, and Flutter models/UI without modifying `backend/data/lexindia.db` (`SHA-256 = cea2cad370999a79b20308def53a757893ffa58ab45305d97f89d6fca5b8f952`).
- **Pre-existing unrelated lints:** `settings_screen.dart` retains the 10 pre-existing `Radio` deprecation `info` notices and `starlette.testclient` retains its pre-existing `httpx2` warning (both untouched out of scope).
- **BNSS / BSA Telugu integration:** Not started in this task per scope constraints.
