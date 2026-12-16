import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;

import '../../../core/network/api_exceptions.dart';
import '../../bookmarks/models/bookmarked_section.dart';
import '../models/legal_section.dart';
import '../models/chapter.dart';
import 'offline_gzip_decoder_stub.dart'
    if (dart.library.io) 'offline_gzip_decoder_io.dart'
    if (dart.library.js_interop) 'offline_gzip_decoder_web.dart';

class _OfflineActStore {
  final List<ChapterSummary> chapters;
  final Map<String, ChapterSummary> chaptersByKey;
  final Map<String, List<BnsSectionDetail>> sectionsByChapterKey;
  final List<BnsSectionDetail> sections;
  final Map<String, BnsSectionDetail> sectionsByNumberKey;
  final TranslationProgress translationProgress;

  const _OfflineActStore({
    required this.chapters,
    required this.chaptersByKey,
    required this.sectionsByChapterKey,
    required this.sections,
    required this.sectionsByNumberKey,
    required this.translationProgress,
  });
}

/// Cached, isolate-decoded reader for the bundled `legal_data.json.gz` dataset.
///
/// Replicates FastAPI backend semantics for chapters, chapter details,
/// section details, language endpoints, translation progress, and ranked search.
class OfflineLegalDataSource {
  static const String defaultAssetPath = 'assets/data/legal_data.json.gz';

  static final OfflineLegalDataSource instance = OfflineLegalDataSource();

  final String assetPath;
  final Future<ByteData> Function(String path) _assetLoader;

  Map<String, _OfflineActStore>? _acts;
  Map<String, dynamic>? _metadata;
  Future<void>? _loadFuture;

  OfflineLegalDataSource({
    this.assetPath = defaultAssetPath,
    Future<ByteData> Function(String path)? assetLoader,
  }) : _assetLoader = assetLoader ?? rootBundle.load;

  Map<String, dynamic>? get metadata => _metadata;

  @visibleForTesting
  void loadFromDecodedMap(Map<String, dynamic> decoded) {
    _indexPayload(decoded);
    _loadFuture = Future<void>.value();
  }

  @visibleForTesting
  void resetCacheForTesting() {
    _acts = null;
    _metadata = null;
    _loadFuture = null;
  }

  Future<void> _ensureLoaded() {
    if (_acts != null) return Future<void>.value();
    return _loadFuture ??= _loadAndIndex().catchError((Object e) {
      _loadFuture = null;
      throw e;
    });
  }

  Future<void> _loadAndIndex() async {
    try {
      final byteData = await _assetLoader(assetPath);
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      final decoded = await decodeOfflineDatasetBytes(bytes);
      _indexPayload(decoded);
    } on ApiException {
      rethrow;
    } catch (_) {
      // Avoid surfacing raw filesystem paths, asset keys, or parser tracebacks.
      throw const MalformedResponseException(
        'Unable to load or parse the offline legal dataset.',
      );
    }
  }

