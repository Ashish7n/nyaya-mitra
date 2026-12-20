import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/storage/storage_keys.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/bookmarks/screens/saved_screen.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/shared/widgets/editorial_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Bookmarks (SavedScreen) Widget Tests', () {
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
    late SectionRepository repository;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storageService = LocalStorageService();
      bookmarkController = BookmarkController(storageService: storageService);

      final mockClient = MockClient((request) async {
        final act = request.url.queryParameters['act'] ?? 'bns';
        if (request.url.path == '/sections/42') {
          return utf8Response('''
          {
            "act_code": "$act",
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
        if (request.url.path == '/sections/42/language/en') {
          return utf8Response('''
          {
            "section_number": 42,
            "language": "en",
            "heading": "Acts done by several persons in furtherance of common intention",
            "text": "When a criminal act is done by several persons..."
          }
          ''', 200);
        }
        return Future.value(http.Response('Not Found', 404));
      });

      repository = SectionRepository(
        apiClient: ApiClient(client: mockClient, config: testConfig),
      );
    });

    Widget createTestApp({
      BookmarkController? controller,
      SectionRepository? repo,
      VoidCallback? onBrowsePressed,
    }) {
      return MaterialApp(
        home: SavedScreen(
          bookmarkController: controller ?? bookmarkController,
          sectionRepository: repo ?? repository,
          onBrowsePressed: onBrowsePressed,
        ),
      );
    }

    testWidgets(
      'renders editorial header, count, law label, section number, and English heading only',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 42,
              headingEn: 'Acts done in furtherance of common intention',
              headingTe: 'ఉమ్మడి ఉద్దేశంతో చేసిన చర్యలు',
              bookmarkedAt: DateTime.parse('2026-10-21T10:00:00Z'),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(find.text('Nyaya Mitra'), findsOneWidget);
        expect(find.text('My Bookmarks'), findsOneWidget);
        expect(find.text('Your saved legal provisions'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_count_label')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
        expect(find.text('1 saved'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_card_bns_42')),
            matching: find.text('42'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_card_bns_42')),
            matching: find.text('BNS'),
          ),
          findsOneWidget,
        );
        expect(
          find.text('Acts done in furtherance of common intention'),
          findsOneWidget,
        );
        // Telugu headings & metadata must NOT clutter compact bookmark cards
        expect(find.text('ఉమ్మడి ఉద్దేశంతో చేసిన చర్యలు'), findsNothing);
      },
    );

    testWidgets(
      'groups bookmarks strictly BNS -> BNSS -> BSA and sorts numerically ascending within each group',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          // Intentionally add out of order across acts and section numbers
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bsa',
              sectionNumber: 25,
              headingEn: 'BSA section twenty-five',
              bookmarkedAt: DateTime.parse('2026-10-21T08:00:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 325,
              headingEn: 'Mischief by killing animal',
              bookmarkedAt: DateTime.parse('2026-10-21T09:00:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bnss',
              sectionNumber: 173,
              headingEn: 'BNSS section one hundred seventy-three',
              bookmarkedAt: DateTime.parse('2026-10-21T09:30:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 5,
              headingEn: 'Commutation of sentence',
              bookmarkedAt: DateTime.parse('2026-10-21T10:00:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 15,
              headingEn: 'Act of a Judge when acting judicially',
              bookmarkedAt: DateTime.parse('2026-10-21T10:15:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 103,
              headingEn: 'Punishment for murder',
              bookmarkedAt: DateTime.parse('2026-10-21T10:30:00Z'),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bnss',
              sectionNumber: 5,
              headingEn: 'BNSS saving',
              bookmarkedAt: DateTime.parse('2026-10-21T11:00:00Z'),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('saved_count_label')),
            matching: find.text('7'),
          ),
          findsOneWidget,
        );
        expect(find.text('4 saved'), findsOneWidget);
        expect(find.text('2 saved'), findsOneWidget);
        expect(find.text('1 saved'), findsOneWidget);

        // Mandatory group vertical order: BNS -> BNSS -> BSA
        final bnsGroupTop = tester
            .getTopLeft(find.byKey(const Key('bookmarks_group_bns')))
            .dy;
        final bnssGroupTop = tester
            .getTopLeft(find.byKey(const Key('bookmarks_group_bnss')))
            .dy;
        final bsaGroupTop = tester
            .getTopLeft(find.byKey(const Key('bookmarks_group_bsa')))
            .dy;
        expect(bnsGroupTop, lessThan(bnssGroupTop));
        expect(bnssGroupTop, lessThan(bsaGroupTop));

        // Numeric ascending order inside BNS (5 -> 15 -> 103 -> 325)
        final bns5Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bns_5')))
            .dy;
        final bns15Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bns_15')))
            .dy;
        final bns103Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bns_103')))
            .dy;
        final bns325Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bns_325')))
            .dy;
        expect(bns5Y, lessThan(bns15Y));
        expect(bns15Y, lessThan(bns103Y));
        expect(bns103Y, lessThan(bns325Y));

        // Numeric ascending order inside BNSS (5 -> 173)
        final bnss5Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bnss_5')))
            .dy;
        final bnss173Y = tester
            .getTopLeft(find.byKey(const Key('saved_card_bnss_173')))
            .dy;
        expect(bnss5Y, lessThan(bnss173Y));
      },
    );

    testWidgets(
      'removing the last bookmark from a law group removes its group heading while keeping remaining groups in order',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 42,
              headingEn: 'BNS common intention',
              bookmarkedAt: DateTime.now(),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bnss',
              sectionNumber: 42,
              headingEn: 'BNSS armed forces protection',
              bookmarkedAt: DateTime.now(),
            ),
          );
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bsa',
              sectionNumber: 1,
              headingEn: 'BSA short title',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('bookmarks_group_bns')), findsOneWidget);
        expect(find.byKey(const Key('bookmarks_group_bnss')), findsOneWidget);
        expect(find.byKey(const Key('bookmarks_group_bsa')), findsOneWidget);

        // Remove only BNS Section 42 (wait for 360ms collapse animation)
        await tester.tap(find.byKey(const Key('remove_bookmark_bns_42')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpAndSettle();

        // BNS group disappears automatically; BNSS & BSA stay in exact order
        expect(find.byKey(const Key('bookmarks_group_bns')), findsNothing);
        expect(find.byKey(const Key('bookmarks_group_bnss')), findsOneWidget);
        expect(find.byKey(const Key('bookmarks_group_bsa')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_count_label')),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );

        // Collapsing & re-expanding BNSS group header works smoothly
        await tester.tap(find.byKey(const Key('bookmarks_group_header_bnss')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('saved_card_bnss_42')), findsNothing);
        await tester.tap(find.byKey(const Key('bookmarks_group_header_bnss')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('saved_card_bnss_42')), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'long legal headings render without layout overflow on constrained widths',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 100,
              headingEn:
                  'An extremely long legal section heading describing comprehensive offenses '
                  'against public tranquility, lawful assembly, riots, affrays, and related '
                  'statutory liabilities under the new code with multifaceted statutory criteria.',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('saved_card_bns_100')), findsOneWidget);
      },
    );

    testWidgets(
      'empty bookmark collection displays the EmptyState with Explore Laws action',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
        });

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(find.text('No bookmarks yet!'), findsOneWidget);
        expect(
          find.text('Save a section and it will appear here, grouped by law.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('bookmarks_explore_laws_cta')),
          findsOneWidget,
        );
        expect(find.text('Explore Laws'), findsOneWidget);
        expect(find.byType(EditorialCard), findsNothing);
        expect(find.byKey(const Key('bookmarks_group_bns')), findsNothing);
      },
    );

    testWidgets(
      'Explore Laws button in EmptyState triggers onBrowsePressed callback',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
        });
        bool browsePressed = false;

        await tester.pumpWidget(
          ProviderScope(
            child: createTestApp(onBrowsePressed: () => browsePressed = true),
          ),
        );
        await tester.pumpAndSettle();

        final browseButton = find.text('Explore Laws');
        expect(browseButton, findsOneWidget);
        await tester.tap(browseButton);
        await tester.pump();

        expect(browsePressed, isTrue);
      },
    );

    testWidgets(
      'removing the last bookmark returns the screen to the EmptyState',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 42,
              headingEn: 'Common intention',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('saved_card_bns_42')), findsOneWidget);
        expect(find.text('No bookmarks yet!'), findsNothing);

        final removeButton = find.byKey(const Key('remove_bookmark_bns_42'));
        expect(removeButton, findsOneWidget);
        await tester.tap(removeButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('No bookmarks yet!'), findsOneWidget);
        expect(
          find.byKey(const Key('bookmarks_explore_laws_cta')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('saved_card_bns_42')), findsNothing);
        expect(
          find.text('BNS Section 42 removed from bookmarks'),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'storage failure on removal displays error feedback without success message and preserves state',
      (tester) async {
        final failingStorage = FailingMockStorageService();
        final errorController = BookmarkController(
          storageService: failingStorage,
        );

        await tester.runAsync(() async {
          await errorController.initialize();
        });

        failingStorage.allowNext = true;
        await tester.runAsync(() async {
          await errorController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 42,
              headingEn: 'Common intention',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });
        failingStorage.allowNext = false;

        await tester.pumpWidget(
          ProviderScope(child: createTestApp(controller: errorController)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('saved_card_bns_42')), findsOneWidget);

        await tester.tap(find.byKey(const Key('remove_bookmark_bns_42')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.text('BNS Section 42 removed from bookmarks'),
          findsNothing,
        );
        expect(
          find.textContaining('Failed to remove bookmark'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byKey(const Key('saved_card_bns_42')), findsOneWidget);
        expect(errorController.isBookmarked(42), isTrue);

        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'tapping a BNSS bookmark card opens SectionDetailScreen for BNSS',
      (tester) async {
        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bnss',
              sectionNumber: 42,
              headingEn: 'Protection of armed forces members',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Protection of armed forces members'));
        await tester.pumpAndSettle();

        expect(find.byType(SectionDetailScreen), findsOneWidget);
        expect(
          find.text('Bharatiya Nagarik Suraksha Sanhita, 2023'),
          findsOneWidget,
        );
        expect(find.text('SECTION 42'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('bookmark_action_button')),
            matching: find.byIcon(Icons.bookmark),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'bookmark changes made externally update Bookmarks screen reactively',
      (tester) async {
        await bookmarkController.initialize();

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(ProviderScope(child: createTestApp()));
        await tester.pumpAndSettle();

        expect(find.text('No bookmarks yet!'), findsOneWidget);

        await tester.runAsync(() async {
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 99,
              headingEn: 'External section',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        await tester.pump();

        expect(find.text('No bookmarks yet!'), findsNothing);
        expect(find.byKey(const Key('saved_card_bns_99')), findsOneWidget);
        expect(find.text('External section'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_count_label')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders persisted bookmark metadata without contacting backend',
      (tester) async {
        final offlineClient = MockClient((request) {
          throw Exception('Backend should not be contacted by SavedScreen');
        });
        final offlineRepo = SectionRepository(
          apiClient: ApiClient(client: offlineClient, config: testConfig),
        );

        await tester.runAsync(() async {
          await bookmarkController.initialize();
          await bookmarkController.addBookmark(
            BookmarkedSection(
              actCode: 'bns',
              sectionNumber: 10,
              headingEn: 'Offline Section Heading',
              bookmarkedAt: DateTime.now(),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(child: createTestApp(repo: offlineRepo)),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('saved_card_bns_10')), findsOneWidget);
        expect(find.text('Offline Section Heading'), findsOneWidget);
      },
    );

    testWidgets(
      'legacy persisted bookmarks without act_code safely default to BNS group',
      (tester) async {
        final rawJson = jsonEncode([
          {
            'section_number': 300,
            'heading_en': 'Murder provision',
            'heading_te': 'హత్య నిబంధన',
            'bookmarked_at': '2026-10-21T12:00:00.000Z',
          },
        ]);
        SharedPreferences.setMockInitialValues({
          StorageKeys.bookmarks: rawJson,
        });

        final freshStorage = LocalStorageService();
        final freshController = BookmarkController(
          storageService: freshStorage,
        );

        await tester.runAsync(() async {
          await freshController.initialize();
        });

        await tester.pumpWidget(
          ProviderScope(child: createTestApp(controller: freshController)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('bookmarks_group_bns')), findsOneWidget);
        expect(find.byKey(const Key('saved_card_bns_300')), findsOneWidget);
        expect(find.text('Murder provision'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('saved_count_label')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
      },
    );
  });
}

class FailingMockStorageService extends LocalStorageService {
  bool allowNext = false;

  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<bool> setString(String key, String value) async {
    if (allowNext) {
      return true;
    }
    throw const StorageException('Disk is write-protected');
  }
}
