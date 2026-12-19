import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exceptions.dart';
import '../../bookmarks/models/bookmarked_section.dart';
import '../models/legal_section.dart';
import '../models/chapter.dart';
import 'offline_legal_data_source.dart';

/// Enforces law isolation, deduplication, and ranked Priority 1 (exact section) ->
/// Priority 2 (numeric suffix ascending) -> Priority 3 (text/chapter/keyword match)
/// ordering on statutory search results.
List<BnsSectionSummary> rankAndFilterSections(
  List<BnsSectionSummary> sections,
  String query, {
  required String actCode,
}) {
  final cleanQuery = query.trim();
  if (cleanQuery.isEmpty) return sections;

  final normalizedAct = actCode.trim().toLowerCase();
  final qUpper = cleanQuery.toUpperCase();
  final numericQuery = RegExp(r'^\d+[a-zA-Z]*$').hasMatch(cleanQuery);
  final normalizedNumeric = RegExp(r'^\d+$').hasMatch(cleanQuery)
      ? int.parse(cleanQuery).toString()
      : qUpper;

  final seen = <String>{};
  final exactMatches = <BnsSectionSummary>[];
  final suffixMatches = <BnsSectionSummary>[];
  final otherMatches = <BnsSectionSummary>[];

  for (final sec in sections) {
    final secAct = sec.actCode?.trim().toLowerCase();
    if (secAct != null && secAct.isNotEmpty && secAct != normalizedAct) {
      continue;
    }

    final secId = sec.sectionNumber.toString().trim().toUpperCase();
    if (!seen.add(secId)) continue;

    if (numericQuery) {
      if (secId == normalizedNumeric) {
        exactMatches.add(sec);
      } else if (secId.endsWith(normalizedNumeric)) {
        suffixMatches.add(sec);
      } else {
        otherMatches.add(sec);
      }
    } else {
      otherMatches.add(sec);
    }
  }

  suffixMatches.sort(
    (a, b) => compareSectionIdentifiers(a.sectionNumber, b.sectionNumber),
  );

  return List<BnsSectionSummary>.unmodifiable([
    ...exactMatches,
    ...suffixMatches,
    ...otherMatches,
  ]);
}

/// Repository isolating all statutory data calls from the UI layer.
///
/// Serves the live FastAPI backend when configured and reachable, and falls back
/// seamlessly to the bundled offline dataset when no backend URL is configured
/// or when the backend is unavailable.
class SectionRepository {
  final ApiClient? _apiClient;
  final OfflineLegalDataSource _offlineDataSource;
  final bool _enableOfflineFallback;
  final String act;

  SectionRepository({
    ApiClient? apiClient,
    OfflineLegalDataSource? offlineDataSource,
    bool? enableOfflineFallback,
    this.act = 'bns',
  }) : _apiClient = apiClient ?? _createConfiguredClient(),
       _offlineDataSource =
           offlineDataSource ?? OfflineLegalDataSource.instance,
       _enableOfflineFallback = enableOfflineFallback ?? (apiClient == null);

  /// Creates a repository restricted strictly to the bundled offline dataset.
  SectionRepository.offlineOnly({
    OfflineLegalDataSource? offlineDataSource,
    this.act = 'bns',
  }) : _apiClient = null,
       _offlineDataSource =
           offlineDataSource ?? OfflineLegalDataSource.instance,
       _enableOfflineFallback = true;

  static ApiClient _createConfiguredClient() {
    final config = AppConfig.fromEnvironment();
    return ApiClient(config: config);
  }

  /// True when operating purely against the bundled offline dataset with no remote URL.
  bool get isOfflineOnly => _apiClient == null;

