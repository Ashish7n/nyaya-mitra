import '../../sections/models/legal_section.dart';

/// Canonical law group ordering for bookmarks and statute sections.
const List<String> kStatuteGroupOrder = ['bns', 'bnss', 'bsa'];

(int, String) _splitSectionId(dynamic rawValue) {
  final str = rawValue.toString().trim();
  final match = RegExp(r'^(\d+)(.*)$').firstMatch(str);
  if (match != null) {
    final numPart = int.tryParse(match.group(1) ?? '') ?? 0;
    final suffixPart = (match.group(2) ?? '').trim().toUpperCase();
    return (numPart, suffixPart);
  }
  return (0, str.toUpperCase());
}

/// Numeric-first comparator for section identifiers (e.g. 5 < 15 < 103 < 107A < 325).
int compareSectionIdentifiers(dynamic a, dynamic b) {
  final (numA, sufA) = _splitSectionId(a);
  final (numB, sufB) = _splitSectionId(b);
  final numCmp = numA.compareTo(numB);
  if (numCmp != 0) return numCmp;
  return sufA.compareTo(sufB);
}

/// Lightweight representation of a bookmarked statutory section across BNS, BNSS, and BSA.
///
/// Encapsulates the metadata necessary to display bookmarks locally in the Bookmarks
/// screen and verify bookmark status in Section Details without contacting the backend.
/// Complete statutory provision text is intentionally omitted to conserve local storage.
class BookmarkedSection {
  /// Statute identifier: 'bns', 'bnss', or 'bsa'.
  final String actCode;

  /// Unique section number representing the stable identifier within the statute.
  final dynamic sectionNumber;

  /// Statutory heading in English.
  final String headingEn;

  /// Statutory heading in Telugu, if available.
  final String? headingTe;

  /// Timestamp recording when this section was bookmarked.
  final DateTime bookmarkedAt;

  const BookmarkedSection({
    this.actCode = 'bns',
    required this.sectionNumber,
    required this.headingEn,
    this.headingTe,
    required this.bookmarkedAt,
  });

  /// Factory constructor to create a bookmark directly from a loaded [BnsSectionDetail].
  factory BookmarkedSection.fromDetail(
    BnsSectionDetail detail, {
    String? actCode,
    DateTime? bookmarkedAt,
  }) {
    final te = detail.headingTe.trim();
    final rawAct = (actCode ?? detail.actCode ?? 'bns').trim().toLowerCase();
    final resolvedAct = rawAct.isNotEmpty ? rawAct : 'bns';
    return BookmarkedSection(
      actCode: resolvedAct,
      sectionNumber: detail.sectionNumber,
      headingEn: detail.headingEn.trim(),
      headingTe: te.isNotEmpty ? te : null,
      bookmarkedAt: bookmarkedAt ?? DateTime.now(),
    );
  }

  /// Factory constructor to create a bookmark from a [BnsSectionSummary].
  factory BookmarkedSection.fromSummary(
    BnsSectionSummary summary, {
    String? actCode,
    DateTime? bookmarkedAt,
  }) {
    final te = summary.headingTe.trim();
    final rawAct = (actCode ?? summary.actCode ?? 'bns').trim().toLowerCase();
    final resolvedAct = rawAct.isNotEmpty ? rawAct : 'bns';
    return BookmarkedSection(
      actCode: resolvedAct,
      sectionNumber: summary.sectionNumber,
      headingEn: summary.headingEn.trim(),
      headingTe: te.isNotEmpty ? te : null,
      bookmarkedAt: bookmarkedAt ?? DateTime.now(),
    );
  }

  /// Deserializes a [BookmarkedSection] from a JSON map.
  ///
  /// Backward compatible: defaults missing or blank 'act_code' to 'bns'.
  /// Throws [FormatException] if required fields are missing, empty, or malformed.
  factory BookmarkedSection.fromJson(Map<String, dynamic> json) {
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

    final rawBookmarkedAt = json['bookmarked_at'];
    if (rawBookmarkedAt == null) {
      throw const FormatException('Missing required field: bookmarked_at');
    }
    final DateTime bookmarkedAt;
    if (rawBookmarkedAt is String) {
      final parsed = DateTime.tryParse(rawBookmarkedAt);
      if (parsed == null) {
        throw FormatException(
          'Invalid date format for bookmarked_at: $rawBookmarkedAt',
        );
      }
      bookmarkedAt = parsed;
    } else {
      throw FormatException('Invalid type for bookmarked_at: $rawBookmarkedAt');
    }

    final rawAct = json['act_code'];
    final String resolvedAct;
    if (rawAct is String && rawAct.trim().isNotEmpty) {
      resolvedAct = rawAct.trim().toLowerCase();
    } else {
      resolvedAct = 'bns';
    }

    return BookmarkedSection(
      actCode: resolvedAct,
      sectionNumber: number,
      headingEn: rawHeadingEn.trim(),
      headingTe: headingTe,
      bookmarkedAt: bookmarkedAt,
    );
  }

  /// Serializes the bookmark metadata to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      'act_code': actCode,
      'section_number': sectionNumber,
      'heading_en': headingEn,
      if (headingTe != null && headingTe!.trim().isNotEmpty)
        'heading_te': headingTe!.trim(),
      'bookmarked_at': bookmarkedAt.toIso8601String(),
    };
  }

  /// True when this bookmark identifies the given [act] and [section].
  bool matches(String act, dynamic section) {
    return actCode.trim().toLowerCase() == act.trim().toLowerCase() &&
        sectionNumber.toString().trim().toUpperCase() ==
            section.toString().trim().toUpperCase();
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
      other is BookmarkedSection &&
          runtimeType == other.runtimeType &&
          actCode == other.actCode &&
          sectionNumber == other.sectionNumber &&
          headingEn == other.headingEn &&
          headingTe == other.headingTe &&
          bookmarkedAt.isAtSameMomentAs(other.bookmarkedAt);

  @override
  int get hashCode =>
      actCode.hashCode ^
      sectionNumber.hashCode ^
      headingEn.hashCode ^
      headingTe.hashCode ^
      bookmarkedAt.millisecondsSinceEpoch.hashCode;

  @override
  String toString() =>
      'BookmarkedSection($actCode Section$sectionNumber, headingEn: "$headingEn", headingTe: "$headingTe", bookmarkedAt: $bookmarkedAt)';
}
