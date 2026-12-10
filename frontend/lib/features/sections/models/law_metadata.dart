import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Structured metadata describing one of the three criminal statutes supported by Nyaya Mitra.
class LawMetadata {
  final String actCode;
  final String shortName;
  final String officialTitle;
  final int enactmentYear;
  final String subtitle;
  final String replacedAct;
  final String description;
  final int totalChapters;
  final int totalSections;
  final bool hasTelugu;
  final Color cardBackgroundColor;
  final Color cardTextColor;
  final Color cardSubtextColor;
  final Color cardArrowColor;
  final Color cardArrowBgColor;

  const LawMetadata({
    required this.actCode,
    required this.shortName,
    required this.officialTitle,
    required this.enactmentYear,
    required this.subtitle,
    required this.replacedAct,
    required this.description,
    required this.totalChapters,
    required this.totalSections,
    required this.hasTelugu,
    required this.cardBackgroundColor,
    required this.cardTextColor,
    required this.cardSubtextColor,
    required this.cardArrowColor,
    required this.cardArrowBgColor,
  });

  /// Formatted statistics e.g. "20 Chapters · 358 Sections".
  String get statsText => '$totalChapters Chapters · $totalSections Sections';

  /// Predefined metadata for Bharatiya Nyaya Sanhita (BNS).
  static const LawMetadata bns = LawMetadata(
    actCode: 'bns',
    shortName: 'BNS',
    officialTitle: 'Bharatiya Nyaya Sanhita, 2023',
    enactmentYear: 2023,
    subtitle: 'Indian Penal Code replacement',
    replacedAct: 'Indian Penal Code, 1860',
    description:
        "India's substantive criminal law dealing with offences and punishments.",
    totalChapters: 20,
    totalSections: 358,
    hasTelugu: true,
    cardBackgroundColor: AppColors.legalNavy,
    cardTextColor: AppColors.white,
    cardSubtextColor: Color(0xFFC0CCDA),
    cardArrowColor: AppColors.legalNavy,
    cardArrowBgColor: AppColors.antiqueGold,
  );

  /// Predefined metadata for Bharatiya Nagarik Suraksha Sanhita (BNSS).
  static const LawMetadata bnss = LawMetadata(
    actCode: 'bnss',
    shortName: 'BNSS',
    officialTitle: 'Bharatiya Nagarik Suraksha Sanhita, 2023',
    enactmentYear: 2023,
    subtitle: 'Criminal Procedure Code replacement',
    replacedAct: 'Code of Criminal Procedure, 1973',
    description:
        'Legislation governing criminal procedure and the administration of criminal justice.',
    totalChapters: 39,
    totalSections: 531,
    hasTelugu: false,
    cardBackgroundColor: Color(0xFFD4A346),
    cardTextColor: AppColors.legalNavy,
    cardSubtextColor: Color(0xFF2C3E50),
    cardArrowColor: AppColors.white,
    cardArrowBgColor: AppColors.legalNavy,
  );

  /// Predefined metadata for Bharatiya Sakshya Adhiniyam (BSA).
  static const LawMetadata bsa = LawMetadata(
    actCode: 'bsa',
    shortName: 'BSA',
    officialTitle: 'Bharatiya Sakshya Adhiniyam, 2023',
    enactmentYear: 2023,
    subtitle: 'Indian Evidence Act replacement',
    replacedAct: 'Indian Evidence Act, 1872',
    description: 'Legislation governing evidence in judicial proceedings.',
    totalChapters: 12,
    totalSections: 170,
    hasTelugu: false,
    cardBackgroundColor: Color(0xFFF4EFE6),
    cardTextColor: AppColors.legalNavy,
    cardSubtextColor: Color(0xFF5A687C),
    cardArrowColor: AppColors.white,
    cardArrowBgColor: AppColors.legalNavy,
  );

  /// Complete list of all three integrated statutes in official order.
  static const List<LawMetadata> allLaws = [bns, bnss, bsa];

  /// Finds metadata for a specific act code, defaulting to BNS.
  static LawMetadata forAct(String actCode) {
    final clean = actCode.trim().toLowerCase();
    for (final law in allLaws) {
      if (law.actCode == clean) return law;
    }
    return bns;
  }
}
