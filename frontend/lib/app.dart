import 'shared/widgets/theme_fade.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/language/language_controller.dart';
import 'core/providers/theme_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/account/controllers/account_controller.dart';
import 'features/account/screens/startup_gate.dart';
import 'features/bookmarks/controllers/bookmark_controller.dart';
import 'features/history/controllers/history_controller.dart';
import 'features/sections/services/section_repository.dart';
import 'navigation/main_navigation.dart';

/// Root application widget for Nyaya Mitra.
/// Reactive to system, light, and dark theme changes via [themeProvider]
/// (or an optional injected [themeController] for legacy test compatibility).
class NyayaMitraApp extends ConsumerWidget {
  final ThemeController? themeController;
  final LanguageController? languageController;
  final AccountController? accountController;
  final SectionRepository? sectionRepository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final Duration introDuration;

  const NyayaMitraApp({
    super.key,
    this.themeController,
    this.languageController,
    this.accountController,
    this.sectionRepository,
    this.bookmarkController,
    this.historyController,
    this.introDuration = Duration.zero,
  });

  Widget _buildMaterialApp(ThemeMode themeMode) {
    return MaterialApp(
      title: 'Nyaya Mitra',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) =>
          ThemeFade(child: child ?? const SizedBox.shrink()),
      home: StartupGate(
        accountController: accountController,
        introDuration: introDuration,
        child: MainNavigation(
          themeController: themeController,
          languageController: languageController,
          accountController: accountController,
          sectionRepository: sectionRepository,
          bookmarkController: bookmarkController,
          historyController: historyController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final legacyTheme = themeController;
    if (legacyTheme != null) {
      return ListenableBuilder(
        listenable: legacyTheme,
        builder: (context, _) => _buildMaterialApp(legacyTheme.themeMode),
      );
    }
    final themeMode = ref.watch(themeProvider);
    return _buildMaterialApp(themeMode);
  }
}
