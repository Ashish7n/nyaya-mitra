import '../shared/widgets/sliding_nav_bar.dart';
import '../shared/widgets/tab_active.dart';
import '../shared/widgets/tab_fade.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/language/language_controller.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/theme_controller.dart';
import '../features/account/controllers/account_controller.dart';
import '../features/account/providers/account_provider.dart';
import '../features/bookmarks/controllers/bookmark_controller.dart';
import '../features/bookmarks/providers/bookmark_provider.dart';
import '../features/browse/screens/explore_laws_screen.dart';
import '../features/history/controllers/history_controller.dart';
import '../features/history/providers/history_provider.dart';
import '../features/home/screens/home_screen.dart';
import '../features/bookmarks/screens/saved_screen.dart';
import '../features/sections/services/section_repository.dart';
import '../features/settings/screens/settings_screen.dart';
import 'navigation_provider.dart';

/// Primary four-destination navigation shell for Nyaya Mitra:
/// 1. Home
/// 2. Explore
/// 3. Bookmarks
/// 4. Settings
class MainNavigation extends ConsumerStatefulWidget {
  final ThemeController? themeController;
  final LanguageController? languageController;
  final AccountController? accountController;
  final SectionRepository? sectionRepository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;

  const MainNavigation({
    super.key,
    this.themeController,
    this.languageController,
    this.accountController,
    this.sectionRepository,
    this.bookmarkController,
    this.historyController,
  });

  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> {
  BookmarkController? _bookmarkController;
  HistoryController? _historyController;
  LanguageController? _languageController;
  late final AccountController _accountController;

  @override
  void initState() {
    super.initState();
    final legacyBm = widget.bookmarkController;
    if (legacyBm != null) {
      _bookmarkController = legacyBm;
      if (!legacyBm.isInitialized) {
        legacyBm.initialize();
      }
    } else {
      Future.microtask(() {
        if (mounted && !ref.read(bookmarkProvider).isInitialized) {
          ref.read(bookmarkProvider.notifier).initialize();
        }
      });
    }

    final legacyHist = widget.historyController;
    if (legacyHist != null) {
      _historyController = legacyHist;
      if (!legacyHist.isInitialized) {
        legacyHist.initialize();
      }
    } else {
      Future.microtask(() {
        if (mounted && !ref.read(historyProvider).isInitialized) {
          ref.read(historyProvider.notifier).initialize();
        }
      });
    }

    if (widget.languageController != null) {
      _languageController = widget.languageController!;
      if (!_languageController!.isInitialized) {
        _languageController!.initialize();
      }
    }

    if (widget.accountController != null) {
      _accountController = widget.accountController!;
    } else {
      _accountController = ref.read(accountControllerProvider);
    }
    if (!_accountController.isInitialized) {
      _accountController.initialize();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _openBrowseForLaw(String actCode) {
    ref.read(navigationProvider.notifier).openBrowseForLaw(actCode);
  }

  void _openBrowseWithQuery(String query) {
    ref.read(navigationProvider.notifier).openBrowseWithQuery(query);
  }

  void _onDestinationSelected(int index) {
    ref.read(navigationProvider.notifier).selectTab(index);
  }

  @override
  Widget build(BuildContext context) {
    final navState = ref.watch(navigationProvider);
    final currentIndex = navState.currentIndex;

    final screens = [
      HomeScreen(
        bookmarkController: _bookmarkController,
        historyController: _historyController,
        sectionRepository: widget.sectionRepository,
        languageController: _languageController,
        onSearchSubmitted: _openBrowseWithQuery,
        onBrowsePressed: () => _onDestinationSelected(1),
        onLawSelected: _openBrowseForLaw,
        onSavedPressed: () => _onDestinationSelected(2),
      ),
      ExploreLawsScreen(
        repository: widget.sectionRepository,
        bookmarkController: _bookmarkController,
        historyController: _historyController,
        languageController: _languageController,
        initialAct: navState.selectedBrowseLaw,
        initialQuery: navState.browseQuery,
        onLawChanged: (act) =>
            ref.read(navigationProvider.notifier).setSelectedBrowseLaw(act),
        onBack: () => _onDestinationSelected(0),
      ),
      SavedScreen(
        bookmarkController: _bookmarkController,
        historyController: _historyController,
        sectionRepository: widget.sectionRepository,
        languageController: _languageController,
        onBrowsePressed: () => _onDestinationSelected(1),
      ),
      SettingsScreen(
        themeController: widget.themeController,
        languageController: _languageController,
        accountController: _accountController,
      ),
    ];

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: TabFade(
        index: currentIndex,
        child: IndexedStack(
          index: currentIndex,
          children: [
            for (var i = 0; i < screens.length; i++)
              RepaintBoundary(
                child: TabActive(active: i == currentIndex, child: screens[i]),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.editorialCream,
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 1,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? AppColors.softShadowDark
                  : AppColors.softShadowLight,
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SlidingNavBar(
          selectedIndex: currentIndex,
          onSelected: _onDestinationSelected,
          items: const [
            SlidingNavItem(
              Icons.home_outlined,
              Icons.home_rounded,
              'Home',
              'Home dashboard',
            ),
            SlidingNavItem(
              Icons.menu_book_outlined,
              Icons.menu_book_rounded,
              'Explore',
              'Explore BNS, BNSS, and BSA laws',
            ),
            SlidingNavItem(
              Icons.bookmark_outline_rounded,
              Icons.bookmark_rounded,
              'Bookmarks',
              'Bookmarked provisions',
            ),
            SlidingNavItem(
              Icons.settings_outlined,
              Icons.settings_rounded,
              'Settings',
              'Settings and preferences',
            ),
          ],
        ),
      ),
    );
  }
}
