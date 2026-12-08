# Task 2.5 — Flutter Integration with BNS Telugu API Report

**Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Database Verification (`backend/data/lexindia.db`):** Unmodified (`SHA-256: cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8`)

---

## 1. Files Inspected and Modified

### Modified Flutter Source Files
1. `frontend/lib/features/sections/models/bns_section.dart`
   - Extended `BnsSectionSummary` and `BnsSectionDetail` with null-safe parsing for workbook API fields while preserving BNSS/BSA and legacy mock compatibility.
2. `frontend/lib/features/sections/models/chapter.dart`
   - Extended `ChapterSummary` and `ChapterDetail` with `chapterNumberSupplied`, `chapterNameAliases`, `allSuppliedChapterNames`, and `hasTeluguName`, while keeping `displayTitle` English-only and preserving non-sequential chapter identifiers.
3. `frontend/lib/features/sections/services/section_repository.dart`
   - Updated `searchUniversal` to use `copyWith(actCode: ...)` so parsed workbook fields (`chapterNumber`, `chapterNameTe`, `keywords`, `relatedIpcSections`, `ipcOriginal`, `isNewProvision`) are retained cleanly.
4. `frontend/lib/features/browse/widgets/expandable_chapter_card.dart`
   - Added optional `ChapterDetail? chapterDetail` input. Closed chapter headers remain English-only; expanding a chapter displays `TELUGU CHAPTER NAME` when a supplied `heading_te` is non-empty, while expanded section rows remain English-only.
5. `frontend/lib/features/browse/screens/explore_laws_screen.dart`
   - Cached fetched `ChapterDetail` records in `_chapterDetailsCache` and passed them to `ExpandableChapterCard` without reordering, reconstructing, or renumbering chapters returned by `/chapters/`.
6. `frontend/lib/features/sections/widgets/section_card.dart`
   - Removed Telugu heading display from section cards so section cards display English section headings only, and scoped the section pill badge dynamically using `actCode`.
7. `frontend/lib/features/sections/screens/section_detail_screen.dart`
   - Updated detail screen rendering to display:
     - Optional Telugu chapter name (`chapter_name_te` / `chapter_heading_te`) inside the statutory breadcrumb when available.
     - Both English statutory heading/text and supplied Telugu statutory text (showing `heading_te` only when genuinely non-empty and labeled `TELUGU TEXT / TRANSLATION`, never as a simplified explanation), while preserving existing `'en'`/`'te'` toggle and untranslated BNSS/BSA/placeholder notice behavior.
     - Structured related IPC section numbers (`related_ipc_sections` formatted as e.g. `428, 429` — never raw `428429` or IPC descriptions), `New Provision in BNS (No IPC Equivalent)` badge when `is_new_provision == true`, and `KEYWORDS` chips when non-empty.

### Added Flutter Tests
1. `frontend/test/unit/bns_workbook_integration_test.dart`
2. `frontend/test/widget/bns_workbook_ui_test.dart`

### Inspected (Unmodified) Files
- `frontend/lib/features/browse/screens/browse_screen.dart`
- `frontend/lib/features/browse/widgets/law_banner.dart`
- `frontend/lib/features/sections/models/law_metadata.dart`
- `frontend/lib/features/sections/widgets/language_selector.dart`
- `frontend/lib/features/home/screens/home_screen.dart`
- `frontend/lib/features/saved/screens/saved_screen.dart`
- `frontend/lib/features/bookmarks/models/bookmarked_section.dart`
- `frontend/lib/features/history/models/history_item.dart`

---

## 2. API Fields Integrated

### Section Models (`BnsSectionSummary`, `BnsSectionDetail`)
- `chapter_number` → `chapterNumber` (`dynamic`: `int` if numeric, `String` otherwise, null-safe)
- `chapter_name_te` → `chapterNameTe` (`String`, defaults to `""`)
- `keywords` → `keywords` (`List<String>`, defaults to `const []`)
- `related_ipc_sections` → `relatedIpcSections` (`List<String>`, defaults to `const []`) with `formattedIpcReferences` getter (`"428, 429"`)
- `ipc_original` → `ipcOriginal` (`String?`, retained in model only; not rendered raw when structured references exist)
- `is_new_provision` → `isNewProvision` (`bool`, safely coerced from `bool`/`num`/`String`, defaults to `false`)
- `chapter_heading_en` → `chapterHeadingEn` (`String?`)
- `chapter_heading_te` → `chapterHeadingTe` (`String?`, used in `resolvedChapterNameTe` fallback)
- `previous_section_number` / `previous_section` → `previousSectionNumber` (and getter `previousSection`)
- `next_section_number` / `next_section` → `nextSectionNumber` (and getter `nextSection`)

### Chapter Models (`ChapterSummary`, `ChapterDetail`)
- `heading_te` → `headingTe` (`String`, defaults to `""`, verbatim preserved in model)
- `chapter_number_supplied` → `chapterNumberSupplied` (`String`, defaults to `""`)
- `chapter_name_aliases` → `chapterNameAliases` (`List<String>`, defaults to `const []`)
- `all_supplied_chapter_names` → `allSuppliedChapterNames` (`List<String>`, defaults to `const []`)

No raw database-only columns (`keywords_json`, `keywords_raw`, `related_ipc_json`, `translation_provenance`, `heading_te_aliases`) are referenced or exposed in the Flutter UI.

