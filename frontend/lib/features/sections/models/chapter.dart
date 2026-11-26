import '../../../core/network/api_exceptions.dart';
import 'bns_section.dart';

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

  const ChapterSummary({
    required this.actCode,
    required this.chapterNumber,
    required this.headingEn,
    this.headingTe = '',
    this.chapterOrder,
    this.source,
    this.totalSections,
    this.sectionRange,
  });

  /// Displays formatted chapter title e.g. "Chapter I: Preliminary" or "Chapter 1: Preliminary".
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

    return ChapterSummary(
      actCode: json['act_code'] as String? ?? 'bns',
      chapterNumber: chapterNum,
      headingEn: json['heading_en'] as String? ?? '',
      headingTe: json['heading_te'] as String? ?? '',
      chapterOrder: json['chapter_order'] as int?,
      source: json['source'] as String?,
      totalSections: json['total_sections'] as int?,
      sectionRange: json['section_range'] as String?,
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
    required this.sections,
  });

  factory ChapterDetail.fromJson(Map<String, dynamic> json) {
    final summary = ChapterSummary.fromJson(json);

    final rawSections = json['sections'];
    final List<BnsSectionSummary> sectionsList;
    if (rawSections is List) {
      sectionsList = rawSections
          .map((item) => BnsSectionSummary.fromJson(item as Map<String, dynamic>))
          .toList();
    } else {
      sectionsList = const [];
    }

    // Determine section range if not provided
    String? computedRange = summary.sectionRange;
    if ((computedRange == null || computedRange.isEmpty) && sectionsList.isNotEmpty) {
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

