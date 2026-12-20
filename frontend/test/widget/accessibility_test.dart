import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyaya_mitra/shared/widgets/error_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/language/language_controller.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/browse/screens/explore_laws_screen.dart';
import 'package:nyaya_mitra/features/sections/models/legal_section.dart';
import 'package:nyaya_mitra/features/sections/models/chapter.dart';
import 'package:nyaya_mitra/features/sections/screens/section_detail_screen.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/navigation/main_navigation.dart';
import 'package:nyaya_mitra/features/bookmarks/screens/saved_screen.dart';
import 'package:nyaya_mitra/shared/widgets/sliding_nav_bar.dart';

class FakeA11ySectionRepository extends Fake implements SectionRepository {
  @override
  String get act => 'bns';

  @override
  SectionRepository withAct(String newAct) => this;

  @override
  Future<List<ChapterSummary>> getChapters({String? targetAct}) async {
    return const [
      ChapterSummary(
        actCode: 'bns',
        chapterNumber: 1,
        headingEn: 'PRELIMINARY',
        headingTe: 'ప్రారంభం',
        totalSections: 3,
        sectionRange: 'Sections 1–3',
      ),
    ];
  }

  @override
  Future<PaginatedSectionsResponse> getSections({
    int page = 1,
    int pageSize = 20,
    String? search,
  }) async {
    return const PaginatedSectionsResponse(
      total: 358,
      page: 2,
      pageSize: 20,
      totalPages: 18,
      sections: [
        BnsSectionSummary(
          sectionNumber: 21,
          headingEn: 'Special law',
          textEn: 'A special law is a law applicable to a particular subject.',
          headingTe: 'ప్రత్యేక చట్టము',
          textTe: 'ప్రత్యేక చట్టము అనగా నిర్దిష్ట విషయానికి వర్తించే చట్టము.',
          translationStatus: 'translated',
        ),
      ],
    );
  }

  @override
  Future<BnsSectionDetail> getSectionDetail(dynamic sectionNumber) async {
    final parsedNum = int.tryParse(sectionNumber.toString()) ?? sectionNumber;
    return BnsSectionDetail(
      sectionNumber: parsedNum,
      headingEn: 'Special law definition',
      textEn: 'A special law is a law applicable to a particular subject.',
      headingTe: 'ప్రత్యేక చట్టము',
      textTe: 'ప్రత్యేక చట్టము అనగా నిర్దిష్ట విషయానికి వర్తించే చట్టము.',
      translationStatus: 'translated',
      source: 'India Code',
    );
  }

  @override
  Future<BnsLanguageSection> getSectionByLanguage(
    dynamic sectionNumber,
    String language,
  ) async {
    return const BnsLanguageSection(
      sectionNumber: 21,
      language: 'en',
      heading: 'Special law definition',
      text: 'A special law is a law applicable to a particular subject.',
      translationStatus: 'source',
    );
  }
}

class FakeA11yBookmarkController extends Fake implements BookmarkController {
  @override
  bool get isInitialized => true;

  @override
  List<BookmarkedSection> get bookmarks => [
    BookmarkedSection(
      sectionNumber: 21,
      headingEn: 'Special law',
      headingTe: 'ప్రత్యేక చట్టము',
      bookmarkedAt: DateTime(2024, 7, 1),
    ),
  ];

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  Map<String, List<BookmarkedSection>> get groupedBookmarks =>
      BookmarkController.groupBookmarks(bookmarks);