---

## 3. UI Behaviour Implemented

- **Chapter Cards & Detail (`ExploreLawsScreen`, `ExpandableChapterCard`)**:
  - Chapter cards display English chapter titles only (`Chapter {chapterNumber}: {headingEn}`).
  - Expanding a chapter loads `ChapterDetail` and displays `TELUGU CHAPTER NAME` when supplied (`heading_te` non-empty); empty Telugu chapter names (BNSS/BSA) render no extra block.
  - Non-sequential chapter identifiers (e.g., `15` followed by `17`) are rendered in exact API order without renumbering.
- **Section Cards (`SectionCard`, `ExpandableChapterCard` section rows, `ExploreLawsScreen` search results)**:
  - Section cards display English headings only (never Telugu headings or chapter names), while preserving the existing `Telugu` / `English Only` availability badge on `SectionCard`.
- **Section Detail (`SectionDetailScreen`)**:
  - In `'en'` mode, displays English statutory heading/text and, when supplied Telugu text is available, displays the `TELUGU TEXT / TRANSLATION` block below it (`heading_te` rendered only when genuinely non-empty).
  - In `'te'` mode, when translated, keeps the translation notice and displays Telugu heading (only if non-empty) and Telugu statutory text alongside an `ENGLISH STATUTORY TEXT` reference card. When untranslated (e.g., BNSS/BSA), preserves the existing untranslated notice and `View English Provision` flow.
  - Displays structured IPC numbers (`Related IPC Sections: 428, 429` for Section 325 — never raw `428429` and never IPC descriptions), `New Provision in BNS (No IPC Equivalent)` badge when applicable, and statutory keywords when present.

---

## 4. Verification Results

Commands executed inside `frontend/` after the final code/test edits:

1. **Scoped static analysis** on modified and added files:
   ```powershell
   flutter analyze lib/features/sections/ lib/features/browse/ test/unit/bns_workbook_integration_test.dart test/widget/bns_workbook_ui_test.dart
   ```
   Result: **Exit code 0 — `No issues found!`**

2. **Full package static analysis**:
   ```powershell
   flutter analyze
   ```
   Result: **Exit code 1 — 10 pre-existing `info` (`deprecated_member_use` for Radio `groupValue`/`onChanged`) in untouched `lib/features/settings/screens/settings_screen.dart` only; 0 errors, 0 warnings, and 0 issues in any modified or added file.**

3. **Complete Flutter test suite**:
   ```powershell
   flutter test
   ```
   Result: **Exit code 0 — All 235 tests passed (`+235: All tests passed!`).**  
   Coverage includes all pre-existing unit/widget tests plus the new Task 2.5 tests in `test/unit/bns_workbook_integration_test.dart` and `test/widget/bns_workbook_ui_test.dart` verifying:
   - Parsing of all new BNS workbook fields and chapter aliases.
   - Null-safe handling for BNSS/BSA payloads.
   - English-only chapter cards and English-only section cards.
   - Supplied Telugu chapter name rendered in opened chapter detail.
   - English & Telugu statutory text display (with `TELUGU TEXT / TRANSLATION` label and genuine `heading_te` check) and preserved language switching.
   - Section 325 IPC references displayed as `428, 429` (never `428429`).
   - Exact preservation of non-sequential API chapter numbers (`15` → `17` without Chapter `16` or renumbering).

---

## 5. Unresolved API / UI Mismatches (Chapter 16)

- **Static `LawMetadata.bns.totalChapters` vs Live API Chapter Count**:
  - Live Task 2.4 endpoint `GET /chapters/?act=bns` returns **19 workbook chapters** (`1–15`, `17–20`), excludes Chapter `16` (`GET /chapters/16?act=bns` returns `404 Not Found`), and maps Sections `298–302` under Chapter `15` (`మతపరమైన నేరాలు`).
  - Meanwhile, static `LawMetadata.bns` in `frontend/lib/features/sections/models/law_metadata.dart` still specifies `totalChapters: 20` (`"20 Chapters · 358 Sections"` shown on `HomeScreen` `LawCard` and `"20 Chapters"` on `ExploreLawsScreen` `LawBanner`).
  - As required by Task 2.5 ("Do not independently decide whether Chapter 16 should exist or be excluded. Do not add, remove, renumber, or reconstruct chapters."), no hardcoded chapter count or chapter mapping changes were made: `ExploreLawsScreen` displays `CHAPTERS (19)` and exact API chapter identifiers (`15`, `17`, ..., `20`) while `LawMetadata.bns` remains untouched pending a deliberate product decision on Chapter 16.
- **Offline Bookmark Cards (`SavedScreen`)**:
  - `frontend/lib/features/saved/screens/saved_screen.dart` retains optional display of cached `BookmarkedSection.headingTe` because pre-existing `test/widget/saved_screen_test.dart` asserts that behavior; browse/search/chapter `SectionCard` and section rows are strictly English-only.

---

## 6. Non-Modification Confirmation

- Backend Python code, FastAPI routes, SQLite database (`backend/data/lexindia.db`, `SHA-256 = cf9b1c167e473ceb077c693d95dc837ffc43cb27811d6a0aa5be2c0c8d805cf8`), original BNS Excel workbook, prepared JSON files, and BNSS/BSA database records were **not modified** during Task 2.5.
