import '../../../core/network/api_exceptions.dart';

dynamic _parseSectionIdentifier(dynamic rawValue) {
  if (rawValue == null) return null;
  if (rawValue is int) return rawValue;
  final str = rawValue.toString().trim();
  if (str.isEmpty) return null;
  return int.tryParse(str) ?? str;
}

List<String> _parseStringList(dynamic rawValue) {
  if (rawValue is! List) return const [];
  return rawValue
      .where((item) => item != null)
      .map((item) => item.toString())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
}

bool _parseBool(dynamic rawValue) {
  if (rawValue is bool) return rawValue;
  if (rawValue is num) return rawValue != 0;
  if (rawValue is String) {
    final normalized = rawValue.trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }
  return false;
}

/// Summary representation of a statutory section across BNS, BNSS, and BSA,
/// matching the records returned by `GET /sections/`.
class BnsSectionSummary {
  final dynamic sectionNumber;
  final String headingEn;
  final String textEn;
  final String headingTe;
  final String textTe;
  final String translationStatus;
  final String? source;
  final String? actCode;
  final dynamic chapterNumber;
  final String chapterNameTe;
  final String? chapterHeadingEn;
  final String? chapterHeadingTe;
  final List<String> keywords;
  final List<String> relatedIpcSections;
  final String? ipcOriginal;
  final bool isNewProvision;

  const BnsSectionSummary({
    required this.sectionNumber,
    required this.headingEn,
    required this.textEn,
    required this.headingTe,
    required this.textTe,
    required this.translationStatus,
    this.source,
    this.actCode,
    this.chapterNumber,
    this.chapterNameTe = '',
    this.chapterHeadingEn,
    this.chapterHeadingTe,
    this.keywords = const [],
    this.relatedIpcSections = const [],
    this.ipcOriginal,
    this.isNewProvision = false,
  });

  /// True if marked translated and actual Telugu content exists in both heading and text.
  bool get hasValidTelugu =>
      translationStatus == 'translated' &&
      headingTe.trim().isNotEmpty &&
      textTe.trim().isNotEmpty;

  /// True if a genuinely non-empty Telugu heading is available.
  bool get hasTeluguHeading => headingTe.trim().isNotEmpty;

  /// True if supplied Telugu statutory text is non-empty.
  bool get hasTeluguText => textTe.trim().isNotEmpty;

  /// True if structured related IPC section numbers are available.
  bool get hasRelatedIpc =>
      relatedIpcSections.any((ref) => ref.trim().isNotEmpty);

  /// Comma-separated list of structured related IPC section numbers (e.g. "428, 429").
  String get formattedIpcReferences => relatedIpcSections
      .map((ref) => ref.trim())
      .where((ref) => ref.isNotEmpty)
      .join(', ');

  /// Formatted English chapter title when provided on search/list records.
  String get displayChapterTitle => chapterHeadingEn?.trim() ?? '';

  BnsSectionSummary copyWith({String? actCode}) {
    return BnsSectionSummary(
      sectionNumber: sectionNumber,
      headingEn: headingEn,
      textEn: textEn,
      headingTe: headingTe,
      textTe: textTe,
      translationStatus: translationStatus,
      source: source,
      actCode: actCode ?? this.actCode,
      chapterNumber: chapterNumber,
      chapterNameTe: chapterNameTe,
      chapterHeadingEn: chapterHeadingEn,
      chapterHeadingTe: chapterHeadingTe,
      keywords: keywords,
      relatedIpcSections: relatedIpcSections,
      ipcOriginal: ipcOriginal,
      isNewProvision: isNewProvision,
    );
  }

  /// Returns the appropriate heading based on the language requested ('te' or 'en').
  /// Falls back to English if Telugu content is unavailable.
  String getHeading(String language) {
    if (language.toLowerCase() == 'te' && headingTe.trim().isNotEmpty) {
      return headingTe;
    }
    return headingEn;
  }

