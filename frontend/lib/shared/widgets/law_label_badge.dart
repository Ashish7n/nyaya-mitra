import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Compact warm cream/navy statute label badge displaying 'BNS', 'BNSS', or 'BSA'.
class LawLabelBadge extends StatelessWidget {
  final String actCode;
  final bool subtle;

  const LawLabelBadge({super.key, required this.actCode, this.subtle = true});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = actCode.trim().isNotEmpty
        ? actCode.trim().toUpperCase()
        : 'BNS';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: (!subtle || isDark) ? null : AppColors.warmSandGradient,
        color: subtle
            ? (isDark ? AppColors.champagneTintDark : null)
            : (isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.bodySerifFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: subtle
              ? (isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy)
              : (isDark ? AppColors.darkBackground : AppColors.white),
          fontFamilyFallback: AppTypography.editorialSerifFallbacks,
        ),
      ),
    );
  }
}

/// Warm sand-gold statutory section index badge (e.g. "S. 1" or "BNS S. 1").
class SectionNumberPill extends StatelessWidget {
  final dynamic sectionNumber;
  final String? prefix;

  const SectionNumberPill({
    super.key,
    required this.sectionNumber,
    this.prefix,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayText = (prefix != null && prefix!.trim().isNotEmpty)
        ? '${prefix!.trim()} S. $sectionNumber'
        : 'S. $sectionNumber';

    return Container(
      constraints: const BoxConstraints(minWidth: 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: isDark ? null : AppColors.warmSandGradient,
        color: isDark ? AppColors.darkSurfaceVariant : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        displayText,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTypography.bodySerifFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy,
          fontFamilyFallback: AppTypography.editorialSerifFallbacks,
        ),
      ),
    );
  }
}
