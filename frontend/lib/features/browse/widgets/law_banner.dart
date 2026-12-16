import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/entrance_slide.dart';
import '../../../shared/widgets/typewriter_text.dart';
import '../../sections/models/law_metadata.dart';

/// Law information card. Identical layout for BNS, BNSS and BSA; only the
/// data changes.
class LawBanner extends StatelessWidget {
  final LawMetadata law;

  const LawBanner({super.key, required this.law});

  // Same for all three laws; not stored in LawMetadata yet. Verify against
  // the official notification.
  static const String _inForce = '1 July 2024';

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFFFBF8F1);
    const sub = Color(0xFFDCE2EC);
    const label = Color(0xFFC5CEDC);
    const font = AppTypography.displaySerifFamily;

    Widget fact(String k, String v, {bool telugu = false}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFF3A4A66))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 0),
          TypewriterText(
            k,
            id: 'banner_${law.actCode}_lbl_$k',
            style: const TextStyle(
              fontFamily: font,
              fontSize: 12,
              color: label,
            ),
          ),
          const SizedBox(height: 6),
          TypewriterText(
            v,
            id: 'banner_${law.actCode}_$k',
            style: const TextStyle(
              fontFamily: font,
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: fg,
              fontFamilyFallback: AppTypography.fontFallbacks,
            ),
          ),
        ],
      ),
    );

    Widget stat(int n, String k) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TypewriterText(
            '$n',
            id: 'banner_${law.actCode}_$k',
            style: const TextStyle(
              fontFamily: font,
              fontSize: 40,
              height: 1.1,
              fontWeight: FontWeight.w900,
              color: AppColors.antiqueGold,
            ),
          ),
          TypewriterText(
            k,
            id: 'banner_${law.actCode}_lbl_$k',
            style: const TextStyle(fontFamily: font, fontSize: 13, color: fg),
          ),
        ],
      ),
    );

    return EntranceSlide(
      id: law.actCode,
      child: Container(
        key: Key('law_banner_${law.actCode}'),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
        decoration: BoxDecoration(
          color: AppColors.legalNavy,
          borderRadius: BorderRadius.circular(12),
          border: const Border(
            top: BorderSide(color: AppColors.antiqueGold, width: 6),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TypewriterText(
              law.shortName,
              id: 'banner_${law.actCode}_name',
              style: const TextStyle(
                fontFamily: font,
                fontSize: 44,
                height: 1.1,
                letterSpacing: -1,
                fontWeight: FontWeight.w900,
                color: AppColors.antiqueGold,
              ),
            ),
            const SizedBox(height: 10),
            TypewriterText(
              law.officialTitle,
              id: 'banner_${law.actCode}_title',
              delay: const Duration(milliseconds: 160),
              style: const TextStyle(
                fontFamily: font,
                fontSize: 22,
                height: 1.3,
                fontWeight: FontWeight.w900,
                color: fg,
              ),
            ),
            const SizedBox(height: 12),
            TypewriterText(
              law.description,
              id: 'banner_${law.actCode}_desc',
              delay: const Duration(milliseconds: 300),
              style: const TextStyle(
                fontFamily: font,
                fontSize: 14,
                height: 1.7,
                color: sub,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                stat(law.totalChapters, 'Chapters'),
                stat(law.totalSections, 'Sections'),
              ],
            ),
            const SizedBox(height: 22),
            fact('Replaces', law.replacedAct),
            fact('In force from', _inForce),
            fact(
              'Section text',
              law.hasTelugu ? 'English and తెలుగు' : 'English',
            ),
          ],
        ),
      ),
    );
  }
}
