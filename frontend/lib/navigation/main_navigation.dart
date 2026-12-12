import 'dart:async';

import '../shared/widgets/sliding_nav_bar.dart';
import '../shared/widgets/tab_active.dart';
import '../shared/widgets/tab_fade.dart';
import 'package:flutter/material.dart';
import '../core/language/language_controller.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/theme_controller.dart';
import '../features/account/controllers/account_controller.dart';
import '../features/account/screens/email_verification_screen.dart';
import '../features/account/screens/reset_password_screen.dart';
import '../features/account/services/auth_link_service.dart';
import '../features/bookmarks/controllers/bookmark_controller.dart';
import '../features/browse/screens/explore_laws_screen.dart';
import '../features/history/controllers/history_controller.dart';
import '../features/home/screens/home_screen.dart';
import '../features/saved/screens/saved_screen.dart';
import '../features/sections/services/section_repository.dart';
import '../features/settings/screens/settings_screen.dart';

/// Primary four-destination navigation shell for Nyaya Mitra:
/// 1. Home
/// 2. Explore
/// 3. Bookmarks
/// 4. Settings
class MainNavigation extends StatefulWidget {
  final ThemeController themeController;
  final LanguageController? languageController;
  final AccountController? accountController;
  final SectionRepository? sectionRepository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final AuthLinkService? authLinkService;

  const MainNavigation({
    super.key,
    required this.themeController,
    this.languageController,
    this.accountController,
    this.sectionRepository,
    this.bookmarkController,
    this.historyController,
    this.authLinkService,
  });

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  late final BookmarkController _bookmarkController;
  late final HistoryController _historyController;
  late final LanguageController _languageController;
  late final AccountController _accountController;
  bool _ownsBookmarkController = false;
  bool _ownsHistoryController = false;
  bool _ownsLanguageController = false;
  bool _ownsAccountController = false;
  late final AuthLinkService _authLinkService;
  StreamSubscription<AuthLinkAction>? _authLinkSub;
  final Set<String> _handledAuthLinkKeys = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.bookmarkController != null) {
      _bookmarkController = widget.bookmarkController!;
      _ownsBookmarkController = false;
    } else {
      _bookmarkController = BookmarkController();
      _ownsBookmarkController = true;
    }
    if (!_bookmarkController.isInitialized) {
      _bookmarkController.initialize();
    }

    if (widget.historyController != null) {
      _historyController = widget.historyController!;
      _ownsHistoryController = false;
    } else {
      _historyController = HistoryController();
      _ownsHistoryController = true;
    }
    if (!_historyController.isInitialized) {
      _historyController.initialize();
    }

    if (widget.languageController != null) {
      _languageController = widget.languageController!;
      _ownsLanguageController = false;
    } else {
      _languageController = LanguageController();
      _ownsLanguageController = true;
    }
    if (!_languageController.isInitialized) {
      _languageController.initialize();
    }

    if (widget.accountController != null) {
      _accountController = widget.accountController!;
      _ownsAccountController = false;
    } else {
      _accountController = AccountController(
        onLanguageSynced: (lang) =>
            _languageController.setDefaultLanguage(lang),
      );
      _ownsAccountController = true;
    }
    if (!_accountController.isInitialized) {
      _accountController.initialize();
    }

    _authLinkService = widget.authLinkService ?? AuthLinkService();
    _authLinkSub = _authLinkService.watchIncomingActions().listen(
      _scheduleAuthLinkHandling,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkInitialAuthLink());
    });
  }

  Future<void> _checkInitialAuthLink() async {
    final action = await _authLinkService.getInitialAction();
    if (action != null && mounted) {
      _scheduleAuthLinkHandling(action);
    }
  }

  void _scheduleAuthLinkHandling(AuthLinkAction action) {
    if (!mounted || !_handledAuthLinkKeys.add(action.dedupKey)) return;
    final screen = switch (action.type) {
      AuthLinkActionType.verifyEmail => EmailVerificationScreen(
        accountController: _accountController,
        initialToken: action.token,
      ),
      AuthLinkActionType.resetPassword => ResetPasswordScreen(
        accountController: _accountController,
        initialToken: action.token,
      ),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  void dispose() {
    _authLinkSub?.cancel();
    if (_ownsBookmarkController) {
      _bookmarkController.dispose();
    }
    if (_ownsHistoryController) {
      _historyController.dispose();
    }
    if (_ownsLanguageController) {
      _languageController.dispose();
    }
    if (_ownsAccountController) {
      _accountController.dispose();
    }
    super.dispose();
  }

  String? _browseQuery;
  String _selectedBrowseLaw = 'bns';
  final GlobalKey<ExploreLawsScreenState> _exploreKey =
      GlobalKey<ExploreLawsScreenState>();

  void _openBrowseForLaw(String actCode) {
    final cleanAct = actCode.trim().toLowerCase();
    setState(() {
      _selectedBrowseLaw = cleanAct;
      _currentIndex = 1;
    });
    _exploreKey.currentState?.selectLaw(cleanAct);
  }

  void _openBrowseWithQuery(String query) {
    setState(() {
      _browseQuery = query;
      _currentIndex = 1;
    });
    _exploreKey.currentState?.setSearchQuery(query);
  }

  void _onDestinationSelected(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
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
        index: _currentIndex,
        child: IndexedStack(
          index: _currentIndex,
          children: [
            for (var i = 0; i < screens.length; i++)
              TabActive(active: i == _currentIndex, child: screens[i]),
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
          selectedIndex: _currentIndex,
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
