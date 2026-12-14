import 'shared/widgets/theme_fade.dart';
import 'package:flutter/material.dart';
import 'core/language/language_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/account/controllers/account_controller.dart';
import 'features/account/screens/startup_gate.dart';
import 'features/account/services/auth_link_service.dart';
import 'features/bookmarks/controllers/bookmark_controller.dart';
import 'features/history/controllers/history_controller.dart';
import 'features/sections/services/section_repository.dart';
import 'navigation/main_navigation.dart';

/// Root application widget for Nyaya Mitra.
/// Reactive to system, light, and dark theme changes via ThemeController.
class NyayaMitraApp extends StatelessWidget {
  final ThemeController themeController;
  final LanguageController? languageController;
  final AccountController? accountController;
  final SectionRepository? sectionRepository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final AuthLinkService? authLinkService;

  const NyayaMitraApp({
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Nyaya Mitra',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeController.themeMode,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) =>
              ThemeFade(child: child ?? const SizedBox.shrink()),
          home: StartupGate(
            accountController: accountController,
            child: MainNavigation(
              themeController: themeController,
              languageController: languageController,
              accountController: accountController,
              sectionRepository: sectionRepository,
              bookmarkController: bookmarkController,
              historyController: historyController,
              authLinkService: authLinkService,
            ),
          ),
        );
      },
    );
  }
}
