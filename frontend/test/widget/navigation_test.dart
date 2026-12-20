import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nyaya_mitra/app.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/bookmarks/screens/saved_screen.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:nyaya_mitra/shared/widgets/sliding_nav_bar.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';

void main() {
  group('Navigation & Theme Shell Tests', () {
    testWidgets('renders four navigation destinations and switches tabs', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'nyaya_mitra_welcome_completed': true,
      });
      final themeController = ThemeController();
      final mockClient = MockClient((request) async {
        return http.Response(
          '{"total": 0, "page": 1, "page_size": 20, "total_pages": 0, "sections": []}',
          200,
        );
      });
      final repo = SectionRepository(
        apiClient: ApiClient(
          client: mockClient,
          config: const AppConfig(baseUrl: 'http://testserver:8000'),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(
              TokenStorage(store: InMemorySecureKeyValueStore()),
            ),
          ],
          child: NyayaMitraApp(
            themeController: themeController,
            sectionRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Initial screen should be Home
      expect(find.text('Home'), findsWidgets);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Bharatiya Nyaya Sanhita, 2023'), findsOneWidget);

      // Verify all 4 navigation labels exist in approved order
      final navBarFinder = find.byType(SlidingNavBar);
      expect(navBarFinder, findsOneWidget);
      expect(
        find.descendant(of: navBarFinder, matching: find.text('Home')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBarFinder, matching: find.text('Explore')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBarFinder, matching: find.text('Bookmarks')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBarFinder, matching: find.text('Settings')),
        findsOneWidget,
      );
      expect(find.text('History'), findsNothing);
      expect(find.text('Search'), findsNothing);

      // 2. Navigate to Explore
      await tester.tap(
        find.descendant(of: navBarFinder, matching: find.text('Explore')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExploreLawsScreen), findsOneWidget);
      expect(find.text('Explore Laws'), findsOneWidget);

      // 3. Navigate to Bookmarks
      await tester.tap(
        find.descendant(of: navBarFinder, matching: find.text('Bookmarks')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SavedScreen), findsOneWidget);
      expect(find.text('My Bookmarks'), findsOneWidget);
      expect(find.text('No bookmarks yet!'), findsOneWidget);

      // 4. Navigate to Settings
      await tester.tap(
        find.descendant(of: navBarFinder, matching: find.text('Settings')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('System Default'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      // 5. Navigate back to Home via bottom nav and tap BNS card
      await tester.tap(
        find.descendant(of: navBarFinder, matching: find.text('Home')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Tap BNS card in HomeScreen to switch to Explore
      await tester.ensureVisible(find.byKey(const Key('home_law_card_bns')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_law_card_bns')));
      await tester.pumpAndSettle();
      expect(find.byType(ExploreLawsScreen), findsOneWidget);
    });

    testWidgets('ThemeController switches theme mode and rebuilds app', (
      tester,
    ) async {
      final themeController = ThemeController();

      final mockClient = MockClient((request) async {
        return http.Response(
          '{"total": 0, "page": 1, "page_size": 20, "total_pages": 0, "sections": []}',
          200,
        );
      });
      final repo = SectionRepository(
        apiClient: ApiClient(
          client: mockClient,
          config: const AppConfig(baseUrl: 'http://testserver:8000'),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(
              TokenStorage(store: InMemorySecureKeyValueStore()),
            ),
          ],
          child: NyayaMitraApp(
            themeController: themeController,
            sectionRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(themeController.themeMode, ThemeMode.system);

      // Switch to Dark
      themeController.setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(themeController.isDarkMode, isTrue);

      // Switch to Light
      themeController.setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(themeController.isLightMode, isTrue);
    });
  });
}
