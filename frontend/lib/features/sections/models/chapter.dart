import '../../../core/network/api_exceptions.dart';
import 'legal_section.dart';

List<String> _parseChapterStringList(dynamic rawValue) {
  if (rawValue is! List) return const [];
  return rawValue
      .where((item) => item != null)
      .map((item) => item.toString())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
}

List<ChapterHeadingGroup> _parseHeadingGroups(dynamic rawValue) {
  if (rawValue is! List) return const [];
  return rawValue
      .whereType<Map<String, dynamic>>()
      .map(ChapterHeadingGroup.fromJson)
      .where((group) => group.headingTe.trim().isNotEmpty)
      .toList(growable: false);
}

/// Associates a supplied Telugu chapter heading with its corresponding sections
/// inside a single chapter without duplicating the chapter itself.
class ChapterHeadingGroup {
  final String headingTe;
  final bool isPrimary;
  final List<dynamic> sectionNumbers;

  const ChapterHeadingGroup({
    required this.headingTe,
    this.isPrimary = false,
    this.sectionNumbers = const [],
  });

  factory ChapterHeadingGroup.fromJson(Map<String, dynamic> json) {
    final rawSections = json['section_numbers'];
    final parsedSections = <dynamic>[];
    if (rawSections is List) {
      for (final item in rawSections) {
        if (item == null) continue;
        if (item is int) {
          parsedSections.add(item);
        } else {
          final str = item.toString().trim();
          if (str.isNotEmpty) {
            parsedSections.add(int.tryParse(str) ?? str);
          }
        }
      }
    }

    return ChapterHeadingGroup(
      headingTe: json['heading_te'] as String? ?? '',
      isPrimary: json['is_primary'] == true,
      sectionNumbers: List<dynamic>.unmodifiable(parsedSections),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'heading_te': headingTe,
      'is_primary': isPrimary,
      'section_numbers': sectionNumbers,
    };
  }
}

/// Lightweight summary representation of a chapter within a statute,
/// matching records returned by `GET /chapters/?act={act}`.
class ChapterSummary {
  final String actCode;
  final dynamic chapterNumber;
  final String headingEn;
  final String headingTe;
  final int? chapterOrder;
  final String? source;
  final int? totalSections;
  final String? sectionRange;
  final String chapterNumberSupplied;
  final List<String> chapterNameAliases;
  final List<String> allSuppliedChapterNames;
  final List<ChapterHeadingGroup> headingGroups;

  const ChapterSummary({
    required this.actCode,
    required this.chapterNumber,
    required this.headingEn,
    this.headingTe = '',
    this.chapterOrder,
    this.source,
    this.totalSections,
    this.sectionRange,
    this.chapterNumberSupplied = '',
    this.chapterNameAliases = const [],
    this.allSuppliedChapterNames = const [],
    this.headingGroups = const [],
  });

  /// True when a supplied Telugu chapter name is available.
  bool get hasTeluguName => headingTe.trim().isNotEmpty;

  /// Additional Telugu chapter headings in order after the main heading.
  List<String> get additionalTeluguHeadings {
    if (chapterNameAliases.isNotEmpty) return chapterNameAliases;
    if (allSuppliedChapterNames.length > 1) {
      return allSuppliedChapterNames.sublist(1);
    }
    return const [];
  }

  /// Displays English-only chapter title e.g. "Chapter 1: PRELIMINARY".
  String get displayTitle {
    return 'Chapter $chapterNumber: $headingEn';
  }

