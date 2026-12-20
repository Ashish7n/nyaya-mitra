import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/navigation/main_navigation.dart';
import 'package:nyaya_mitra/shared/widgets/sliding_nav_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Three-Law Navigation, Browse Tab, and History Integration Tests', () {
    const testConfig = AppConfig(baseUrl: 'http://testserver:8000');

    http.Response utf8Response(String body, int statusCode) {
      return http.Response.bytes(
        utf8.encode(body),
        statusCode,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }

    late LocalStorageService storageService;
    late BookmarkController bookmarkController;
    late HistoryController historyController;
    late SectionRepository repository;
    late ThemeController themeController;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storageService = LocalStorageService();
      bookmarkController = BookmarkController(storageService: storageService);
      historyController = HistoryController(storageService: storageService);
      themeController = ThemeController();

      final mockClient = MockClient((request) async {
        final path = request.url.path;
        final act = request.url.queryParameters['act'] ?? 'bns';

        // Chapters endpoint
        if (path == '/chapters' || path == '/chapters/') {
          if (act == 'bnss') {
            return utf8Response('''
            {
              "act": "bnss",
              "total": 1,
              "chapters": [
                {
                  "act_code": "bnss",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1,
                  "source": "Official Gazette"
                }
              ]
            }
            ''', 200);
          } else if (act == 'bsa') {
            return utf8Response('''
            {
              "act": "bsa",
              "total": 1,
              "chapters": [
                {
                  "act_code": "bsa",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1,
                  "source": "Official Gazette"
                }
              ]
            }
            ''', 200);
          } else {
            return utf8Response('''
            {
              "act": "bns",
              "total": 1,
              "chapters": [
                {
                  "act_code": "bns",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1,
                  "source": "Official Gazette"
                }
              ]
            }
            ''', 200);
          }
        }

        // Section detail endpoint
        if (path.startsWith('/sections/')) {
          final segments = path.split('/');
          final secNum = segments[2];
          final isLang = segments.length > 3 && segments[3] == 'language';

          if (isLang) {
            return utf8Response('''
            {
              "section_number": "$secNum",
              "language": "en",
              "heading": "Section $secNum in $act",
              "text": "Statutory body text for section $secNum in $act",
              "translation_status": "source"
            }
            ''', 200);
          }

          return utf8Response('''
          {
            "act_code": "$act",
            "section_number": "$secNum",
            "chapter_number": "1",
            "chapter_heading_en": "PRELIMINARY",
            "heading_en": "Section $secNum in $act",
            "text_en": "Statutory body text for section $secNum in $act",
            "heading_te": null,
            "text_te": null,
            "translation_status": "not_translated",
            "source": "Official Gazette - Act of 2023",
            "previous_section_number": null,
            "next_section_number": "2"
          }
          ''', 200);
        }

        return http.Response('Not Found', 404);
      });

      final apiClient = ApiClient(client: mockClient, config: testConfig);
      repository = SectionRepository(apiClient: apiClient);
    });

    testWidgets(
      'Home law cards switch to Browse tab without pushing a route and select active statute',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await historyController.initialize();
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MainNavigation(
                themeController: themeController,
                sectionRepository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Initial screen is Home
        expect(find.byType(HomeScreen), findsOneWidget);

        // Verify navigator cannot pop (we are at root shell)
        final nav = tester.state<NavigatorState>(find.byType(Navigator));
        expect(nav.canPop(), isFalse);

        // 2. Tap BNSS law card on Home
        await tester.ensureVisible(find.byKey(const Key('home_law_card_bnss')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_law_card_bnss')));
        await tester.pumpAndSettle();

        // Should switch to Explore tab in IndexedStack, NOT push a new route
        expect(nav.canPop(), isFalse);
        final navBar = tester.widget<SlidingNavBar>(find.byType(SlidingNavBar));
        expect(navBar.selectedIndex, 1);

        // ExploreLawsScreen should be active with BNSS selected
        expect(find.byType(ExploreLawsScreen), findsOneWidget);
        expect(
          find.text('Search sections, provisions or topics...'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('law_banner_bnss')), findsOneWidget);
        expect(find.text('Code of Criminal Procedure, 1973'), findsOneWidget);

        // 3. Switch back to Home tab via bottom bar
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<SlidingNavBar>(find.byType(SlidingNavBar))
              .selectedIndex,
          0,
        );

        // 4. Tap BSA law card on Home
        await tester.ensureVisible(find.byKey(const Key('home_law_card_bsa')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_law_card_bsa')));
        await tester.pumpAndSettle();

        // IndexedStack switches to Explore tab, still no pushed route
        expect(nav.canPop(), isFalse);
        expect(
          tester
              .widget<SlidingNavBar>(find.byType(SlidingNavBar))
              .selectedIndex,
          1,
        );
        expect(find.byKey(const Key('law_banner_bsa')), findsOneWidget);
        expect(find.text('Indian Evidence Act, 1872'), findsOneWidget);
      },
    );

    testWidgets(
      'Footer Explore tab retains selected statute across tab switches',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MainNavigation(
                themeController: themeController,
                sectionRepository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open Explore tab via footer
        await tester.tap(find.text('Explore'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('law_banner_bns')), findsOneWidget);

        // 2. Select BNSS tab inside ExploreLawsScreen
        await tester.tap(find.byKey(const Key('explore_tab_bnss')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('law_banner_bnss')), findsOneWidget);

        // 3. Switch to Bookmarks tab
        await tester.tap(find.text('Bookmarks'));
        await tester.pumpAndSettle();
        expect(find.text('My Bookmarks'), findsOneWidget);

        // 4. Switch back to Explore tab
        await tester.tap(find.text('Explore'));
        await tester.pumpAndSettle();

        // BNSS selection must be preserved
        expect(find.byKey(const Key('law_banner_bnss')), findsOneWidget);
      },
    );

    test('HistoryController deduplicates by act_code + section_number', () async {
      await historyController.initialize();
      expect(historyController.count, 0);

      final now = DateTime.now();

      // Record Section 1 for BNS, BNSS, and BSA
      final bns1 = HistoryItem(
        actCode: 'bns',
        sectionNumber: '1',
        headingEn: 'BNS Short title',
        lastViewedAt: now.subtract(const Duration(minutes: 5)),
      );
      final bnss1 = HistoryItem(
        actCode: 'bnss',
        sectionNumber: '1',
        headingEn: 'BNSS Short title',
        lastViewedAt: now.subtract(const Duration(minutes: 3)),
      );
      final bsa1 = HistoryItem(
        actCode: 'bsa',
        sectionNumber: '1',
        headingEn: 'BSA Short title',
        lastViewedAt: now.subtract(const Duration(minutes: 1)),
      );

      await historyController.recordVisit(bns1);
      await historyController.recordVisit(bnss1);
      await historyController.recordVisit(bsa1);

      // Must have 3 distinct entries despite having the same section number '1'
      expect(historyController.count, 3);
      expect(historyController.history[0].actCode, 'bsa');
      expect(historyController.history[1].actCode, 'bnss');
      expect(historyController.history[2].actCode, 'bns');

      // Re-visiting BNS Section 1 moves BNS Section 1 to top without removing BNSS or BSA
      final bns1Revisit = HistoryItem(
        actCode: 'bns',
        sectionNumber: '1',
        headingEn: 'BNS Short title',
        lastViewedAt: DateTime.now(),
      );
      await historyController.recordVisit(bns1Revisit);

      expect(historyController.count, 3);
      expect(historyController.history[0].actCode, 'bns');
      expect(historyController.history[1].actCode, 'bsa');
      expect(historyController.history[2].actCode, 'bnss');

      // Lookup by act
      final lookupBnss = historyController.getHistoryItem('1', actCode: 'bnss');
      expect(lookupBnss, isNotNull);
      expect(lookupBnss?.headingEn, 'BNSS Short title');
    });

    test(
      'HistoryItem JSON serialization preserves act_code and handles legacy records',
      () {
        // 1. Serialization with act_code
        final item = HistoryItem(
          actCode: 'bnss',
          sectionNumber: '42',
          chapterNumber: 3,
          headingEn: 'Arrest of persons',
          lastViewedAt: DateTime.parse('2026-11-08T12:00:00Z'),
        );
        final json = item.toJson();
        expect(json['act_code'], 'bnss');
        expect(json['section_number'], '42');
        expect(json['chapter_number'], 3);

        // Deserialization
        final restored = HistoryItem.fromJson(json);
        expect(restored.actCode, 'bnss');
        expect(restored.sectionNumber, 42);
        expect(restored.chapterNumber, 3);

        // 2. Legacy record without act_code defaults to 'bns'
        final legacyJson = {
          'section_number': 10,
          'heading_en': 'Punishments',
          'last_viewed_at': '2026-11-08T10:00:00Z',
        };
        final legacyRestored = HistoryItem.fromJson(legacyJson);
        expect(legacyRestored.actCode, 'bns');
        expect(legacyRestored.sectionNumber, 10);
        expect(legacyRestored.headingEn, 'Punishments');
      },
    );

    testWidgets(
      'Home dashboard renders multi-law history badges and opens SectionDetailScreen with correct act',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await historyController.initialize();

          await historyController.recordVisit(
            HistoryItem(
              actCode: 'bnss',
              sectionNumber: '1',
              headingEn: 'BNSS Section 1 Heading',
              lastViewedAt: DateTime.now(),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: HomeScreen(
                bookmarkController: bookmarkController,
                historyController: historyController,
                sectionRepository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify BNSS history row
        final recentRow = find.byKey(const Key('recent_bnss_1'));
        expect(recentRow, findsOneWidget);
        expect(
          find.descendant(of: recentRow, matching: find.text('BNSS')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: recentRow, matching: find.text('1')),
          findsOneWidget,
        );
        expect(find.text('BNSS Section 1 Heading'), findsOneWidget);

        // Scroll to row and tap to open SectionDetailScreen
        await tester.ensureVisible(recentRow);
        await tester.pumpAndSettle();
        await tester.tap(recentRow);
        await tester.pumpAndSettle();

        // Should open SectionDetailScreen for BNSS Section 1
        expect(find.byType(SectionDetailScreen), findsOneWidget);
        expect(
          find.text('Bharatiya Nagarik Suraksha Sanhita, 2023'),
          findsOneWidget,
        );
        expect(find.text('SECTION 1'), findsOneWidget);
        expect(find.text('Chapter 1 · PRELIMINARY'), findsOneWidget);
      },
    );
  });
}
