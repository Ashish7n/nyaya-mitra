import '../../sections/models/legal_section.dart';

/// Lightweight representation of a recently viewed statute section across BNS, BNSS, and BSA.
///
/// Encapsulates the metadata necessary to display recent history on the Home screen
/// and revisit sections without contacting the backend.
/// Complete statutory provision text is intentionally omitted to conserve local storage.
class HistoryItem {
  /// Statute identifier: 'bns', 'bnss', or 'bsa'.
  final String actCode;

  /// Unique section number representing the stable identifier within the statute.
  final dynamic sectionNumber;

  /// Chapter number within the statute, where available.
  final dynamic chapterNumber;

  /// Statutory heading in English.
  final String headingEn;

  /// Statutory heading in Telugu, if available.
  final String? headingTe;

  /// Timestamp recording when this section was last viewed.
  final DateTime lastViewedAt;

  const HistoryItem({
    this.actCode = 'bns',
    required this.sectionNumber,
    this.chapterNumber,
    required this.headingEn,
    this.headingTe,
    required this.lastViewedAt,
  });

  /// Factory constructor to create a history item directly from a loaded [BnsSectionDetail].
  factory HistoryItem.fromDetail(
    BnsSectionDetail detail, {
    String? actCode,
    DateTime? lastViewedAt,
  }) {
    final te = detail.headingTe.trim();
    final rawAct = (actCode ?? detail.actCode ?? 'bns').trim().toLowerCase();
    final resolvedAct = rawAct.isNotEmpty ? rawAct : 'bns';

    return HistoryItem(
      actCode: resolvedAct,
      sectionNumber: detail.sectionNumber,
      chapterNumber: detail.chapterNumber,
      headingEn: detail.headingEn.trim(),
      headingTe: te.isNotEmpty ? te : null,
      lastViewedAt: lastViewedAt ?? DateTime.now(),
    );
  }

  /// Factory constructor to create a history item from a [BnsSectionSummary].
  factory HistoryItem.fromSummary(
    BnsSectionSummary summary, {
    String? actCode,
    DateTime? lastViewedAt,
  }) {
    final te = summary.headingTe.trim();
    final rawAct = (actCode ?? summary.actCode ?? 'bns').trim().toLowerCase();
    final resolvedAct = rawAct.isNotEmpty ? rawAct : 'bns';

    return HistoryItem(
      actCode: resolvedAct,
      sectionNumber: summary.sectionNumber,
      headingEn: summary.headingEn.trim(),
      headingTe: te.isNotEmpty ? te : null,
      lastViewedAt: lastViewedAt ?? DateTime.now(),
    );
  }

  /// Deserializes a [HistoryItem] from a JSON map.
  ///
  /// Throws [FormatException] if required fields are missing, empty, or malformed.
  /// Backward compatible: falls back to 'bns' when 'act_code' is missing.
  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    final rawNumber = json['section_number'];
    if (rawNumber == null) {
      throw const FormatException('Missing required field: section_number');
    }
    final dynamic number;
    if (rawNumber is int) {
      number = rawNumber;
    } else {
      final str = rawNumber.toString().trim();
      if (str.isEmpty || !RegExp(r'^\d+[a-zA-Z]*$').hasMatch(str)) {
        throw FormatException('Invalid section_number: $rawNumber');
      }
      final parsedInt = int.tryParse(str);
      number = parsedInt ?? str;
    }

    final rawHeadingEn = json['heading_en'];
    if (rawHeadingEn == null ||
        rawHeadingEn is! String ||
        rawHeadingEn.trim().isEmpty) {
      throw const FormatException(
        'Missing or empty required field: heading_en',
      );
    }

    final rawHeadingTe = json['heading_te'];
    String? headingTe;
    if (rawHeadingTe is String && rawHeadingTe.trim().isNotEmpty) {
      headingTe = rawHeadingTe.trim();
    }

    final rawLastViewedAt = json['last_viewed_at'];
    if (rawLastViewedAt == null) {
      throw const FormatException('Missing required field: last_viewed_at');
    }
    final DateTime lastViewedAt;
    if (rawLastViewedAt is String) {
      final parsed = DateTime.tryParse(rawLastViewedAt);
      if (parsed == null) {
        throw FormatException(
          'Invalid date format for last_viewed_at: $rawLastViewedAt',
        );
      }
      lastViewedAt = parsed;
    } else {
      throw FormatException(
        'Invalid type for last_viewed_at: $rawLastViewedAt',
      );
    }

    final rawAct = json['act_code'];
    final String actCode;
    if (rawAct is String && rawAct.trim().isNotEmpty) {
      actCode = rawAct.trim().toLowerCase();
    } else {
      // Legacy records defaulted to 'bns'
      actCode = 'bns';
    }

    final chapterNumber = json['chapter_number'];

    return HistoryItem(
      actCode: actCode,
      sectionNumber: number,
      chapterNumber: chapterNumber,
      headingEn: rawHeadingEn.trim(),
      headingTe: headingTe,
      lastViewedAt: lastViewedAt,
    );
  }

  /// Serializes the history item metadata to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      'act_code': actCode,
      'section_number': sectionNumber,
      if (chapterNumber != null) 'chapter_number': chapterNumber,
      'heading_en': headingEn,
      if (headingTe != null && headingTe!.trim().isNotEmpty)
        'heading_te': headingTe!.trim(),
      'last_viewed_at': lastViewedAt.toIso8601String(),
    };
  }

  /// Checks if this item matches a given [act] and [sec].
  bool matches(String act, dynamic sec) {
    return actCode.toLowerCase() == act.trim().toLowerCase() &&
        sectionNumber.toString().trim() == sec.toString().trim();
  }

  /// Returns the heading in the requested language ('te' or 'en').
  /// Falls back to English if Telugu content is unavailable.
  String getHeading(String language) {
    if (language.toLowerCase() == 'te' &&
        headingTe != null &&
        headingTe!.trim().isNotEmpty) {
      return headingTe!;
    }
    return headingEn;
  }

  /// True if a non-empty Telugu heading is available.
  bool get hasTelugu => headingTe != null && headingTe!.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HistoryItem &&
          runtimeType == other.runtimeType &&
          actCode == other.actCode &&
          sectionNumber == other.sectionNumber &&
          chapterNumber == other.chapterNumber &&
          headingEn == other.headingEn &&
          headingTe == other.headingTe &&
          lastViewedAt.isAtSameMomentAs(other.lastViewedAt);

  @override
  int get hashCode =>
      actCode.hashCode ^
      sectionNumber.hashCode ^
      chapterNumber.hashCode ^
      headingEn.hashCode ^
      headingTe.hashCode ^
      lastViewedAt.millisecondsSinceEpoch.hashCode;

  @override
  String toString() =>
      'HistoryItem($actCode Section$sectionNumber, ch: $chapterNumber, headingEn: "$headingEn", headingTe: "$headingTe", lastViewedAt: $lastViewedAt)';
}
