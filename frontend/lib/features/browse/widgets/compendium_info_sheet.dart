import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../sections/models/law_metadata.dart';

/// Displays an informational bottom sheet describing the three Bharatiya Criminal Codes.
void showCompendiumInfoSheet(BuildContext context, LawMetadata activeLaw) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) =>
                      AppColors.richGoldGradient.createShader(bounds),
                  child: const Icon(
                    Icons.balance_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Nyaya Mitra Statutory Compendium',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.legislationHeadline(
                      sheetCtx,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.legalNavy,
                    ).copyWith(fontSize: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Browse the three Bharatiya Criminal Codes (BNS, BNSS, BSA) with verified statutory headings, bilingual BNS Telugu provisions, and exact section-number search.',
              style: Theme.of(sheetCtx).textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.bodyText,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Currently viewing: ${activeLaw.officialTitle} (${activeLaw.totalChapters} Chapters · ${activeLaw.totalSections} Sections)',
              style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.champagneGoldText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
