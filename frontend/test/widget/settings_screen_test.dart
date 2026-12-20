import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/language/language_controller.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/settings/screens/about_screen.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SettingsScreen Widget Tests', () {
    late LocalStorageService storageService;
    late ThemeController themeController;
    late LanguageController languageController;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storageService = LocalStorageService();
      themeController = ThemeController(storageService: storageService);
      languageController = LanguageController(storageService: storageService);
    });

    testWidgets('renders Appearance, Reading Preference, and Legal sections', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await themeController.initialize();
        await languageController.initialize();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System Default'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      expect(find.text('Language'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('తెలుగు (Telugu)'), findsOneWidget);

      expect(find.text('Legal'), findsOneWidget);
      expect(find.text('About Nyaya Mitra'), findsOneWidget);
      expect(find.text('Legal disclaimer'), findsOneWidget);
      expect(find.text('Statutory source'), findsOneWidget);
      expect(find.text('About'), findsOneWidget);
    });

    testWidgets('tapping theme mode options updates ThemeController', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await themeController.initialize();
        await languageController.initialize();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(themeController.themeMode, ThemeMode.system);

      // Tap Dark Mode
      final darkOption = find.byKey(const Key('theme_radio_dark'));
      await tester.ensureVisible(darkOption);
      await tester.tap(darkOption);
      await tester.pumpAndSettle();
      expect(themeController.themeMode, ThemeMode.dark);
      expect(themeController.isDarkMode, isTrue);

      // Tap Light Mode
      final lightOption = find.byKey(const Key('theme_radio_light'));
      await tester.ensureVisible(lightOption);
      await tester.tap(lightOption);
      await tester.pumpAndSettle();
      expect(themeController.themeMode, ThemeMode.light);
      expect(themeController.isLightMode, isTrue);

      // Tap System Default
      final systemOption = find.byKey(const Key('theme_radio_system'));
      await tester.ensureVisible(systemOption);
      await tester.tap(systemOption);
      await tester.pumpAndSettle();
      expect(themeController.themeMode, ThemeMode.system);
    });

    testWidgets('tapping reading language options updates LanguageController', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await themeController.initialize();
        await languageController.initialize();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(languageController.defaultLanguage, 'en');

      // Tap Telugu option
      final teOption = find.byKey(const Key('language_radio_te'));
      await tester.ensureVisible(teOption);
      await tester.pumpAndSettle();
      await tester.tap(teOption);
      await tester.pumpAndSettle();
      expect(languageController.defaultLanguage, 'te');
      expect(languageController.isTelugu, isTrue);

      // Tap English option
      final enOption = find.byKey(const Key('language_radio_en'));
      await tester.ensureVisible(enOption);
      await tester.pumpAndSettle();
      await tester.tap(enOption);
      await tester.pumpAndSettle();
      expect(languageController.defaultLanguage, 'en');
      expect(languageController.isEnglish, isTrue);
    });

    testWidgets('tapping About Nyaya Mitra navigates to AboutScreen', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await themeController.initialize();
        await languageController.initialize();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings_about_tile')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settings_about_tile')));
      await tester.pumpAndSettle();

      expect(find.byType(AboutScreen), findsOneWidget);
      expect(find.text('About Nyaya Mitra'), findsOneWidget);
    });

    testWidgets(
      'tapping Legal Disclaimer tile shows dialog with Understood button',
      (tester) async {
        await tester.runAsync(() async {
          await themeController.initialize();
          await languageController.initialize();
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SettingsScreen(
                themeController: themeController,
                languageController: languageController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('settings_disclaimer_tile')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_disclaimer_tile')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Understood'), findsOneWidget);

        await tester.tap(find.text('Understood'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets('narrow viewport (320px) does not overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.runAsync(() async {
        await themeController.initialize();
        await languageController.initialize();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Settings'), findsOneWidget);
    });
  });
}