  void _indexPayload(Map<String, dynamic> decoded) {
    final rawMeta = decoded['metadata'];
    if (rawMeta != null && rawMeta is! Map<String, dynamic>) {
      throw const MalformedResponseException(
        'Offline legal dataset has invalid "metadata" object',
      );
    }
    final metadata = rawMeta is Map<String, dynamic>
        ? Map<String, dynamic>.unmodifiable(rawMeta)
        : null;

    final rawActs = decoded['acts'];
    if (rawActs is! Map<String, dynamic>) {
      throw const MalformedResponseException(
        'Offline legal dataset missing "acts" object',
      );
    }

    final parsedActs = <String, _OfflineActStore>{};
    var totalChapters = 0;
    var totalSections = 0;
    for (final entry in rawActs.entries) {
      final actCode = entry.key.trim().toLowerCase();
      final actMap = entry.value;
      if (actCode.isEmpty || actMap is! Map<String, dynamic>) {
        throw const MalformedResponseException(
          'Offline legal dataset contains a malformed act entry',
        );
      }

      final rawChapters = actMap['chapters'];
      final rawSections = actMap['sections'];
      if (rawChapters is! List || rawSections is! List) {
        throw const MalformedResponseException(
          'Offline legal dataset act entry must contain chapter and section lists',
        );
      }
      final chapters = List<ChapterSummary>.unmodifiable(
        rawChapters.map(
          (c) => ChapterSummary.fromJson(c as Map<String, dynamic>),
        ),
      );
      final chaptersByKey = <String, ChapterSummary>{};
      for (final ch in chapters) {
        chaptersByKey[ch.chapterNumber.toString().trim().toUpperCase()] = ch;
      }

      final sections = List<BnsSectionDetail>.unmodifiable(
        rawSections.map(
          (s) => BnsSectionDetail.fromJson(s as Map<String, dynamic>),
        ),
      );
      final sectionsByNumberKey = <String, BnsSectionDetail>{};
      final sectionsByChapterKey = <String, List<BnsSectionDetail>>{};
      for (final sec in sections) {
        sectionsByNumberKey[sec.sectionNumber.toString().trim().toUpperCase()] =
            sec;
        final chKey = sec.chapterNumber?.toString().trim().toUpperCase() ?? '';
        if (chKey.isNotEmpty) {
          sectionsByChapterKey.putIfAbsent(chKey, () => []).add(sec);
        }
      }

      final rawProgress = actMap['translation_progress'];
      final progress = rawProgress is Map<String, dynamic>
          ? TranslationProgress.fromJson(rawProgress)
          : TranslationProgress(
              totalSections: sections.length,
              translatedSections: sections
                  .where((s) => s.translationStatus == 'translated')
                  .length,
              remainingSections: sections
                  .where((s) => s.translationStatus != 'translated')
                  .length,
            );

      totalChapters += chapters.length;
      totalSections += sections.length;

      parsedActs[actCode] = _OfflineActStore(
        chapters: chapters,
        chaptersByKey: Map<String, ChapterSummary>.unmodifiable(chaptersByKey),
        sectionsByChapterKey: Map<String, List<BnsSectionDetail>>.unmodifiable(
          sectionsByChapterKey.map(
            (k, v) => MapEntry(k, List<BnsSectionDetail>.unmodifiable(v)),
          ),
        ),
        sections: sections,
        sectionsByNumberKey: Map<String, BnsSectionDetail>.unmodifiable(
          sectionsByNumberKey,
        ),
        translationProgress: progress,
      );
    }

    if (parsedActs.isEmpty) {
      throw const MalformedResponseException(
        'Offline legal dataset contains no acts',
      );
    }

    if (metadata != null) {
      _validateMetadataCounts(
        metadata: metadata,
        parsedActs: parsedActs,
        totalChapters: totalChapters,
        totalSections: totalSections,
      );
    }

    _metadata = metadata;
    _acts = Map<String, _OfflineActStore>.unmodifiable(parsedActs);
  }

  static void _validateMetadataCounts({
    required Map<String, dynamic> metadata,
    required Map<String, _OfflineActStore> parsedActs,
    required int totalChapters,
    required int totalSections,
  }) {
    final expectedChapters = metadata['chapter_count'];
    if (expectedChapters != null &&
        (expectedChapters is! int || expectedChapters != totalChapters)) {
      throw const MalformedResponseException(
        'Offline legal dataset failed chapter count verification',
      );
    }

    final expectedSections = metadata['section_count'];
    if (expectedSections != null &&
        (expectedSections is! int || expectedSections != totalSections)) {
      throw const MalformedResponseException(
        'Offline legal dataset failed section count verification',
      );
    }

    final rawActCounts = metadata['act_counts'];
    if (rawActCounts != null) {
      if (rawActCounts is! Map) {
        throw const MalformedResponseException(
          'Offline legal dataset has invalid act_counts metadata',
        );
      }
      for (final entry in rawActCounts.entries) {
        final actCode = entry.key.toString().trim().toLowerCase();
        final counts = entry.value;
        final store = parsedActs[actCode];
        if (store == null || counts is! Map) {
          throw const MalformedResponseException(
            'Offline legal dataset act_counts metadata does not match payload',
          );
        }
        final chCount = counts['chapters'];
        final secCount = counts['sections'];
        if (chCount is! int ||
            chCount != store.chapters.length ||
            secCount is! int ||
            secCount != store.sections.length) {
          throw const MalformedResponseException(
            'Offline legal dataset failed per-act count verification',
          );
        }
      }
    }
  }

  Future<(String, _OfflineActStore)> _requireAct(String act) async {
    await _ensureLoaded();
    final code = act.trim().toLowerCase();
    if (code.isEmpty) {
      throw const BadRequestException('Act code cannot be empty.');
    }
    final store = _acts?[code];
    if (store == null) {
      throw BadRequestException("Unsupported act: '$act'");
    }
    return (code, store);
  }

  Future<List<ChapterSummary>> getChapters(String act) async {
    final (_, store) = await _requireAct(act);
    return store.chapters;
  }