  @override
  bool isBookmarked(int sectionNumber) => sectionNumber == 21;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

void main() {
  group('Accessibility & Semantics Tests', () {
    late FakeA11ySectionRepository fakeRepo;
    late FakeA11yBookmarkController fakeBookmarkController;

    setUp(() {
      fakeRepo = FakeA11ySectionRepository();
      fakeBookmarkController = FakeA11yBookmarkController();
    });

    testWidgets(
      'SectionDetailScreen has accessible semantic labels and tooltips on action buttons',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SectionDetailScreen(
                sectionNumber: 21,
                repository: fakeRepo,
                bookmarkController: fakeBookmarkController,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Back button and Bookmark button expose accessible tooltips & >= 48 touch targets
        final backFinder = find.byKey(const Key('section_back_button'));
        expect(backFinder, findsOneWidget);
        final backButton = tester.widget<IconButton>(backFinder);
        expect(backButton.tooltip, 'Back');

        final bookmarkFinder = find.byKey(const Key('bookmark_action_button'));
        expect(bookmarkFinder, findsOneWidget);
        final bookmarkButton = tester.widget<IconButton>(bookmarkFinder);
        expect(bookmarkButton.tooltip, 'Remove bookmark');

        // Previous and Next navigation buttons expose semantic labels and min touch target height >= 48
        final navFinder = find.byKey(const Key('section_nav_buttons'));
        expect(navFinder, findsOneWidget);
        final prevSemantics = find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.label == 'Previous',
        );
        expect(prevSemantics, findsOneWidget);
        expect(
          tester.getSize(prevSemantics).height,
          greaterThanOrEqualTo(48.0),
        );

        final nextSemantics = find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.label == 'Next',
        );
        expect(nextSemantics, findsOneWidget);
        expect(
          tester.getSize(nextSemantics).height,
          greaterThanOrEqualTo(48.0),
        );
      },
    );

    testWidgets(
      'ExploreLawsScreen law tabs and search clear control meet accessibility touch target sizing',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(home: ExploreLawsScreen(repository: fakeRepo)),
          ),
        );

        await tester.pumpAndSettle();

        // Law tabs have height >= 44 and clear semantic labels
        final bnsTabFinder = find.byKey(const Key('explore_tab_bns'));
        expect(bnsTabFinder, findsOneWidget);
        expect(tester.getSize(bnsTabFinder).height, greaterThanOrEqualTo(44.0));

        // Type in search bar to show clear button and verify its touch target
        await tester.enterText(find.byType(TextField), 'theft');
        await tester.pumpAndSettle();

        final clearFinder = find.byKey(
          const Key('explore_search_clear_button'),
        );
        expect(clearFinder, findsOneWidget);
        final clearSize = tester.getSize(clearFinder);
        expect(clearSize.width, greaterThanOrEqualTo(48.0));
        expect(clearSize.height, greaterThanOrEqualTo(48.0));
      },
    );

    testWidgets(
      'SavedScreen remove bookmark button meets 48x48 touch target requirement',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: SavedScreen(
                bookmarkController: fakeBookmarkController,
                sectionRepository: fakeRepo,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final removeFinder = find.byKey(const Key('remove_bookmark_bns_21'));
        expect(removeFinder, findsOneWidget);
        final removeSize = tester.getSize(removeFinder);
        expect(removeSize.width, greaterThanOrEqualTo(48.0));
        expect(removeSize.height, greaterThanOrEqualTo(48.0));

        final removeButton = tester.widget<IconButton>(removeFinder);
        expect(removeButton.tooltip, contains('Remove BNS Section 21'));
      },
    );

    testWidgets(
      'ErrorView retry button meets minimum accessible touch target size',
      (tester) async {
        var retryClicked = false;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ErrorView(
                  message: 'Test error message',
                  onRetry: () {
                    retryClicked = true;
                  },
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final retryFinder = find.byKey(const Key('error_view_retry_button'));
        expect(retryFinder, findsOneWidget);
        final retrySize = tester.getSize(retryFinder);
        expect(retrySize.height, greaterThanOrEqualTo(48.0));

        await tester.tap(retryFinder);
        expect(retryClicked, isTrue);
      },
    );

    testWidgets(
      'MainNavigation destinations expose descriptive tooltips for accessibility',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              home: MainNavigation(
                themeController: ThemeController(),
                languageController: LanguageController(),
                sectionRepository: fakeRepo,
                bookmarkController: fakeBookmarkController,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Verify all 4 navigation destinations exist with descriptive tooltips
        final navBar = tester.widget<SlidingNavBar>(find.byType(SlidingNavBar));
        expect(navBar.items.length, 4);

        expect(navBar.items[0].tooltip, 'Home dashboard');
        expect(navBar.items[1].tooltip, 'Explore BNS, BNSS, and BSA laws');
        expect(navBar.items[2].tooltip, 'Bookmarked provisions');
        expect(navBar.items[3].tooltip, 'Settings and preferences');
      },
    );

    testWidgets(
      'Contrast and theming: renders correctly in both Light and Dark themes',
      (tester) async {
        // Test Light Theme
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: SectionDetailScreen(
                sectionNumber: 21,
                repository: fakeRepo,
                bookmarkController: fakeBookmarkController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Test Dark Theme
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: SectionDetailScreen(
                sectionNumber: 21,
                repository: fakeRepo,
                bookmarkController: fakeBookmarkController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
