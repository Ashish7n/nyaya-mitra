import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/network/api_exceptions.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/features/sections/models/chapter.dart';
import 'package:nyaya_mitra/features/sections/models/legal_section.dart';
import 'package:nyaya_mitra/features/sections/providers/legal_providers.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/navigation/main_navigation.dart';
import 'package:nyaya_mitra/navigation/navigation_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingApiClient extends ApiClient {
  int requestCount = 0;

  @override
  Future<T> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) async {
    requestCount++;
    throw const NetworkException('offline');
  }
}

class _FakeSectionRepository extends SectionRepository {
  int chaptersCalls = 0;
  int searchCalls = 0;
  bool shouldFail = false;

  _FakeSectionRepository() : super.offlineOnly();

  @override
  Future<List<ChapterSummary>> getChapters({String? targetAct}) async {
    chaptersCalls++;
    if (shouldFail) throw const NetworkException('network down');
    final act = (targetAct ?? 'bns').toLowerCase();
    return [
      ChapterSummary(
        actCode: act,
        chapterNumber: 'I',
        headingEn: '$act Chapter I',
        totalSections: 5,
        sectionRange: '1-5',
      ),
    ];
  }

  @override
  Future<ChapterDetail> getChapterDetail(
    dynamic chapterNumber, {
    String? targetAct,
  }) async {
    final act = (targetAct ?? 'bns').toLowerCase();
    return ChapterDetail(
      actCode: act,
      chapterNumber: chapterNumber.toString(),
      headingEn: 'Chapter $chapterNumber',
      totalSections: 1,
      sectionRange: '1-1',
      sections: const [],
    );
  }

  @override
  SectionRepository withAct(String newAct) => this;

  @override
  Future<PaginatedSectionsResponse> searchRankedSections({
    int page = 1,
    int pageSize = 100,
    required String search,
  }) async {
    searchCalls++;
    return PaginatedSectionsResponse(
      sections: [
        BnsSectionSummary(
          sectionNumber: 103,
          headingEn: 'Result for $search',
          textEn: 'Provision text for $search',
          headingTe: '',
          textTe: '',
          translationStatus: 'en_only',
          actCode: 'bns',
        ),
      ],
      total: 1,
      page: page,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

  @override
  Future<BnsSectionDetail> getSectionDetail(dynamic sectionNumber) async {
    return BnsSectionDetail(
      sectionNumber: sectionNumber,
      headingEn: 'Section $sectionNumber',
      textEn: 'Provision text for $sectionNumber',
      headingTe: '',
      textTe: '',
      translationStatus: 'en_only',
      source: 'test.pdf',
      actCode: 'bns',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('sectionRepositoryProvider offline fallback', () {
    test('falls back to OfflineLegalDataSource on NetworkException', () async {
      final failingClient = _FailingApiClient();
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(failingClient)],
      );
      addTearDown(container.dispose);

      final chapters = await container.read(chaptersProvider('bns').future);
      expect(failingClient.requestCount, 1);
      expect(chapters, isNotEmpty);

      final bnssChapters = await container.read(
        chaptersProvider('bnss').future,
      );
      expect(bnssChapters, isNotEmpty);

      final bsaChapters = await container.read(chaptersProvider('bsa').future);
      expect(bsaChapters, isNotEmpty);

      // Reuses singleton instance
      expect(
        identical(
          container.read(offlineLegalDataSourceProvider),
          OfflineLegalDataSource.instance,
        ),
        isTrue,
      );
    });
  });

  group('legal providers', () {
    test(
      'caches chapters, supports invalidation, and skips empty search',
      () async {
        final fakeRepo = _FakeSectionRepository();
        final container = ProviderContainer(
          overrides: [sectionRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        final first = await container.read(chaptersProvider('bns').future);
        final second = await container.read(chaptersProvider('bns').future);
        expect(first.first.headingEn, 'bns Chapter I');
        expect(identical(first, second), isTrue);
        expect(fakeRepo.chaptersCalls, 1);

        container.invalidate(chaptersProvider('bns'));
        await container.read(chaptersProvider('bns').future);
        expect(fakeRepo.chaptersCalls, 2);

        final empty = await container.read(
          legalSearchProvider((
            actCode: 'bns',
            query: '   ',
            page: 1,
            pageSize: 20,
          )).future,
        );
        expect(empty.sections, isEmpty);
        expect(fakeRepo.searchCalls, 0);

        final hit = await container.read(
          legalSearchProvider((
            actCode: 'bns',
            query: 'murder',
            page: 1,
            pageSize: 20,
          )).future,
        );
        expect(hit.sections.single.headingEn, 'Result for murder');
        expect(fakeRepo.searchCalls, 1);

        final detail = await container.read(
          sectionDetailProvider((actCode: 'bns', sectionNumber: '103')).future,
        );
        expect(detail.textEn, 'Provision text for 103');
      },
    );
  });

  group('navigationProvider', () {
    test('handles tabs, law selection, repeated queries, and clearing', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(navigationProvider.notifier);
      expect(container.read(navigationProvider).currentIndex, 0);
      expect(container.read(navigationProvider).selectedBrowseLaw, 'bns');
      expect(container.read(navigationProvider).browseQuery, isNull);

      notifier.selectTab(2);
      expect(container.read(navigationProvider).currentIndex, 2);

      // Out-of-bounds ignored
      notifier.selectTab(99);
      expect(container.read(navigationProvider).currentIndex, 2);

      notifier.openBrowseForLaw('BNSS');
      var nav = container.read(navigationProvider);
      expect(nav.currentIndex, NavigationNotifier.exploreTabIndex);
      expect(nav.selectedBrowseLaw, 'bnss');
      expect(nav.browseQuery, isNull);
      expect(nav.browseLawRevision, 1);

      notifier.openBrowseWithQuery('bail');
      nav = container.read(navigationProvider);
      expect(nav.browseQuery, 'bail');
      expect(nav.browseQueryRevision, 1);

      // Repeated identical query still increments revision
      notifier.openBrowseWithQuery('bail');
      nav = container.read(navigationProvider);
      expect(nav.browseQueryRevision, 2);

      notifier.clearBrowseQuery();
      expect(container.read(navigationProvider).browseQuery, isNull);
    });

    testWidgets(
      'MainNavigation switches tabs declaratively via navigationProvider',
      (tester) async {
        final fakeRepo = _FakeSectionRepository();
        final container = ProviderContainer(
          overrides: [sectionRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: MainNavigation(sectionRepository: fakeRepo),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(navigationProvider.notifier).openBrowseForLaw('bsa');
        await tester.pumpAndSettle();

        expect(
          container.read(navigationProvider).currentIndex,
          NavigationNotifier.exploreTabIndex,
        );
        expect(container.read(navigationProvider).selectedBrowseLaw, 'bsa');
      },
    );
  });
}