  Future<ChapterDetail> getChapterDetail(
    dynamic chapterNumber,
    String act,
  ) async {
    final (actCode, store) = await _requireAct(act);
    final cTerm = chapterNumber.toString().trim();
    final chKey = cTerm.toUpperCase();
    final summary = store.chaptersByKey[chKey];
    if (summary == null) {
      throw NotFoundException(
        "Chapter '$chapterNumber' not found for act '$actCode'",
      );
    }
    final sections = store.sectionsByChapterKey[chKey] ?? const [];
    return ChapterDetail(
      actCode: summary.actCode,
      chapterNumber: summary.chapterNumber,
      headingEn: summary.headingEn,
      headingTe: summary.headingTe,
      chapterOrder: summary.chapterOrder,
      source: summary.source,
      totalSections: summary.totalSections ?? sections.length,
      sectionRange: summary.sectionRange,
      chapterNumberSupplied: summary.chapterNumberSupplied,
      chapterNameAliases: summary.chapterNameAliases,
      allSuppliedChapterNames: summary.allSuppliedChapterNames,
      headingGroups: summary.headingGroups,
      sections: List<BnsSectionSummary>.unmodifiable(sections),
    );
  }

  Future<PaginatedSectionsResponse> getSections({
    required String act,
    int page = 1,
    int pageSize = 20,
    String? search,
    bool includeSuffix = false,
  }) async {
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'Page must be 1 or greater');
    }
    if (pageSize < 1 || pageSize > 100) {
      throw ArgumentError.value(
        pageSize,
        'pageSize',
        'Page size must be between 1 and 100',
      );
    }

    final (_, store) = await _requireAct(act);

    final List<BnsSectionDetail> matched;
    final cleanSearch = search?.trim() ?? '';
    if (cleanSearch.isEmpty) {
      matched = store.sections;
    } else {
      matched = _searchAndRank(
        store,
        cleanSearch,
        includeSuffix: includeSuffix,
      );
    }

    final total = matched.length;
    final totalPages = (total + pageSize - 1) ~/ pageSize;
    final offset = (page - 1) * pageSize;
    final paged = offset >= total
        ? const <BnsSectionSummary>[]
        : List<BnsSectionSummary>.unmodifiable(
            matched.sublist(
              offset,
              offset + pageSize > total ? total : offset + pageSize,
            ),
          );

    return PaginatedSectionsResponse(
      total: total,
      page: page,
      pageSize: pageSize,
      totalPages: totalPages,
      sections: paged,
    );
  }

  List<BnsSectionDetail> _searchAndRank(
    _OfflineActStore store,
    String term, {
    required bool includeSuffix,
  }) {
    final lowerTerm = term.toLowerCase();
    final upperTerm = term.toUpperCase();

    var isExactMatch = false;
    var exactNumberVal = '';

    if (RegExp(r'^\d+$').hasMatch(term)) {
      isExactMatch = true;
      exactNumberVal = int.parse(term).toString();
    } else if (RegExp(r'^\d+[a-zA-Z]+$').hasMatch(term)) {
      isExactMatch = true;
      exactNumberVal = term;
    } else {
      final matched = store.sectionsByNumberKey[upperTerm];
      if (matched != null) {
        isExactMatch = true;
        exactNumberVal = matched.sectionNumber.toString();
      }
    }

    final exactUpper = exactNumberVal.toUpperCase();

    if (isExactMatch && !includeSuffix) {
      return store.sections
          .where((s) => s.sectionNumber.toString().toUpperCase() == exactUpper)
          .toList(growable: false);
    }

    if (isExactMatch && includeSuffix) {
      final exact = <BnsSectionDetail>[];
      final suffix = <BnsSectionDetail>[];
      final textMatches = <BnsSectionDetail>[];

      for (final sec in store.sections) {
        final secUpper = sec.sectionNumber.toString().toUpperCase();
        if (secUpper == exactUpper) {
          exact.add(sec);
        } else if (secUpper.endsWith(exactUpper)) {
          suffix.add(sec);
        } else if (_matchesSearchFields(sec, lowerTerm)) {
          textMatches.add(sec);
        }
      }

      int byNum(BnsSectionDetail a, BnsSectionDetail b) =>
          compareSectionIdentifiers(a.sectionNumber, b.sectionNumber);

      exact.sort(byNum);
      suffix.sort(byNum);
      textMatches.sort(byNum);
      return [...exact, ...suffix, ...textMatches];
    }

    final tier1Heading = <BnsSectionDetail>[];
    final tier2Chapter = <BnsSectionDetail>[];
    final tier3Other = <BnsSectionDetail>[];

    for (final sec in store.sections) {
      if (!_matchesSearchFields(sec, lowerTerm)) continue;
      if (sec.headingEn.toLowerCase().contains(lowerTerm) ||
          sec.headingTe.toLowerCase().contains(lowerTerm)) {
        tier1Heading.add(sec);
      } else if ((sec.chapterHeadingEn ?? '').toLowerCase().contains(
            lowerTerm,
          ) ||
          (sec.chapterHeadingTe ?? '').toLowerCase().contains(lowerTerm)) {
        tier2Chapter.add(sec);
      } else {
        tier3Other.add(sec);
      }
    }

    int byNum(BnsSectionDetail a, BnsSectionDetail b) =>
        compareSectionIdentifiers(a.sectionNumber, b.sectionNumber);

    tier1Heading.sort(byNum);
    tier2Chapter.sort(byNum);
    tier3Other.sort(byNum);
    return [...tier1Heading, ...tier2Chapter, ...tier3Other];
  }

  bool _matchesSearchFields(BnsSectionDetail sec, String lowerTerm) {
    if (sec.headingEn.toLowerCase().contains(lowerTerm)) return true;
    if (sec.headingTe.toLowerCase().contains(lowerTerm)) return true;
    if (sec.textEn.toLowerCase().contains(lowerTerm)) return true;
    if (sec.textTe.toLowerCase().contains(lowerTerm)) return true;
    if ((sec.chapterHeadingEn ?? '').toLowerCase().contains(lowerTerm)) {
      return true;
    }
    if ((sec.chapterHeadingTe ?? '').toLowerCase().contains(lowerTerm)) {
      return true;
    }
    if (sec.chapterNameTe.toLowerCase().contains(lowerTerm)) return true;
    if (sec.keywords.any((kw) => kw.toLowerCase().contains(lowerTerm))) {
      return true;
    }
    return false;
  }

  Future<BnsSectionDetail> getSectionDetail(
    dynamic sectionNumber,
    String act,
  ) async {
    final secStr = sectionNumber.toString().trim();
    if (secStr.isEmpty) {
      throw ArgumentError.value(
        sectionNumber,
        'sectionNumber',
        'Section number cannot be empty',
      );
    }
    if (sectionNumber is int && sectionNumber < 1) {
      throw ArgumentError.value(
        sectionNumber,
        'sectionNumber',
        'Section number must be 1 or greater',
      );
    }

    final (actCode, store) = await _requireAct(act);
    final detail = store.sectionsByNumberKey[secStr.toUpperCase()];
    if (detail == null) {
      throw NotFoundException(
        actCode == 'bns'
            ? 'BNS section not found'
            : "Section '$sectionNumber' not found for act '$actCode'",
      );
    }
    return detail;
  }

  Future<BnsLanguageSection> getSectionByLanguage(
    dynamic sectionNumber,
    String language,
    String act,
  ) async {
    final secStr = sectionNumber.toString().trim();
    if (secStr.isEmpty) {
      throw ArgumentError.value(
        sectionNumber,
        'sectionNumber',
        'Section number cannot be empty',
      );
    }
    if (sectionNumber is int && sectionNumber < 1) {
      throw ArgumentError.value(
        sectionNumber,
        'sectionNumber',
        'Section number must be 1 or greater',
      );
    }

    final lang = language.trim().toLowerCase();
    if (lang != 'en' && lang != 'te') {
      throw ArgumentError.value(
        language,
        'language',
        "Supported languages are 'en' (English) or 'te' (Telugu)",
      );
    }

    final (actCode, store) = await _requireAct(act);
    final detail = store.sectionsByNumberKey[secStr.toUpperCase()];
    if (detail == null) {
      throw NotFoundException(
        actCode == 'bns'
            ? 'BNS section not found'
            : "Section '$sectionNumber' not found for act '$actCode'",
      );
    }

    if (lang == 'en') {
      return BnsLanguageSection(
        sectionNumber: detail.sectionNumber,
        language: 'en',
        heading: detail.headingEn,
        text: detail.textEn,
      );
    }

    return BnsLanguageSection(
      sectionNumber: detail.sectionNumber,
      language: 'te',
      heading: detail.headingTe,
      text: detail.textTe,
      translationStatus: detail.translationStatus,
    );
  }

  Future<TranslationProgress> getTranslationProgress(String act) async {
    final (_, store) = await _requireAct(act);
    return store.translationProgress;
  }
}