  factory BnsSectionSummary.fromJson(Map<String, dynamic> json) {
    final rawNumber = json['section_number'];
    if (rawNumber == null) {
      throw const MalformedResponseException(
        'Missing required field: section_number',
      );
    }

    final dynamic number;
    if (rawNumber is int) {
      number = rawNumber;
    } else {
      final str = rawNumber.toString().trim();
      if (str.isEmpty || !RegExp(r'^\d+[a-zA-Z]*$').hasMatch(str)) {
        throw MalformedResponseException(
          'Invalid section_number format: $rawNumber',
        );
      }
      final parsedInt = int.tryParse(str);
      number = parsedInt ?? str;
    }

    return BnsSectionSummary(
      sectionNumber: number,
      headingEn: json['heading_en'] as String? ?? '',
      textEn: json['text_en'] as String? ?? '',
      headingTe: json['heading_te'] as String? ?? '',
      textTe: json['text_te'] as String? ?? '',
      translationStatus:
          json['translation_status'] as String? ?? 'not_translated',
      source: json['source'] as String?,
      actCode: json['act_code'] as String?,
      chapterNumber: _parseSectionIdentifier(json['chapter_number']),
      chapterNameTe: json['chapter_name_te'] as String? ?? '',
      chapterHeadingEn: json['chapter_heading_en'] as String?,
      chapterHeadingTe: json['chapter_heading_te'] as String?,
      keywords: _parseStringList(json['keywords']),
      relatedIpcSections: _parseStringList(json['related_ipc_sections']),
      ipcOriginal: json['ipc_original'] as String?,
      isNewProvision: _parseBool(json['is_new_provision']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'section_number': sectionNumber,
      'heading_en': headingEn,
      'text_en': textEn,
      'heading_te': headingTe,
      'text_te': textTe,
      'translation_status': translationStatus,
      if (source != null) 'source': source,
      if (actCode != null) 'act_code': actCode,
      if (chapterNumber != null) 'chapter_number': chapterNumber,
      if (chapterNameTe.isNotEmpty) 'chapter_name_te': chapterNameTe,
      if (keywords.isNotEmpty) 'keywords': keywords,
      if (relatedIpcSections.isNotEmpty)
        'related_ipc_sections': relatedIpcSections,
      if (ipcOriginal != null) 'ipc_original': ipcOriginal,
      if (isNewProvision) 'is_new_provision': isNewProvision,
    };
  }
}

/// Detailed section representation matching `GET /sections/{section_number}`.
/// Includes provenance source, chapter metadata, IPC references, keywords, and navigation links.
class BnsSectionDetail extends BnsSectionSummary {
  final String? updatedAt;
  final dynamic previousSectionNumber;
  final dynamic nextSectionNumber;

  const BnsSectionDetail({
    required super.sectionNumber,
    required super.headingEn,
    required super.textEn,
    required super.headingTe,
    required super.textTe,
    required super.translationStatus,
    super.source,
    super.actCode,
    super.chapterNumber,
    super.chapterNameTe = '',
    super.chapterHeadingEn,
    super.chapterHeadingTe,
    super.keywords = const [],
    super.relatedIpcSections = const [],
    super.ipcOriginal,
    super.isNewProvision = false,
    this.updatedAt,
    this.previousSectionNumber,
    this.nextSectionNumber,
  });

  dynamic get previousSection => previousSectionNumber;
  dynamic get nextSection => nextSectionNumber;

  String get resolvedChapterNameTe =>
      chapterNameTe.trim().isNotEmpty ? chapterNameTe : (chapterHeadingTe ?? '');

  factory BnsSectionDetail.fromJson(Map<String, dynamic> json) {
    final summary = BnsSectionSummary.fromJson(json);

    return BnsSectionDetail(
      sectionNumber: summary.sectionNumber,
      headingEn: summary.headingEn,
      textEn: summary.textEn,
      headingTe: summary.headingTe,
      textTe: summary.textTe,
      translationStatus: summary.translationStatus,
      source: json['source'] as String? ?? summary.source,
      actCode: json['act_code'] as String? ?? summary.actCode,
      chapterNumber: summary.chapterNumber,
      chapterNameTe: summary.chapterNameTe,
      keywords: summary.keywords,
      relatedIpcSections: summary.relatedIpcSections,
      ipcOriginal: summary.ipcOriginal,
      isNewProvision: summary.isNewProvision,
      updatedAt: json['updated_at'] as String?,
      chapterHeadingEn: json['chapter_heading_en'] as String?,
      chapterHeadingTe: json['chapter_heading_te'] as String?,
      previousSectionNumber: _parseSectionIdentifier(
        json['previous_section_number'] ?? json['previous_section'],
      ),
      nextSectionNumber: _parseSectionIdentifier(
        json['next_section_number'] ?? json['next_section'],
      ),
    );
  }

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    if (updatedAt != null) {
      map['updated_at'] = updatedAt;
    }
    if (chapterHeadingEn != null) {
      map['chapter_heading_en'] = chapterHeadingEn;
    }
    if (chapterHeadingTe != null) {
      map['chapter_heading_te'] = chapterHeadingTe;
    }
    if (previousSectionNumber != null) {
      map['previous_section_number'] = previousSectionNumber;
    }
    if (nextSectionNumber != null) {
      map['next_section_number'] = nextSectionNumber;
    }
    return map;
  }
}

