import '../../../core/network/api_client.dart';
import '../models/bns_section.dart';
import '../models/chapter.dart';

/// Repository isolating all FastAPI legal section network calls from the UI layer.
/// Supports multi-act legislation querying and alphanumeric section identifiers.
class SectionRepository {
  final ApiClient _apiClient;
  final String act;

  SectionRepository({ApiClient? apiClient, this.act = 'bns'})
    : _apiClient = apiClient ?? ApiClient();

  /// Returns a new [SectionRepository] scoped to the specified legislation act.
  SectionRepository withAct(String newAct) =>
      SectionRepository(apiClient: _apiClient, act: newAct);

  /// Fetches a paginated list of statutory sections with optional search query.
  /// Server enforces: `page >= 1`, `1 <= pageSize <= 100`.
  /// Numeric and alphanumeric section identifiers execute exact section number match on backend;
  /// text search executes case-insensitive substring search.
  Future<PaginatedSectionsResponse> getSections({
    int page = 1,
    int pageSize = 20,
    String? search,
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
    }
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _apiClient.get<PaginatedSectionsResponse>(
      '/sections/',
      queryParameters: queryParams,
      fromJson: (json) =>
          PaginatedSectionsResponse.fromJson(json as Map<String, dynamic>),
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

    return _apiClient.get<BnsSectionDetail>(
      '/sections/$secStr',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
      fromJson: (json) =>
          BnsSectionDetail.fromJson(json as Map<String, dynamic>),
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

    return _apiClient.get<BnsLanguageSection>(
      '/sections/$secStr/language/$lang',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
      fromJson: (json) =>
          BnsLanguageSection.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Fetches current translation progress counts for the specified act from backend.
  Future<TranslationProgress> getTranslationProgress() async {
    final queryParams = <String, dynamic>{};
    if (act.trim().isNotEmpty && act.trim().toLowerCase() != 'bns') {
      queryParams['act'] = act.trim();
    }

    return _apiClient.get<TranslationProgress>(
      '/sections/translation/progress',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
      fromJson: (json) =>
          TranslationProgress.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Lists all chapters for the specified law (defaults to repository's active [act]).
  Future<List<ChapterSummary>> getChapters({String? targetAct}) async {
    final effectiveAct = (targetAct != null && targetAct.trim().isNotEmpty)
        ? targetAct.trim().toLowerCase()
        : act.trim().toLowerCase();
    final queryParams = <String, dynamic>{'act': effectiveAct};

    final response = await _apiClient.get<ChaptersListResponse>(
      '/chapters/',
      queryParameters: queryParams,
      fromJson: (json) =>
          ChaptersListResponse.fromJson(json as Map<String, dynamic>),
    );
    return response.chapters;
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

    return _apiClient.get<ChapterDetail>(
      '/chapters/$cStr',
      queryParameters: queryParams,
      fromJson: (json) => ChapterDetail.fromJson(json as Map<String, dynamic>),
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
          .then((r) => r.sections.map((s) => BnsSectionSummary(
                sectionNumber: s.sectionNumber,
                headingEn: s.headingEn,
                textEn: s.textEn,
                headingTe: s.headingTe,
                textTe: s.textTe,
                translationStatus: s.translationStatus,
                source: s.source,
                actCode: 'bns',
              )).toList())
          .catchError((_) => <BnsSectionSummary>[]),
      withAct('bnss')
          .getSections(page: 1, pageSize: 20, search: cleanQuery)
          .then((r) => r.sections.map((s) => BnsSectionSummary(
                sectionNumber: s.sectionNumber,
                headingEn: s.headingEn,
                textEn: s.textEn,
                headingTe: s.headingTe,
                textTe: s.textTe,
                translationStatus: s.translationStatus,
                source: s.source,
                actCode: 'bnss',
              )).toList())
          .catchError((_) => <BnsSectionSummary>[]),
      withAct('bsa')
          .getSections(page: 1, pageSize: 20, search: cleanQuery)
          .then((r) => r.sections.map((s) => BnsSectionSummary(
                sectionNumber: s.sectionNumber,
                headingEn: s.headingEn,
                textEn: s.textEn,
                headingTe: s.headingTe,
                textTe: s.textTe,
                translationStatus: s.translationStatus,
                source: s.source,
                actCode: 'bsa',
              )).toList())
          .catchError((_) => <BnsSectionSummary>[]),
    ]);

    return [
      ...results[0],
      ...results[1],
      ...results[2],
    ];
  }
}
