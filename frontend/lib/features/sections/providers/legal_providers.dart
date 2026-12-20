import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../models/chapter.dart';
import '../models/legal_section.dart';

/// Chapters list for a given act code (`bns`, `bnss`, `bsa`).
/// Automatically falls back to the cached offline dataset when unreachable.
final chaptersProvider = FutureProvider.family<List<ChapterSummary>, String>((
  ref,
  actCode,
) {
  final cleanAct = actCode.trim().toLowerCase();
  return ref.watch(sectionRepositoryProvider).getChapters(targetAct: cleanAct);
});

/// Detailed chapter metadata and contained sections.
final chapterDetailProvider =
    FutureProvider.family<
      ChapterDetail,
      ({String actCode, String chapterNumber})
    >((ref, key) {
      final cleanAct = key.actCode.trim().toLowerCase();
      return ref
          .watch(sectionRepositoryProvider)
          .getChapterDetail(key.chapterNumber, targetAct: cleanAct);
    });

/// Full section detail for a given `(actCode, sectionNumber)` pair.
final sectionDetailProvider =
    FutureProvider.family<
      BnsSectionDetail,
      ({String actCode, String sectionNumber})
    >((ref, key) {
      final cleanAct = key.actCode.trim().toLowerCase();
      return ref
          .watch(sectionRepositoryProvider)
          .withAct(cleanAct)
          .getSectionDetail(key.sectionNumber);
    });

/// Section text for a specific `(actCode, sectionNumber, language)`.
final sectionLanguageProvider =
    FutureProvider.family<
      BnsLanguageSection,
      ({String actCode, String sectionNumber, String language})
    >((ref, key) {
      final cleanAct = key.actCode.trim().toLowerCase();
      return ref
          .watch(sectionRepositoryProvider)
          .withAct(cleanAct)
          .getSectionByLanguage(key.sectionNumber, key.language);
    });

/// Ranked legal search strictly scoped to one statute (`bns`, `bnss`, `bsa`).
final legalSearchProvider =
    FutureProvider.family<
      PaginatedSectionsResponse,
      ({String actCode, String query, int page, int pageSize})
    >((ref, key) async {
      final cleanQuery = key.query.trim();
      if (cleanQuery.isEmpty) {
        return PaginatedSectionsResponse(
          sections: const [],
          total: 0,
          page: key.page,
          pageSize: key.pageSize,
          totalPages: 0,
        );
      }
      final cleanAct = key.actCode.trim().toLowerCase();
      return ref
          .watch(sectionRepositoryProvider)
          .withAct(cleanAct)
          .searchRankedSections(
            page: key.page,
            pageSize: key.pageSize,
            search: cleanQuery,
          );
    });

/// Concurrent universal search across BNS, BNSS, and BSA.
final universalSearchProvider =
    FutureProvider.family<List<BnsSectionSummary>, String>((ref, query) {
      return ref.watch(sectionRepositoryProvider).searchUniversal(query);
    });
