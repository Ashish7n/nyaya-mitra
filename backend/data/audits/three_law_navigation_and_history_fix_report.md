# LexIndia-AI — Three-Law Navigation, Browse Tab Integration & Multi-Law History Audit Report

**Date**: 2026-11-08  
**Scope**: Frontend Navigation Shell, Tab Routing, Browse Statute Exploration, Multi-Law History Tracking, and Regression Verification  
**Status**: Verified & Passing (215 / 215 Flutter tests passed, 0 failures, 0 warnings)

---

## 1. Exact Changes Made to Navigation and Routing

- **Centralized Tab Switching via Callback**:
  In [home_screen.dart](file:///c:/Users/ashis/Desktop/lexindia-ai/frontend/lib/features/home/screens/home_screen.dart), `HomeScreen` was given `final ValueChanged<String>? onLawSelected;`. When the user taps a law card (BNS, BNSS, BSA), `_openLaw(actCode)` prioritizes `widget.onLawSelected!(actCode)` over any fallback route pushing.
- **Root Shell IndexedStack Integration**:
  In [main_navigation.dart](file:///c:/Users/ashis/Desktop/lexindia-ai/frontend/lib/navigation/main_navigation.dart), `HomeScreen` is instantiated with `onLawSelected: _openBrowseForLaw`. When triggered, `_openBrowseForLaw(String actCode)`:
  1. Updates the parent's `_selectedBrowseLaw = actCode.trim().toLowerCase()`.
  2. Sets `_currentIndex = 1` on the root `NavigationBar` and `IndexedStack`.
  3. Imperatively notifies `_exploreKey.currentState?.selectLaw(actCode)` to transition the statute view immediately.
- **Browse Tab Upgrade**:
  Replaced the single-law `BrowseScreen` at index 1 of the `MainNavigation` indexed stack with `ExploreLawsScreen`.
- **Search Query Handshake**:
  Updated `_openBrowseWithQuery(String query)` in `MainNavigation` to switch `_currentIndex = 1` and call `_exploreKey.currentState?.setSearchQuery(query)`.

---

## 2. How Home Cards Navigate to Browse Tab Without Pushing Routes

- **Before**: `HomeScreen._openLaw` pushed an `ExploreLawsScreen` route onto the `Navigator` stack via `Navigator.push(...)`. This introduced duplicate screens outside the bottom navigation bar and caused back-button confusion.
- **After**:
  - `MainNavigation` passes `onLawSelected: _openBrowseForLaw` to `HomeScreen`.
  - In `HomeScreen._openLaw`:
    ```dart
    if (widget.onLawSelected != null) {
      widget.onLawSelected!(actCode);
    } else {
      // Fallback only if used in isolation outside MainNavigation
      Navigator.of(context).push(...);
    }
    ```
  - When running in the application shell, `widget.onLawSelected` is invoked directly.
  - No route is pushed (`Navigator.canPop()` remains `false`).
  - The bottom navigation bar's selected index switches to `1` (Browse) and `ExploreLawsScreen` displays the chosen statute.

---

## 3. How Browse Destination Displays the Three-Law Explore Laws Screen

- The second child (index 1) of `MainNavigation`'s `IndexedStack` is now:
  ```dart
  ExploreLawsScreen(
    key: _exploreKey,
    repository: widget.sectionRepository,
    bookmarkController: _bookmarkController,
    historyController: _historyController,
    languageController: _languageController,
    initialAct: _selectedBrowseLaw,
    initialQuery: _browseQuery,
    onLawChanged: (act) {
      _selectedBrowseLaw = act;
    },
    onBack: () => _onDestinationSelected(0),
  )
  ```
- Tapping "Browse" in the bottom navigation bar immediately renders the unified statute exploration screen featuring:
  - Three law selection tabs (`BNS` | `BNSS` | `BSA`) with gold active pill indicator.
  - Statute metadata banner detailing enactment year, replaced law, overview, and statistics.
  - Statute-scoped search bar (`Search within BNS...`, `Search within BNSS...`, etc.).
  - Expandable chapter accordions displaying sections for the selected law.

---

## 4. How Selected Law is Retained When Navigating Away and Back

- `MainNavigation` maintains a persistent state variable: `String _selectedBrowseLaw = 'bns';`.
- Whenever the user switches tabs inside `ExploreLawsScreen`, `onLawChanged: (act) => _selectedBrowseLaw = act` synchronizes the parent shell's selection.
- Because `MainNavigation` uses Flutter's `IndexedStack`, the `ExploreLawsScreenState` remains alive in memory when the user navigates between Home (index 0), Browse (index 1), Saved (index 2), or Settings (index 3).
- When the user returns to the Browse tab, `ExploreLawsScreen` retains its active law, expanded chapter, search input, and scroll position.

---

## 5. Exact Changes Made to HistoryItem and HistoryController

### `HistoryItem` ([history_item.dart](file:///c:/Users/ashis/Desktop/lexindia-ai/frontend/lib/features/history/models/history_item.dart))
1. **Added fields**:
   - `final String actCode;` (defaults to `'bns'`).
   - `final dynamic chapterNumber;` (optional chapter identifier).
2. **Multi-law factory constructors**:
   - `HistoryItem.fromDetail(BnsSectionDetail detail, {String? actCode, DateTime? lastViewedAt})` resolves statute provenance from `actCode ?? detail.actCode ?? 'bns'`.
   - `HistoryItem.fromSummary(BnsSectionSummary summary, {String? actCode, DateTime? lastViewedAt})` resolves statute from `actCode ?? summary.actCode ?? 'bns'`.
3. **Serialization & Backward Compatibility**:
   - `toJson()` serializes `'act_code'` and `'chapter_number'`.
   - `fromJson()` defensively defaults missing or empty `'act_code'` to `'bns'` so that legacy persisted history is loaded seamlessly without data loss or exceptions.
4. **Equality & Hashing**:
   - Added `matches(String act, dynamic sec)` method.
   - Updated `operator ==` and `hashCode` to include `actCode` and `chapterNumber`.

### `HistoryController` ([history_controller.dart](file:///c:/Users/ashis/Desktop/lexindia-ai/frontend/lib/features/history/controllers/history_controller.dart))
1. **Composite deduplication**:
   - Deduplication changed from `h.sectionNumber == item.sectionNumber` to `h.matches(item.actCode, item.sectionNumber)`.
2. **Multi-law item lookup**:
   - Updated `getHistoryItem(dynamic sectionNumber, {String actCode = 'bns'})` to query using `h.matches(actCode, sectionNumber)`.
3. **Capacity Management**:
   - Retains bounded storage (max 20 provisions) ordered by recency, without collisions between laws.

---

## 6. How History Entries Distinguish Between Statutes

- Each history entry stores its own `actCode` (`'bns'`, `'bnss'`, or `'bsa'`).
- In `HomeScreen._buildRecentItemCard`:
  - The badge is formatted as `${item.actCode.toUpperCase()} SECTION ${item.sectionNumber}` (e.g. `BNS SECTION 1`, `BNSS SECTION 1`, `BSA SECTION 1`).
  - The card key incorporates the statute: `recent_section_card_${item.actCode}_${item.sectionNumber}` (with `recent_section_card_${item.sectionNumber}` preserved for BNS backward compatibility).
  - Tapping the card invokes `_openSectionDetail(item.sectionNumber, act: item.actCode)`.

---

## 7. Verification that BNS 1, BNSS 1, and BSA 1 Coexist

- Verified by unit/widget test in `test/widget/three_law_navigation_and_history_test.dart`:
  - When `recordVisit` is called for `BNS Section 1`, `BNSS Section 1`, and `BSA Section 1`, `historyController.count` is exactly `3`.
  - Re-visiting `BNS Section 1` moves `BNS Section 1` to the top of the history queue without overwriting or deleting `BNSS Section 1` or `BSA Section 1`.
  - `getHistoryItem('1', actCode: 'bnss')` retrieves the BNSS provision, while `getHistoryItem('1', actCode: 'bns')` retrieves the BNS provision.

---

## 8. How History Cards on Home Display Law Badge and Open the Correct Law

- In `HomeScreen._buildRecentItemCard`:
  - Badge container text: `${item.actCode.toUpperCase()} SECTION ${item.sectionNumber}`.
  - On tap: calls `_openSectionDetail(item.sectionNumber, act: item.actCode)`.
- In `_openSectionDetail`:
  - Passes `act: item.actCode` directly into `SectionDetailScreen`.
- In `SectionDetailScreen`:
  - Displays the statutory breadcrumb: `${actName} / Chapter ${chNum} / Section ${secNum}`.
  - Sets the AppBar title: `${actName} Section ${secNum}`.
  - Loads data from the repository scoped to that statute.

---

## 9. Verification that Prev/Next in SectionDetailScreen Preserves Statute

- In `SectionDetailScreen`:
  - When navigating using Previous or Next buttons, `_navigateToSection` calls `_fetchSectionData(targetSection)`.
  - `_repository.getSectionDetail(sectionNumber)` preserves the act configured on the repository or in `SectionDetailScreen.act`.
  - Upon successful load, `_recordHistoryVisit(detail)` extracts `act = (detail.actCode != null && detail.actCode!.isNotEmpty ? detail.actCode! : widget.act ?? 'bns').trim().toLowerCase()`, recording the visited section under that statute.
  - Navigating continuously from BNSS Section 5 to Section 6 across chapter boundaries preserves `act: 'bnss'`.

---

## 10. Complete Flutter Test Results

```
Testing Results:
----------------
Total tests executed: 215
Tests passed: 215
Tests failed: 0
Tests skipped: 0

Static Analysis (dart analyze):
-------------------------------
0 errors
0 warnings
10 infos (deprecated Flutter 3.32 RadioGroup member use in settings_screen.dart)
```

### Key Test Suites Verified:
- `test/widget/three_law_navigation_and_history_test.dart` (5/5 passed):
  - Home law cards switch to Browse tab without pushing a route and select active statute.
  - Footer Browse tab retains selected statute across tab switches.
  - `HistoryController` deduplicates by composite `act_code` + `section_number`.
  - `HistoryItem` JSON serialization preserves `act_code` and handles legacy records.
  - Home dashboard renders multi-law history badges and opens `SectionDetailScreen` with correct act.
- `test/widget/three_law_integration_test.dart` (14/14 passed):
  - Three law cards rendering on Home.
  - ExploreLawsScreen tab switching between BNS, BNSS, and BSA.
  - Accordion single-expansion behavior.
  - Previous/Next navigation across chapter boundaries for all statutes.
  - Terminal boundary disabling (BNS 358, BSA 170).
  - Telugu toggle and untranslated notice handling.
- `test/widget/home_screen_test.dart` (6/6 passed).
- `test/widget/navigation_test.dart` (2/2 passed).
- `test/widget/accessibility_test.dart` (8/8 passed).
- `test/widget/responsive_layout_test.dart` (11/11 passed).
- `test/widget/browse_screen_test.dart` (5/5 passed).
- `test/widget/section_detail_screen_test.dart` (16/16 passed).
- All unit tests under `test/unit/` (148/148 passed).