/// Representation of a section viewed in a specific language ('en' or 'te'),
/// matching `GET /sections/{section_number}/language/{language}`.
class BnsLanguageSection {
  final dynamic sectionNumber;
  final String language;
  final String heading;
  final String text;
  final String? translationStatus;

  const BnsLanguageSection({
    required this.sectionNumber,
    required this.language,
    required this.heading,
    required this.text,
    this.translationStatus,
  });

  /// True if the text or heading has non-empty content.
  bool get hasContent => heading.trim().isNotEmpty || text.trim().isNotEmpty;

  /// True if this represents a valid, non-empty Telugu translation.
  bool get isAvailableTelugu =>
      language == 'te' && translationStatus == 'translated' && hasContent;

  /// True if Telugu was requested but the section has not yet been translated.
  bool get isMissingTelugu =>
      language == 'te' && (translationStatus != 'translated' || !hasContent);

  factory BnsLanguageSection.fromJson(Map<String, dynamic> json) {
    final rawNumber = json['section_number'];
    final rawLanguage = json['language'];

    if (rawNumber == null || rawLanguage == null) {
      throw const MalformedResponseException(
        'Missing section_number or language in language endpoint response',
      );
    }

    final dynamic number;
    if (rawNumber is int) {
      number = rawNumber;
    } else {
      final str = rawNumber.toString().trim();
      if (str.isEmpty || !RegExp(r'^\d+[a-zA-Z]*$').hasMatch(str)) {
        throw MalformedResponseException(
          'Invalid section_number: $rawNumber',
        );
      }
      final parsedInt = int.tryParse(str);
      number = parsedInt ?? str;
    }

    return BnsLanguageSection(
      sectionNumber: number,
      language: rawLanguage.toString(),
      heading: json['heading'] as String? ?? '',
      text: json['text'] as String? ?? '',
      translationStatus: json['translation_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'section_number': sectionNumber,
      'language': language,
      'heading': heading,
      'text': text,
      if (translationStatus != null) 'translation_status': translationStatus,
    };
  }
}

/// Paginated wrapper for section listings matching `GET /sections/`.
class PaginatedSectionsResponse {
  final int total;
  final int page;
  final int pageSize;
  final int totalPages;
  final List<BnsSectionSummary> sections;

  const PaginatedSectionsResponse({
    required this.total,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.sections,
  });

  bool get hasNextPage => page < totalPages;
  bool get hasPreviousPage => page > 1;
  bool get isEmpty => total == 0 || sections.isEmpty;

  factory PaginatedSectionsResponse.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('total') ||
        !json.containsKey('page') ||
        !json.containsKey('page_size') ||
        !json.containsKey('total_pages') ||
        !json.containsKey('sections')) {
      throw const MalformedResponseException(
        'Response missing required pagination keys',
      );
    }

    final rawSections = json['sections'];
    if (rawSections is! List) {
      throw const MalformedResponseException(
        'Field "sections" must be a JSON array',
      );
    }

    final sectionsList = rawSections
        .map((item) => BnsSectionSummary.fromJson(item as Map<String, dynamic>))
        .toList();

    return PaginatedSectionsResponse(
      total: json['total'] as int? ?? 0,
      page: json['page'] as int? ?? 1,
      pageSize: json['page_size'] as int? ?? 20,
      totalPages: json['total_pages'] as int? ?? 0,
      sections: sectionsList,
    );
  }
}

/// Progress statistics matching `GET /sections/translation/progress`.
class TranslationProgress {
  final int totalSections;
  final int translatedSections;
  final int remainingSections;

  const TranslationProgress({
    required this.totalSections,
    required this.translatedSections,
    required this.remainingSections,
  });

  double get fractionTranslated =>
      totalSections > 0 ? translatedSections / totalSections : 0.0;

  double get percentageTranslated => fractionTranslated * 100.0;

  factory TranslationProgress.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('total_sections') ||
        !json.containsKey('translated_sections') ||
        !json.containsKey('remaining_sections')) {
      throw const MalformedResponseException(
        'Missing keys in translation progress response',
      );
    }

    return TranslationProgress(
      totalSections: json['total_sections'] as int? ?? 0,
      translatedSections: json['translated_sections'] as int? ?? 0,
      remainingSections: json['remaining_sections'] as int? ?? 0,
    );
  }
}