  factory ChapterSummary.fromJson(Map<String, dynamic> json) {
    final rawChapterNumber = json['chapter_number'];
    if (rawChapterNumber == null) {
      throw const MalformedResponseException(
        'Missing required field: chapter_number',
      );
    }

    final dynamic chapterNum;
    if (rawChapterNumber is int) {
      chapterNum = rawChapterNumber;
    } else {
      final parsed = int.tryParse(rawChapterNumber.toString().trim());
      chapterNum = parsed ?? rawChapterNumber.toString().trim();
    }

    final groups = _parseHeadingGroups(json['heading_groups']);
    int? resolvedTotal = json['total_sections'] as int?;
    String? resolvedRange = json['section_range'] as String?;

    if (groups.isNotEmpty) {
      final allNums = groups.expand((g) => g.sectionNumbers).toList();
      if (resolvedTotal == null && allNums.isNotEmpty) {
        resolvedTotal = allNums.length;
      }
      if ((resolvedRange == null || resolvedRange.trim().isEmpty) &&
          allNums.isNotEmpty) {
        final first = allNums.first;
        final last = allNums.last;
        resolvedRange = first.toString() == last.toString()
            ? 'Section $first'
            : 'Sections $first–$last';
      }
    }

    return ChapterSummary(
      actCode: json['act_code'] as String? ?? 'bns',
      chapterNumber: chapterNum,
      headingEn: json['heading_en'] as String? ?? '',
      headingTe: json['heading_te'] as String? ?? '',
      chapterOrder: json['chapter_order'] as int?,
      source: json['source'] as String?,
      totalSections: resolvedTotal,
      sectionRange: resolvedRange,
      chapterNumberSupplied: json['chapter_number_supplied'] as String? ?? '',
      chapterNameAliases: _parseChapterStringList(json['chapter_name_aliases']),
      allSuppliedChapterNames: _parseChapterStringList(
        json['all_supplied_chapter_names'],
      ),
      headingGroups: groups,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'act_code': actCode,
      'chapter_number': chapterNumber,
      'heading_en': headingEn,
      'heading_te': headingTe,
      if (chapterOrder != null) 'chapter_order': chapterOrder,
      if (source != null) 'source': source,
      if (totalSections != null) 'total_sections': totalSections,
      if (sectionRange != null) 'section_range': sectionRange,
      if (chapterNumberSupplied.isNotEmpty)
        'chapter_number_supplied': chapterNumberSupplied,
      if (chapterNameAliases.isNotEmpty)
        'chapter_name_aliases': chapterNameAliases,
      if (allSuppliedChapterNames.isNotEmpty)
        'all_supplied_chapter_names': allSuppliedChapterNames,
      if (headingGroups.isNotEmpty)
        'heading_groups': headingGroups.map((g) => g.toJson()).toList(),
    };
  }
}

/// Detailed chapter representation including all contained statutory sections,
/// matching `GET /chapters/{chapter_number}?act={act}`.
class ChapterDetail extends ChapterSummary {
  final List<BnsSectionSummary> sections;

  const ChapterDetail({
    required super.actCode,
    required super.chapterNumber,
    required super.headingEn,
    super.headingTe = '',
    super.chapterOrder,
    super.source,
    super.totalSections,
    super.sectionRange,
    super.chapterNumberSupplied = '',
    super.chapterNameAliases = const [],
    super.allSuppliedChapterNames = const [],
    super.headingGroups = const [],
    required this.sections,
  });

  factory ChapterDetail.fromJson(Map<String, dynamic> json) {
    final summary = ChapterSummary.fromJson(json);

    final rawSections = json['sections'];
    final List<BnsSectionSummary> sectionsList;
    if (rawSections is List) {
      sectionsList = rawSections
          .map(
            (item) => BnsSectionSummary.fromJson(item as Map<String, dynamic>),
          )
          .toList();
    } else {
      sectionsList = const [];
    }

    // Determine section range if not provided
    String? computedRange = summary.sectionRange;
    if ((computedRange == null || computedRange.isEmpty) &&
        sectionsList.isNotEmpty) {
      final first = sectionsList.first.sectionNumber;
      final last = sectionsList.last.sectionNumber;
      if (first == last) {
        computedRange = 'Section $first';
      } else {
        computedRange = 'Sections $first–$last';
      }
    }

    return ChapterDetail(
      actCode: summary.actCode,
      chapterNumber: summary.chapterNumber,
      headingEn: summary.headingEn,
      headingTe: summary.headingTe,
      chapterOrder: summary.chapterOrder,
      source: summary.source,
      totalSections: json['total_sections'] as int? ?? sectionsList.length,
      sectionRange: computedRange,
      chapterNumberSupplied: summary.chapterNumberSupplied,
      chapterNameAliases: summary.chapterNameAliases,
      allSuppliedChapterNames: summary.allSuppliedChapterNames,
      headingGroups: summary.headingGroups,
      sections: sectionsList,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['sections'] = sections.map((s) => s.toJson()).toList();
    return map;
  }
}

/// Response container for `GET /chapters/?act={act}`.
class ChaptersListResponse {
  final String act;
  final int total;
  final List<ChapterSummary> chapters;

  const ChaptersListResponse({
    required this.act,
    required this.total,
    required this.chapters,
  });

  factory ChaptersListResponse.fromJson(Map<String, dynamic> json) {
    final rawChapters = json['chapters'];
    if (rawChapters is! List) {
      throw const MalformedResponseException(
        'Field "chapters" must be a JSON array',
      );
    }

    final list = rawChapters
        .map((c) => ChapterSummary.fromJson(c as Map<String, dynamic>))
        .toList();

    return ChaptersListResponse(
      act: json['act'] as String? ?? 'bns',
      total: json['total'] as int? ?? list.length,
      chapters: list,
    );
  }
}