  /// Returns a new [SectionRepository] scoped to the specified legislation act.
  SectionRepository withAct(String newAct) {
    final client = _apiClient;
    if (client == null) {
      return SectionRepository.offlineOnly(
        offlineDataSource: _offlineDataSource,
        act: newAct,
      );
    }
    return SectionRepository(
      apiClient: client,
      offlineDataSource: _offlineDataSource,
      enableOfflineFallback: _enableOfflineFallback,
      act: newAct,
    );
  }

  Future<T> _runWithFallback<T>({
    required Future<T> Function(ApiClient client) remoteCall,
    required Future<T> Function() offlineCall,
  }) async {
    final client = _apiClient;
    if (client == null) {
      return offlineCall();
    }
    try {
      return await remoteCall(client);
    } on NetworkException {
      if (!_enableOfflineFallback) rethrow;
      return offlineCall();
    } on ApiTimeoutException {
      if (!_enableOfflineFallback) rethrow;
      return offlineCall();
    } on ServerException {
      if (!_enableOfflineFallback) rethrow;
      return offlineCall();
    }
  }

  /// Fetches a paginated list of statutory sections with optional search query.
  /// Server enforces: `page >= 1`, `1 <= pageSize <= 100`.
  /// Numeric and alphanumeric section identifiers execute exact section number match on backend;
  /// text search executes case-insensitive substring search.
  Future<PaginatedSectionsResponse> getSections({
    int page = 1,
    int pageSize = 20,
    String? search,
  }) async {
    return _fetchSections(
      page: page,
      pageSize: pageSize,
      search: search,
      includeSuffix: false,
    );
  }

  /// Searches provisions strictly within [act] with Priority 1 (exact section) ->
  /// Priority 2 (numeric suffix ascending) -> Priority 3 (text/chapter/keyword) ranking.
  Future<PaginatedSectionsResponse> searchRankedSections({
    int page = 1,
    int pageSize = 100,
    required String search,
  }) async {
    return _fetchSections(
      page: page,
      pageSize: pageSize,
      search: search,
      includeSuffix: true,
    );
  }

  Future<PaginatedSectionsResponse> _fetchSections({
    required int page,
    required int pageSize,
    String? search,
    required bool includeSuffix,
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

    final queryParams = <String, dynamic>{'page': page, 'page_size': pageSize};

    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
      if (includeSuffix) {
        queryParams['include_suffix'] = 'true';
      }
    }
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _runWithFallback<PaginatedSectionsResponse>(
      remoteCall: (client) => client.get<PaginatedSectionsResponse>(
        '/sections/',
        queryParameters: queryParams,
        fromJson: (json) =>
            PaginatedSectionsResponse.fromJson(json as Map<String, dynamic>),
      ),
      offlineCall: () => _offlineDataSource.getSections(
        act: act,
        page: page,
        pageSize: pageSize,
        search: search,
        includeSuffix: includeSuffix,
      ),
    );
  }

  /// Fetches the full section record including source provenance and timestamps.
  /// Supports numeric and alphanumeric section identifiers (e.g. 1, 42, '107A').
  /// Throws [NotFoundException] if the section does not exist.
  Future<BnsSectionDetail> getSectionDetail(
    covariant dynamic sectionNumber,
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

    final queryParams = <String, dynamic>{};
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _runWithFallback<BnsSectionDetail>(
      remoteCall: (client) => client.get<BnsSectionDetail>(
        '/sections/$secStr',
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
        fromJson: (json) =>
            BnsSectionDetail.fromJson(json as Map<String, dynamic>),
      ),
      offlineCall: () =>
          _offlineDataSource.getSectionDetail(sectionNumber, act),
    );
  }

