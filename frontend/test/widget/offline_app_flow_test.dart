import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/app.dart';
import 'package:nyaya_mitra/core/language/language_controller.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Offline App End-to-End Flow Widget Tests', () {
    late ThemeController themeController;
    late LanguageController languageController;
    late BookmarkController bookmarkController;
    late HistoryController historyController;
    late SectionRepository offlineRepository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'nyaya_mitra_welcome_completed': true,
      });
      final storage = LocalStorageService();
      themeController = ThemeController(storageService: storage);
      languageController = LanguageController(storageService: storage);
      bookmarkController = BookmarkController(storageService: storage);
      historyController = HistoryController(storageService: storage);
      await themeController.initialize();
      await languageController.initialize();
      await bookmarkController.initialize();
      await historyController.initialize();

      OfflineLegalDataSource.instance.resetCacheForTesting();
      offlineRepository = SectionRepository.offlineOnly();
    });

    Future<void> scrollAndTapInScreen<T extends StatefulWidget>(
      WidgetTester tester,
      Key key, {
      double delta = 250,
    }) async {
      final scrollable = find.descendant(
        of: find.byType(T),
        matching: find.byType(Scrollable),
      );
      final target = find.byKey(key);
      await tester.scrollUntilVisible(
        target,
        delta,
        scrollable: scrollable.first,
      );
      await tester.pumpAndSettle();
      // Nudge into comfortable hittable viewport away from top/bottom bars.
      final center = tester.getCenter(target);
      if (center.dy > 500) {
        await tester.drag(scrollable.first, const Offset(0, -180));
        await tester.pumpAndSettle();
      } else if (center.dy < 80) {
        await tester.drag(scrollable.first, const Offset(0, 180));
        await tester.pumpAndSettle();
      }
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'launches standalone app offline, switches BNS/BNSS/BSA, searches, navigates sections, checks Telugu availability, and bookmarks',
      (tester) async {
        expect(offlineRepository.isOfflineOnly, isTrue);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              tokenStorageProvider.overrideWithValue(
                TokenStorage(store: InMemorySecureKeyValueStore()),
              ),
            ],
            child: NyayaMitraApp(
              themeController: themeController,
              languageController: languageController,
              sectionRepository: offlineRepository,
              bookmarkController: bookmarkController,
              historyController: historyController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Home screen renders BNS card; tap to open Explore Laws
        await scrollAndTapInScreen<HomeScreen>(
          tester,
          const Key('home_law_card_bns'),
        );

        // Explore Laws loads 20 BNS chapters offline
        expect(find.text('CHAPTERS (20)'), findsOneWidget);

        // Expand BNS Chapter 1 and open Section 1
        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('chapter_card_1'),
        );
        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('chapter_1_section_1'),
        );

        expect(find.byType(SectionDetailScreen), findsOneWidget);
        expect(find.text('SECTION 1'), findsOneWidget);

        // Toggle BNS Section 1 Telugu -> real translation renders
        await tester.tap(find.byKey(const Key('language_pill_te')));
        await tester.pumpAndSettle();
        expect(find.textContaining('భారతీయ న్యాయ సంహిత'), findsWidgets);

        // Toggle back to English & navigate Next -> Section 2
        await tester.tap(find.byKey(const Key('language_pill_en')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('SECTION 2'), findsOneWidget);

        // Bookmark Section 2 and check history
        await tester.tap(find.byKey(const Key('bookmark_action_button')));
        await tester.pumpAndSettle();
        expect(bookmarkController.isBookmarked(2), isTrue);
        expect(historyController.history.length, greaterThanOrEqualTo(2));

        // Return to Explore Laws and verify suffix search for '5'
        await tester.tap(find.byKey(const Key('section_back_button')));
        await tester.pumpAndSettle();

        final searchField = find.descendant(
          of: find.byType(ExploreLawsScreen),
          matching: find.byType(TextField),
        );
        await tester.ensureVisible(searchField);
        await tester.enterText(searchField, '5');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(searchField).controller?.text, '5');
        expect(find.byKey(const Key('search_result_bns_5')), findsOneWidget);

        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('search_result_bns_5')), findsOneWidget);
        expect(find.byKey(const Key('search_result_bns_15')), findsOneWidget);

        await tester.tap(find.byKey(const Key('explore_search_clear_button')));
        await tester.pumpAndSettle();

        // Switch to BNSS -> 39 chapters, verify Telugu unavailable notice
        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('explore_tab_bnss'),
          delta: -250,
        );
        expect(find.text('CHAPTERS (39)'), findsOneWidget);

        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('chapter_card_1'),
        );
        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('chapter_1_section_1'),
        );

        expect(find.text('SECTION 1'), findsOneWidget);
        expect(
          find.byKey(const Key('language_pill_te')),
          findsNothing,
        ); // BNSS has no Telugu statutory edition yet

        await tester.tap(find.byKey(const Key('section_back_button')));
        await tester.pumpAndSettle();

        // Switch to BSA -> 12 chapters
        await scrollAndTapInScreen<ExploreLawsScreen>(
          tester,
          const Key('explore_tab_bsa'),
          delta: -250,
        );
        expect(find.text('CHAPTERS (12)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
