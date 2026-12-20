import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:nyaya_mitra/features/sections/navigation/section_nav.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Three-Law Integration & Redesign Widget Tests', () {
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
        final act = request.url.queryParameters['act'] ?? 'bns';

        // 1. Chapters list endpoint (/chapters or /chapters/)
        if (path == '/chapters' || path == '/chapters/') {
          if (act == 'bns') {
            return utf8Response('''
            {
              "act": "bns",
              "total": 2,
              "chapters": [
                {
                  "act_code": "bns",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1,
                  "source": "Official Gazette"
                },
                {
                  "act_code": "bns",
                  "chapter_number": 2,
                  "heading_en": "OF PUNISHMENTS",
                  "heading_te": "",
                  "chapter_order": 2,
                  "source": "Official Gazette"
                }
              ]
            }
            ''', 200);
          } else if (act == 'bnss') {
            return utf8Response('''
            {
              "act": "bnss",
              "total": 2,
              "chapters": [
                {
                  "act_code": "bnss",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1,
                  "source": "Official Gazette"
                },
                {
                  "act_code": "bnss",
                  "chapter_number": 2,
                  "heading_en": "CONSTITUTION OF CRIMINAL COURTS",
                  "heading_te": "",
                  "chapter_order": 2,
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
          }
        }

        // 2. Chapter detail endpoints
        if (path == '/chapters/1' && act == 'bns') {
          return utf8Response('''
          {
            "act_code": "bns",
            "chapter_number": 1,
            "heading_en": "PRELIMINARY",
            "heading_te": "",
            "chapter_order": 1,
            "total_sections": 3,
            "sections": [
              {
                "section_number": 1,
                "heading_en": "Short title, calm and commencement",
                "heading_te": "సంక్షిప్త శీర్షిక",
                "translation_status": "translated"
              },
              {
                "section_number": 2,
                "heading_en": "Definitions",
                "heading_te": "నిర్వచనాలు",
                "translation_status": "translated"
              },
              {
                "section_number": 3,
                "heading_en": "General explanations and expressions",
                "heading_te": "సాధారణ వివరణలు",
                "translation_status": "translated"
              }
            ]
          }
          ''', 200);
        }

        if (path == '/chapters/2' && act == 'bns') {
          return utf8Response('''
          {
            "act_code": "bns",
            "chapter_number": 2,
            "heading_en": "OF PUNISHMENTS",
            "heading_te": "",
            "chapter_order": 2,
            "total_sections": 1,
            "sections": [
              {
                "section_number": 4,
                "heading_en": "Punishments",
                "heading_te": "శిక్షలు",
                "translation_status": "translated"
              }
            ]
          }
          ''', 200);
        }

        if (path == '/chapters/1' && act == 'bnss') {
          return utf8Response('''
          {
            "act_code": "bnss",
            "chapter_number": 1,
            "heading_en": "PRELIMINARY",
            "heading_te": "",
            "chapter_order": 1,
            "total_sections": 2,
            "sections": [
              {
                "section_number": 1,
                "heading_en": "Short title, extent and commencement",
                "heading_te": null,
                "translation_status": "not_translated"
              },
              {
                "section_number": 5,
                "heading_en": "Trial of offences under Bharatiya Nyaya Sanhita",
                "heading_te": null,
                "translation_status": "not_translated"
              }
            ]
          }
          ''', 200);
        }

        // 3. Section detail endpoints
        if (path == '/sections/3' && act == 'bns') {
          return utf8Response('''
          {
            "act_code": "bns",
            "section_number": "3",
            "chapter_number": "1",
            "chapter_heading_en": "PRELIMINARY",
            "heading_en": "General explanations and expressions",
            "text_en": "Throughout this Sanhita every definition of an offence...",
            "heading_te": "సాధారణ వివరణలు",
            "text_te": "ఈ సంహిత అంతటా...",
            "translation_status": "translated",
            "source": "Official Gazette - Act No. 45 of 2023",
            "previous_section_number": "2",
            "next_section_number": "4"
          }
          ''', 200);
        }

        if (path == '/sections/3/language/en' && act == 'bns') {
          return utf8Response('''
          {
            "section_number": "3",
            "language": "en",
            "heading": "General explanations and expressions",
            "text": "Throughout this Sanhita every definition of an offence...",
            "translation_status": "source"
          }
          ''', 200);
        }

        if (path == '/sections/3/language/te' && act == 'bns') {
          return utf8Response('''
          {
            "section_number": "3",
            "language": "te",
            "heading": "సాధారణ వివరణలు",
            "text": "ఈ సంహిత అంతటా ప్రతి నేర నిర్వచనం...",
            "translation_status": "translated"
          }
          ''', 200);
        }

        if (path == '/sections/4' && act == 'bns') {
          return utf8Response('''
          {
            "act_code": "bns",
            "section_number": "4",
            "chapter_number": "2",
            "chapter_heading_en": "OF PUNISHMENTS",
            "heading_en": "Punishments",
            "text_en": "The punishments to which offenders are liable under the provisions of this Sanhita are...",
            "heading_te": "శిక్షలు",
            "text_te": "శిక్షల వివరాలు...",
            "translation_status": "translated",
            "source": "Official Gazette - Act No. 45 of 2023",
            "previous_section_number": "3",
            "next_section_number": "5"
          }
          ''', 200);
        }

        if (path == '/sections/4/language/en' && act == 'bns') {
          return utf8Response('''
          {
            "section_number": "4",
            "language": "en",
            "heading": "Punishments",
            "text": "The punishments to which offenders are liable under the provisions of this Sanhita are...",
            "translation_status": "source"
          }
          ''', 200);
        }

        if (path == '/sections/358' && act == 'bns') {
          return utf8Response('''
          {
            "act_code": "bns",
            "section_number": "358",
            "chapter_number": "20",
            "chapter_heading_en": "REPEAL AND SAVINGS",
            "heading_en": "Repeal and savings",
            "text_en": "The Indian Penal Code is hereby repealed.",
            "heading_te": "రద్దు మరియు రక్షణలు",
            "text_te": "భారతీయ శిక్షాస్మృతి రద్దు చేయబడినది.",
            "translation_status": "translated",
            "source": "Official Gazette - Act No. 45 of 2023",
            "previous_section_number": "357",
            "next_section_number": null
          }
          ''', 200);
        }

        if (path == '/sections/358/language/en' && act == 'bns') {
          return utf8Response('''
          {
            "section_number": "358",
            "language": "en",
            "heading": "Repeal and savings",
            "text": "The Indian Penal Code is hereby repealed.",
            "translation_status": "source"
          }
          ''', 200);
        }

        if (path == '/sections/5' && act == 'bnss') {
          return utf8Response('''
          {
            "act_code": "bnss",
            "section_number": "5",
            "chapter_number": "1",
            "chapter_heading_en": "PRELIMINARY",
            "heading_en": "Trial of offences under Bharatiya Nyaya Sanhita",
            "text_en": "All offences under the Bharatiya Nyaya Sanhita shall be investigated...",
            "heading_te": null,
            "text_te": null,
            "translation_status": "not_translated",
            "source": "Official Gazette - Act No. 46 of 2023",
            "previous_section_number": "4",
            "next_section_number": "6"
          }
          ''', 200);
        }

        if (path == '/sections/5/language/en' && act == 'bnss') {
          return utf8Response('''
          {
            "section_number": "5",
            "language": "en",
            "heading": "Trial of offences under Bharatiya Nyaya Sanhita",
            "text": "All offences under the Bharatiya Nyaya Sanhita shall be investigated...",
            "translation_status": "source"
          }
          ''', 200);
        }

        if (path == '/sections/5/language/te' && act == 'bnss') {
          return utf8Response('''
          {
            "section_number": "5",
            "language": "te",
            "heading": null,
            "text": null,
            "translation_status": "not_translated"
          }
          ''', 200);
        }

        if (path == '/sections/6' && act == 'bnss') {
          return utf8Response('''
          {
            "act_code": "bnss",
            "section_number": "6",
            "chapter_number": "2",
            "chapter_heading_en": "CONSTITUTION OF CRIMINAL COURTS",
            "heading_en": "Classes of Criminal Courts",
            "text_en": "Besides the High Courts and the Courts constituted under any law...",
            "heading_te": null,
            "text_te": null,
            "translation_status": "not_translated",
            "source": "Official Gazette - Act No. 46 of 2023",
            "previous_section_number": "5",
            "next_section_number": "7"
          }
          ''', 200);
        }

        if (path == '/sections/6/language/en' && act == 'bnss') {
          return utf8Response('''
          {
            "section_number": "6",
            "language": "en",
            "heading": "Classes of Criminal Courts",
            "text": "Besides the High Courts and the Courts constituted under any law...",
            "translation_status": "source"
          }
          ''', 200);
        }

        if (path == '/sections/170' && act == 'bsa') {
          return utf8Response('''
          {
            "act_code": "bsa",
            "section_number": "170",
            "chapter_number": "12",
            "chapter_heading_en": "REPEAL AND SAVINGS",
            "heading_en": "Repeal and savings",
            "text_en": "The Indian Evidence Act, 1872 is hereby repealed.",
            "heading_te": null,
            "text_te": null,
            "translation_status": "not_translated",
            "source": "Official Gazette - Act No. 47 of 2023",
            "previous_section_number": "169",
            "next_section_number": null
          }
          ''', 200);
        }

        if (path == '/sections/170/language/en' && act == 'bsa') {
          return utf8Response('''
          {
            "section_number": "170",
            "language": "en",
            "heading": "Repeal and savings",
            "text": "The Indian Evidence Act, 1872 is hereby repealed.",
            "translation_status": "source"
          }
          ''', 200);
        }

        // 4. Search in ExploreLawsScreen
        if (path == '/sections' &&
            request.url.queryParameters['search'] != null) {
          final query = request.url.queryParameters['search']!;
          return utf8Response('''
          {
            "total": 1,
            "page": 1,
            "page_size": 50,
            "total_pages": 1,
            "sections": [
              {
                "act_code": "$act",
                "section_number": "1",
                "heading_en": "Matched section for $query in $act",
                "text_en": "Matched statutory text...",
                "heading_te": null,
                "text_te": null,
                "translation_status": "not_translated"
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
      'HomeScreen renders Nyaya Mitra branding and all three law cards',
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

        // Brand Identity / Home Header
        expect(find.text('Home'), findsOneWidget);
        expect(
          find.text('Indian criminal law, clearly explained.'),
          findsOneWidget,
        );

        // Three Law Cards
        expect(find.byKey(const Key('home_law_card_bns')), findsOneWidget);
        expect(find.byKey(const Key('home_law_card_bnss')), findsOneWidget);
        expect(find.byKey(const Key('home_law_card_bsa')), findsOneWidget);

        expect(find.text('Bharatiya Nyaya Sanhita, 2023'), findsOneWidget);
        expect(find.text('Replaces Indian Penal Code, 1860'), findsOneWidget);
        expect(find.text('20 chapters · 358 sections'), findsOneWidget);

        expect(
          find.text('Bharatiya Nagarik Suraksha Sanhita, 2023'),
          findsOneWidget,
        );
        expect(
          find.text('Replaces Code of Criminal Procedure, 1973'),
          findsOneWidget,
        );
        expect(find.text('39 chapters · 531 sections'), findsOneWidget);

        expect(find.text('Bharatiya Sakshya Adhiniyam, 2023'), findsOneWidget);
        expect(find.text('Replaces Indian Evidence Act, 1872'), findsOneWidget);
        expect(find.text('12 chapters · 170 sections'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping BNSS card on Home navigates to ExploreLawsScreen with BNSS selected',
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

        // Ensure BNSS card is visible in scrollview then tap it
        await tester.ensureVisible(find.byKey(const Key('home_law_card_bnss')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_law_card_bnss')));
        await tester.pumpAndSettle();

        // Now on ExploreLawsScreen with BNSS selected
        expect(find.byType(ExploreLawsScreen), findsOneWidget);
        expect(find.byKey(const Key('law_banner_bnss')), findsOneWidget);
        expect(find.text('Code of Criminal Procedure, 1973'), findsOneWidget);
        expect(
          find.text('Search sections, provisions or topics...'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('chapter_number_badge_1')), findsOneWidget);
        expect(find.text('PRELIMINARY'), findsOneWidget);
        expect(find.byKey(const Key('chapter_number_badge_2')), findsOneWidget);
        expect(find.text('CONSTITUTION OF CRIMINAL COURTS'), findsOneWidget);
      },
    );

    testWidgets(
      'ExploreLawsScreen allows switching tabs between BNS, BNSS, and BSA',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: ExploreLawsScreen(
                initialAct: 'bns',
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // BNS selected
        expect(
          find.text('Search sections, provisions or topics...'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('law_banner_bns')), findsOneWidget);
        expect(find.text('PRELIMINARY'), findsOneWidget);
        expect(find.text('OF PUNISHMENTS'), findsOneWidget);

        // Switch to BSA tab
        await tester.tap(find.byKey(const Key('explore_tab_bsa')));
        await tester.pumpAndSettle();

        expect(
          find.text('Search sections, provisions or topics...'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('law_banner_bsa')), findsOneWidget);
        expect(find.text('Indian Evidence Act, 1872'), findsOneWidget);
        expect(find.text('12'), findsOneWidget);
        expect(find.text('Chapters'), findsOneWidget);
        expect(find.text('170'), findsOneWidget);
        expect(find.text('Sections'), findsOneWidget);
      },
    );

    testWidgets(
      'ExploreLawsScreen accordion expands one chapter and collapses previous',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: ExploreLawsScreen(
                initialAct: 'bns',
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially sections are not visible
        expect(find.text('General explanations and expressions'), findsNothing);

        // Tap Chapter 1
        await tester.ensureVisible(find.byKey(const Key('chapter_card_1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chapter_card_1')));
        await tester.pumpAndSettle();

        // Sections in Chapter 1 now visible
        expect(
          find.text('General explanations and expressions'),
          findsOneWidget,
        );
        expect(find.text('Short title, calm and commencement'), findsOneWidget);

        // Ensure Chapter 2 is visible in scrollview then tap it
        await tester.ensureVisible(find.byKey(const Key('chapter_card_2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chapter_card_2')));
        await tester.pumpAndSettle();

        // Chapter 2 sections visible, Chapter 1 collapsed
        expect(find.text('Punishments'), findsOneWidget);
        expect(find.text('General explanations and expressions'), findsNothing);
      },
    );

    testWidgets(
      'SectionDetailScreen displays breadcrumb and navigates across chapter boundary',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                act: 'bns',
                sectionNumber: '3',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Chapter info includes Act title and Chapter 1
        expect(find.text('Bharatiya Nyaya Sanhita, 2023'), findsOneWidget);
        expect(find.text('Chapter 1 · PRELIMINARY'), findsOneWidget);
        expect(find.text('General explanations and expressions'), findsWidgets);

        // Tap Next button (crosses boundary into Chapter 2, Section 4)
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();

        // Now at Section 4
        expect(find.text('Chapter 2 · OF PUNISHMENTS'), findsOneWidget);
        expect(find.text('Punishments'), findsWidgets);
      },
    );

    testWidgets(
      'SectionDetailScreen disables Next at terminal section (BNS 358, BSA 170)',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                act: 'bns',
                sectionNumber: '358',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Next button is disabled
        final bnsNav = tester.widget<SectionNavButtons>(
          find.byKey(const Key('section_nav_buttons')),
        );
        expect(bnsNav.tones.next, NavTone.disabled);
        expect(bnsNav.onNext, isNull);

        // Open BSA terminal section (170)
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                act: 'bsa',
                sectionNumber: '170',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final bsaNav = tester.widget<SectionNavButtons>(
          find.byKey(const Key('section_nav_buttons')),
        );
        expect(bsaNav.tones.next, NavTone.disabled);
        expect(bsaNav.onNext, isNull);
      },
    );

    testWidgets(
      'BNSS SectionDetailScreen crosses chapter boundary from Section 5 to 6',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                act: 'bnss',
                sectionNumber: '5',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chapter 1 · PRELIMINARY'), findsOneWidget);
        expect(
          find.text('Trial of offences under Bharatiya Nyaya Sanhita'),
          findsWidgets,
        );

        // Tap Next button -> crosses from Chapter 1 to Chapter 2
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();

        expect(
          find.text('Chapter 2 · CONSTITUTION OF CRIMINAL COURTS'),
          findsOneWidget,
        );
        expect(find.text('Classes of Criminal Courts'), findsWidgets);
      },
    );

    testWidgets(
      'BNS Telugu toggle displays translated text while BNSS shows untranslated notice',
      (tester) async {
        // 1. BNS translated provision
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                key: const Key('bns_detail_screen'),
                act: 'bns',
                sectionNumber: '3',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Telugu segment in language switcher
        await tester.tap(find.byKey(const Key('language_pill_te')));
        await tester.pumpAndSettle();

        expect(find.text('సాధారణ వివరణలు'), findsOneWidget);

        // 2. BNSS English-only provision omits Telugu pill cleanly
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                key: const Key('bnss_detail_screen'),
                act: 'bnss',
                sectionNumber: '5',
                repository: repository,
                bookmarkController: bookmarkController,
                historyController: historyController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('language_pill_te')), findsNothing);
        expect(
          find.text('Trial of offences under Bharatiya Nyaya Sanhita'),
          findsWidgets,
        );
      },
    );
  });
}
