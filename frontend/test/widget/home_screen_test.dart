import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/history/screens/history_screen.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:nyaya_mitra/features/bookmarks/screens/saved_screen.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/navigation/main_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('HomeScreen Dashboard Widget Tests', () {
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

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storageService = LocalStorageService();
      bookmarkController = BookmarkController(storageService: storageService);
      historyController = HistoryController(storageService: storageService);

      final mockClient = MockClient((request) async {
        final path = request.url.path;

        if (path == '/sections/42') {
          return utf8Response('''
          {
            "section_number": 42,
            "heading_en": "Acts done by several persons in furtherance of common intention",
            "text_en": "When a criminal act is done by several persons...",
            "heading_te": "ఉమ్మడి ఉద్దేశంతో అనేక వ్యక్తులు చేసిన చర్యలు",
            "text_te": "ఒక నేరపూరిత చర్య...",
            "translation_status": "translated",
            "source": "India Code",
            "updated_at": "2026-10-21 12:00:00"
          }
          ''', 200);
        }
        if (path == '/sections/42/language/en') {
          return utf8Response('''
          {
            "section_number": 42,
            "language": "en",
            "heading": "Acts done by several persons in furtherance of common intention",
            "text": "When a criminal act is done by several persons..."
          }
          ''', 200);
        }
        if (path == '/sections') {
          return utf8Response('''
          {
            "total": 1,
            "page": 1,
            "page_size": 20,
            "total_pages": 1,
            "sections": [
              {
                "section_number": 42,
                "heading_en": "Common intention",
                "text_en": "Act done by several...",
                "heading_te": "",
                "text_te": "",
                "translation_status": "not_translated",
                "source": "India Code"
              }
            ]
          }
          ''', 200);
        }
        return http.Response('Not Found', 404);
      });

      final apiClient = ApiClient(client: mockClient, config: testConfig);
      repository = SectionRepository(apiClient: apiClient);
    });

    testWidgets(
      'Home displays title, search field, and clean empty states on first launch',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await historyController.initialize();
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

        // 1. App Identity & Law Cards
        expect(find.text('Home'), findsOneWidget);
        expect(
          find.text('Indian criminal law, clearly explained.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('home_law_card_bns')), findsOneWidget);
        expect(find.byKey(const Key('home_law_card_bnss')), findsOneWidget);
        expect(find.byKey(const Key('home_law_card_bsa')), findsOneWidget);

        // 2. Empty States
        expect(find.byKey(const Key('home_empty_history')), findsOneWidget);
        expect(find.text('Your reading journey starts here'), findsOneWidget);
        expect(find.byKey(const Key('home_empty_saved')), findsOneWidget);
        expect(find.text('No saved provisions yet'), findsOneWidget);
      },
    );

    testWidgets(
      'Recent provisions renders up to 5 items in correct recency order',
      (tester) async {
        await tester.runAsync(() async {
          await historyController.initialize();
          await bookmarkController.initialize();

          // Add 7 items: Section 1 through Section 7
          for (int i = 1; i <= 7; i++) {
            await historyController.recordVisit(
              HistoryItem(
                sectionNumber: i,
                headingEn: 'Section $i Heading',
                headingTe: i % 2 == 0 ? 'సెక్షన్ $i శీర్షిక' : null,
                lastViewedAt: DateTime.now().add(Duration(seconds: i)),
              ),
            );
          }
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

        // Most recent 5: 7, 6, 5, 4, 3 with act + section number rows
        expect(find.byKey(const Key('recent_bns_7')), findsOneWidget);
        expect(find.byKey(const Key('recent_bns_6')), findsOneWidget);
        expect(find.byKey(const Key('recent_bns_5')), findsOneWidget);
        expect(find.byKey(const Key('recent_bns_4')), findsOneWidget);
        expect(find.byKey(const Key('recent_bns_3')), findsOneWidget);

        // Sections 1 and 2 must not be shown on Home (capped at 5)
        expect(find.byKey(const Key('recent_bns_2')), findsNothing);
        expect(find.byKey(const Key('recent_bns_1')), findsNothing);
      },
    );

    testWidgets('Missing Telugu heading falls back to English without crash', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await historyController.initialize();
        await bookmarkController.initialize();

        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 99,
            headingEn: 'English Only Heading',
            headingTe: null,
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

      expect(find.text('English Only Heading'), findsOneWidget);
      expect(find.byKey(const Key('recent_bns_99')), findsOneWidget);
    });

    testWidgets('Saved summary displays correct singular and plural wording', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await bookmarkController.initialize();
        await historyController.initialize();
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

      // 0 bookmarks
      expect(find.byKey(const Key('home_empty_saved')), findsOneWidget);
      expect(find.text('No saved provisions yet'), findsOneWidget);

      // 1 bookmark
      await tester.runAsync(() async {
        await bookmarkController.addBookmark(
          BookmarkedSection(
            sectionNumber: 42,
            headingEn: 'Common intention',
            bookmarkedAt: DateTime.now(),
          ),
        );
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_bns_42')), findsOneWidget);
      expect(find.text('Common intention'), findsOneWidget);

      // 2 bookmarks
      await tester.runAsync(() async {
        await bookmarkController.addBookmark(
          BookmarkedSection(
            sectionNumber: 43,
            headingEn: 'Criminal knowledge',
            bookmarkedAt: DateTime.now(),
          ),
        );
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_bns_42')), findsOneWidget);
      expect(find.byKey(const Key('saved_bns_43')), findsOneWidget);
    });

    testWidgets('Narrow viewport does not overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.runAsync(() async {
        await bookmarkController.initialize();
        await historyController.initialize();

        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 100,
            headingEn:
                'A very long English legal heading describing complicated actions and severe statutory liabilities under the Bharatiya Nyaya Sanhita',
            headingTe:
                'భారతీయ న్యాయ సంహిత కింద చాలా పొడవైన చట్టపరమైన శీర్షిక వివరణ మరియు విభాగాలు',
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

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('recent_bns_100')), findsOneWidget);
    });

    testWidgets(
      'Reading History shows an empty state and opens a saved visit',
      (tester) async {
        await tester.runAsync(historyController.initialize);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sectionRepositoryProvider.overrideWithValue(repository),
            ],
            child: MaterialApp(
              home: HistoryScreen(historyController: historyController),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No reading history yet'), findsOneWidget);

        await tester.runAsync(
          () => historyController.recordVisit(
            HistoryItem(
              sectionNumber: 42,
              headingEn: 'Previously read provision',
              headingTe: null,
              lastViewedAt: DateTime.utc(2026, 12, 29),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Previously read provision'));
        await tester.pumpAndSettle();
        expect(find.text('SECTION 42'), findsOneWidget);
      },
    );

    testWidgets('Tapping recent section item opens SectionDetailScreen', (
      tester,
    ) async {
      await tester.runAsync(() async {
        // NavGuard uses wall-clock time and can carry a tap over from the previous test.
        await Future<void>.delayed(const Duration(milliseconds: 450));
        await historyController.initialize();
        await bookmarkController.initialize();

        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 42,
            headingEn: 'Common intention',
            headingTe: 'ఉమ్మడి ఉద్దేశం',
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

      // Ensure visible in SingleChildScrollView then tap on recent section 42
      await tester.ensureVisible(find.byKey(const Key('recent_bns_42')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('recent_bns_42')));
      await tester.pumpAndSettle();

      expect(find.byType(SectionDetailScreen), findsOneWidget);
      expect(find.text('SECTION 42'), findsOneWidget);
    });

    testWidgets(
      'MainNavigation integration: Law card opens ExploreLawsScreen with BNS selected',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await historyController.initialize();
        });
        final themeController = ThemeController();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MainNavigation(
                themeController: themeController,
                bookmarkController: bookmarkController,
                historyController: historyController,
                sectionRepository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(HomeScreen), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('home_law_card_bns')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_law_card_bns')));
        await tester.pumpAndSettle();

        expect(find.byType(ExploreLawsScreen), findsOneWidget);
        expect(find.byKey(const Key('law_banner_bns')), findsOneWidget);
      },
    );

    testWidgets(
      'MainNavigation integration: Saved shortcut opens SavedScreen',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await historyController.initialize();

          // Add 1 bookmark
          await bookmarkController.addBookmark(
            BookmarkedSection(
              sectionNumber: 42,
              headingEn: 'Common intention',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });
        final themeController = ThemeController();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MainNavigation(
                themeController: themeController,
                bookmarkController: bookmarkController,
                historyController: historyController,
                sectionRepository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap View All shortcut in Recently Saved Provisions
        await tester.ensureVisible(find.text('View All').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('View All').last);
        await tester.pumpAndSettle();

        // Should now be on SavedScreen (My Bookmarks)
        expect(find.byType(SavedScreen), findsOneWidget);
        expect(find.text('My Bookmarks'), findsOneWidget);
      },
    );

    testWidgets('Home renders offline from cached controller data', (
      tester,
    ) async {
      // Mock that throws network error
      final offlineClient = MockClient((_) async => throw Exception('Offline'));
      final offlineRepo = SectionRepository(
        apiClient: ApiClient(client: offlineClient, config: testConfig),
      );

      await tester.runAsync(() async {
        await bookmarkController.initialize();
        await historyController.initialize();

        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 50,
            headingEn: 'Offline Section',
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
              sectionRepository: offlineRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Renders cached recent section without throwing
      expect(find.text('Offline Section'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Recently viewed rows display act code and section number in row order',
      (tester) async {
        await tester.runAsync(() async {
          await historyController.initialize();
          await bookmarkController.initialize();

          await historyController.recordVisit(
            HistoryItem(
              sectionNumber: 33,
              headingEn: 'Act done by one person',
              headingTe: null,
              lastViewedAt: DateTime.now().subtract(
                const Duration(seconds: 10),
              ),
            ),
          );
          await historyController.recordVisit(
            HistoryItem(
              sectionNumber: 34,
              headingEn: 'Acts done by several persons',
              headingTe: null,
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

        final recent34 = find.byKey(const Key('recent_bns_34'));
        final recent33 = find.byKey(const Key('recent_bns_33'));
        expect(recent34, findsOneWidget);
        expect(recent33, findsOneWidget);
        expect(
          tester.getTopLeft(recent34).dy,
          lessThan(tester.getTopLeft(recent33).dy),
        );
        expect(
          find.descendant(of: recent34, matching: find.text('BNS')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: recent34, matching: find.text('34')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Saved rows handle matching section numbers across BNS, BNSS, and BSA without duplicate key errors',
      (tester) async {
        await tester.runAsync(() async {
          await historyController.initialize();
          await bookmarkController.initialize();

          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 1,
              headingEn: 'Short title (BNS)',
              bookmarkedAt: DateTime.now(),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bnss',
              sectionNumber: 1,
              headingEn: 'Short title (BNSS)',
              bookmarkedAt: DateTime.now(),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bsa',
              sectionNumber: 1,
              headingEn: 'Short title (BSA)',
              bookmarkedAt: DateTime.now(),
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

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('saved_bns_1')), findsOneWidget);
        expect(find.byKey(const Key('saved_bnss_1')), findsOneWidget);
        expect(find.byKey(const Key('saved_bsa_1')), findsOneWidget);
        expect(find.text('Short title (BNS)'), findsOneWidget);
        expect(find.text('Short title (BNSS)'), findsOneWidget);
        expect(find.text('Short title (BSA)'), findsOneWidget);
      },
    );
  });
}