  /// Fetches legal provision text rendered in a specific language ('en' or 'te').
  /// Supports numeric and alphanumeric section identifiers.
  /// Throws [BadRequestException] if an unsupported language is requested.
  /// Throws [NotFoundException] if the section does not exist.
  /// Note: Untranslated Telugu returns HTTP 200 with empty text and `not_translated` status.
  Future<BnsLanguageSection> getSectionByLanguage(
    covariant dynamic sectionNumber,
    String language,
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

    final queryParams = <String, dynamic>{};
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _runWithFallback<BnsLanguageSection>(
      remoteCall: (client) => client.get<BnsLanguageSection>(
        '/sections/$secStr/language/$lang',
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
        fromJson: (json) =>
            BnsLanguageSection.fromJson(json as Map<String, dynamic>),
      ),
      offlineCall: () =>
          _offlineDataSource.getSectionByLanguage(sectionNumber, lang, act),
    );
  }

  /// Fetches current translation progress counts for the specified act from backend.
  Future<TranslationProgress> getTranslationProgress() async {
    final queryParams = <String, dynamic>{};
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _runWithFallback<TranslationProgress>(
      remoteCall: (client) => client.get<TranslationProgress>(
        '/sections/translation/progress',
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
        fromJson: (json) =>
            TranslationProgress.fromJson(json as Map<String, dynamic>),
      ),
      offlineCall: () => _offlineDataSource.getTranslationProgress(act),
    );
  }

  /// Lists all chapters for the specified law (defaults to repository's active [act]).
  Future<List<ChapterSummary>> getChapters({String? targetAct}) async {
    final effectiveAct = (targetAct != null && targetAct.trim().isNotEmpty)
        ? targetAct.trim().toLowerCase()
        : act.trim().toLowerCase();
    final queryParams = <String, dynamic>{'act': effectiveAct};

    return _runWithFallback<List<ChapterSummary>>(
      remoteCall: (client) async {
        final response = await client.get<ChaptersListResponse>(
          '/chapters/',
          queryParameters: queryParams,
          fromJson: (json) =>
              ChaptersListResponse.fromJson(json as Map<String, dynamic>),
        );
        return response.chapters;
      },
      offlineCall: () => _offlineDataSource.getChapters(effectiveAct),
    );
  }

  /// Retrieves metadata and contained sections for a specific chapter in the target statute.
  Future<ChapterDetail> getChapterDetail(
    dynamic chapterNumber, {
    String? targetAct,
  }) async {
    final effectiveAct = (targetAct != null && targetAct.trim().isNotEmpty)
        ? targetAct.trim().toLowerCase()
        : act.trim().toLowerCase();
    final cStr = chapterNumber.toString().trim();
    final queryParams = <String, dynamic>{'act': effectiveAct};

    return _runWithFallback<ChapterDetail>(
      remoteCall: (client) => client.get<ChapterDetail>(
        '/chapters/$cStr',
        queryParameters: queryParams,
        fromJson: (json) =>
            ChapterDetail.fromJson(json as Map<String, dynamic>),
      ),
      offlineCall: () =>
          _offlineDataSource.getChapterDetail(chapterNumber, effectiveAct),
    );
  }

  /// Concurrently executes a search query across all three statutes (BNS, BNSS, BSA)
  /// for the Home Dashboard universal search bar.
  Future<List<BnsSectionSummary>> searchUniversal(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];

    final results = await Future.wait([
      withAct('bns')
          .getSections(page: 1, pageSize: 20, search: cleanQuery)
          .then(
            (r) => r.sections.map((s) => s.copyWith(actCode: 'bns')).toList(),
          )
          .catchError((_) => <BnsSectionSummary>[]),
      withAct('bnss')
          .getSections(page: 1, pageSize: 20, search: cleanQuery)
          .then(
            (r) => r.sections.map((s) => s.copyWith(actCode: 'bnss')).toList(),
          )
          .catchError((_) => <BnsSectionSummary>[]),
      withAct('bsa')
          .getSections(page: 1, pageSize: 20, search: cleanQuery)
          .then(
            (r) => r.sections.map((s) => s.copyWith(actCode: 'bsa')).toList(),
          )
          .catchError((_) => <BnsSectionSummary>[]),
    ]);

    return [...results[0], ...results[1], ...results[2]];
  }
}
