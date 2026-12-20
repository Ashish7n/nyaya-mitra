import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable state for primary tab navigation and Home -> Explore handoff.
@immutable
class NavigationState {
  final int currentIndex;
  final String selectedBrowseLaw;
  final String? browseQuery;
  final int browseQueryRevision;
  final int browseLawRevision;

  const NavigationState({
    this.currentIndex = 0,
    this.selectedBrowseLaw = 'bns',
    this.browseQuery,
    this.browseQueryRevision = 0,
    this.browseLawRevision = 0,
  });

  NavigationState copyWith({
    int? currentIndex,
    String? selectedBrowseLaw,
    String? browseQuery,
    bool clearBrowseQuery = false,
    int? browseQueryRevision,
    int? browseLawRevision,
  }) {
    return NavigationState(
      currentIndex: currentIndex ?? this.currentIndex,
      selectedBrowseLaw: selectedBrowseLaw ?? this.selectedBrowseLaw,
      browseQuery: clearBrowseQuery ? null : (browseQuery ?? this.browseQuery),
      browseQueryRevision: browseQueryRevision ?? this.browseQueryRevision,
      browseLawRevision: browseLawRevision ?? this.browseLawRevision,
    );
  }
}

/// Declarative Riverpod 3 notifier replacing imperative `GlobalKey` calls
/// between [MainNavigation], `HomeScreen`, and `ExploreLawsScreen`.
class NavigationNotifier extends Notifier<NavigationState> {
  static const int homeTabIndex = 0;
  static const int exploreTabIndex = 1;
  static const int savedTabIndex = 2;
  static const int settingsTabIndex = 3;

  @override
  NavigationState build() => const NavigationState();

  /// Switches the active bottom-navigation destination tab.
  void selectTab(int index) {
    if (index < 0 || index > settingsTabIndex) return;
    if (state.currentIndex == index) return;
    state = state.copyWith(currentIndex: index);
  }

  /// Opens the Explore tab focused on [actCode] (`bns`, `bnss`, or `bsa`).
  void openBrowseForLaw(String actCode) {
    final cleanAct = actCode.trim().toLowerCase();
    if (cleanAct.isEmpty) return;
    state = state.copyWith(
      currentIndex: exploreTabIndex,
      selectedBrowseLaw: cleanAct,
      clearBrowseQuery: true,
      browseLawRevision: state.browseLawRevision + 1,
    );
  }

  /// Updates the active Explore statute without forcing a tab switch.
  void setSelectedBrowseLaw(String actCode) {
    final cleanAct = actCode.trim().toLowerCase();
    if (cleanAct.isEmpty || cleanAct == state.selectedBrowseLaw) return;
    state = state.copyWith(selectedBrowseLaw: cleanAct);
  }

  /// Opens the Explore tab and dispatches [query] declaratively.
  void openBrowseWithQuery(String query) {
    final trimmed = query.trim();
    state = state.copyWith(
      currentIndex: exploreTabIndex,
      browseQuery: trimmed,
      browseQueryRevision: state.browseQueryRevision + 1,
    );
  }

  /// Clears any pending search query handoff.
  void clearBrowseQuery() {
    if (state.browseQuery == null) return;
    state = state.copyWith(clearBrowseQuery: true);
  }
}

/// Global provider for primary tab navigation and Explore handoff state.
final navigationProvider =
    NotifierProvider<NavigationNotifier, NavigationState>(
      NavigationNotifier.new,
    );
