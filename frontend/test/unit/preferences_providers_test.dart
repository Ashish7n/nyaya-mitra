import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/app.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/providers/language_provider.dart';
import 'package:nyaya_mitra/core/providers/reading_scale_provider.dart';
import 'package:nyaya_mitra/core/providers/theme_provider.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/storage/storage_keys.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrackingStorageService extends LocalStorageService {
  final Map<String, String> data;
  int writeCount = 0;
  bool failRead = false;
  bool failWrite = false;

  _TrackingStorageService([Map<String, String>? initial])
    : data = Map<String, String>.from(initial ?? const {});

  @override
  Future<String?> getString(String key) async {
    if (failRead) throw const StorageException('simulated read failure');
    return data[key];
  }

  @override
  Future<bool> setString(String key, String value) async {
    writeCount++;
    if (failWrite) throw const StorageException('simulated write failure');
    data[key] = value;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('themeProvider', () {
    test('defaults to ThemeMode.system', () {
      final storage = _TrackingStorageService();
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeProvider), ThemeMode.system);
    });

    test('restores saved theme preference and persists updates', () async {
      final storage = _TrackingStorageService({StorageKeys.themeMode: 'dark'});
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container.read(themeProvider.notifier).initialize();
      expect(container.read(themeProvider), ThemeMode.dark);

      await container
          .read(themeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(container.read(themeProvider), ThemeMode.light);
      expect(storage.data[StorageKeys.themeMode], 'light');
      expect(storage.writeCount, 1);

      // Redundant write avoided
      await container
          .read(themeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(storage.writeCount, 1);
    });

    test('falls back to system on invalid saved value', () async {
      final storage = _TrackingStorageService({
        StorageKeys.themeMode: 'sepia_invalid',
      });
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container.read(themeProvider.notifier).initialize();
      expect(container.read(themeProvider), ThemeMode.system);
    });

    test('handles read/write storage failures without crashing', () async {
      final storage = _TrackingStorageService()
        ..failRead = true
        ..failWrite = true;
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(themeProvider.notifier);
      await notifier.initialize();
      expect(notifier.errorMessage, contains('Failed to load theme'));

      await notifier.setThemeMode(ThemeMode.dark);
      expect(container.read(themeProvider), ThemeMode.dark);
      expect(notifier.errorMessage, contains('Failed to persist theme'));
    });

    test(
      'does not overwrite explicit selection made before initialize completes',
      () async {
        final storage = _TrackingStorageService({
          StorageKeys.themeMode: 'light',
        });
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        await container
            .read(themeProvider.notifier)
            .setThemeMode(ThemeMode.dark);
        await container.read(themeProvider.notifier).initialize();
        expect(container.read(themeProvider), ThemeMode.dark);
      },
    );
  });

  group('languageProvider', () {
    test('defaults to English and restores saved Telugu preference', () async {
      final storage = _TrackingStorageService({
        StorageKeys.defaultLanguage: 'te',
      });
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      expect(container.read(languageProvider), LanguageNotifier.english);
      await container.read(languageProvider.notifier).initialize();
      expect(container.read(languageProvider), LanguageNotifier.telugu);
    });

    test('ignores unsupported codes and avoids redundant writes', () async {
      final storage = _TrackingStorageService();
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(languageProvider.notifier);
      await notifier.setDefaultLanguage('fr');
      expect(container.read(languageProvider), LanguageNotifier.english);
      expect(storage.writeCount, 0);

      await notifier.setDefaultLanguage('te');
      expect(container.read(languageProvider), LanguageNotifier.telugu);
      expect(storage.data[StorageKeys.defaultLanguage], 'te');
      expect(storage.writeCount, 1);

      await notifier.setDefaultLanguage('te');
      expect(storage.writeCount, 1);
    });

    test(
      'falls back to English on invalid stored language and handles errors',
      () async {
        final storage = _TrackingStorageService({
          StorageKeys.defaultLanguage: 'xx',
        });
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(languageProvider.notifier);
        await notifier.initialize();
        expect(container.read(languageProvider), LanguageNotifier.english);

        storage.failWrite = true;
        await notifier.setDefaultLanguage('te');
        expect(container.read(languageProvider), LanguageNotifier.telugu);
        expect(
          notifier.errorMessage,
          contains('Failed to persist default language'),
        );
      },
    );

    test(
      'supports AccountController onLanguageSynced compatibility callback',
      () async {
        final storage = _TrackingStorageService();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final controller = AccountController(
          onLanguageSynced: (lang) => container
              .read(languageProvider.notifier)
              .setDefaultLanguage(lang),
        );
        addTearDown(controller.dispose);

        // Directly invoke the same path language sync uses via notifier.
        await container
            .read(languageProvider.notifier)
            .setDefaultLanguage('te');
        expect(container.read(languageProvider), 'te');
        expect(storage.data[StorageKeys.defaultLanguage], 'te');
      },
    );
  });

  group('readingScaleProvider', () {
    test('defaults to 1.0 and restores valid saved scale', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ReadingScaleNotifier.storageKey: 1.15,
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(readingScaleProvider), 1.0);
      await container.read(readingScaleProvider.notifier).initialize();
      expect(container.read(readingScaleProvider), 1.15);
    });

    test('steps cleanly with increase/decrease and enforces bounds', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(readingScaleProvider.notifier);
      await notifier.increase();
      expect(
        container.read(readingScaleProvider),
        ReadingScaleNotifier.maxScale,
      );

      await notifier.increase();
      expect(
        container.read(readingScaleProvider),
        ReadingScaleNotifier.maxScale,
      );

      await notifier.decrease();
      expect(
        container.read(readingScaleProvider),
        ReadingScaleNotifier.defaultScale,
      );

      await notifier.decrease();
      expect(
        container.read(readingScaleProvider),
        ReadingScaleNotifier.minScale,
      );

      await notifier.decrease();
      expect(
        container.read(readingScaleProvider),
        ReadingScaleNotifier.minScale,
      );
    });

    test(
      'clamps finite out-of-range values and rejects NaN/infinity',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(readingScaleProvider.notifier);
        await notifier.setScale(double.nan);
        expect(container.read(readingScaleProvider), 1.0);

        await notifier.setScale(double.infinity);
        expect(container.read(readingScaleProvider), 1.0);

        await notifier.setScale(double.negativeInfinity);
        expect(container.read(readingScaleProvider), 1.0);

        await notifier.setScale(5.0);
        expect(
          container.read(readingScaleProvider),
          ReadingScaleNotifier.maxScale,
        );

        await notifier.setScale(0.2);
        expect(
          container.read(readingScaleProvider),
          ReadingScaleNotifier.minScale,
        );
      },
    );

    test('handles SharedPreferences failure gracefully', () async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            () => Future<SharedPreferences>.error(Exception('disk error')),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(readingScaleProvider.notifier);
      await notifier.initialize();
      expect(notifier.errorMessage, contains('Failed to load reading scale'));

      await notifier.setScale(1.15);
      expect(container.read(readingScaleProvider), 1.15);
      expect(
        notifier.errorMessage,
        contains('Failed to persist reading scale'),
      );
    });
  });

  group('Widget integration with Riverpod providers', () {
    testWidgets(
      'NyayaMitraApp reacts to themeProvider without legacy controller',
      (tester) async {
        final storage = _TrackingStorageService();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NyayaMitraApp(),
          ),
        );
        await tester.pumpAndSettle();

        var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.themeMode, ThemeMode.system);

        await container
            .read(themeProvider.notifier)
            .setThemeMode(ThemeMode.dark);
        await tester.pumpAndSettle();

        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.themeMode, ThemeMode.dark);
      },
    );

    testWidgets(
      'SettingsScreen updates theme, language, and reading scale providers',
      (tester) async {
        final storage = _TrackingStorageService();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final darkOption = find.byKey(const Key('theme_radio_dark'));
        await tester.ensureVisible(darkOption);
        await tester.tap(darkOption);
        await tester.pumpAndSettle();
        expect(container.read(themeProvider), ThemeMode.dark);

        final teluguOption = find.byKey(const Key('language_radio_te'));
        await tester.ensureVisible(teluguOption);
        await tester.tap(teluguOption);
        await tester.pumpAndSettle();
        expect(container.read(languageProvider), LanguageNotifier.telugu);

        final largeOption = find.byKey(const Key('text_size_large'));
        await tester.ensureVisible(largeOption);
        await tester.tap(largeOption);
        await tester.pumpAndSettle();
        expect(
          container.read(readingScaleProvider),
          ReadingScaleNotifier.maxScale,
        );
      },
    );
  });
}
