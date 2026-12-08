import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../sections/models/law_metadata.dart';

/// Reference-driven Legislation Information Panel displayed on Explore Laws.
/// Features the State Emblem of India engraving panel on the left, serif law
/// headline, enactment & replacement metadata, scope description, and an
/// integrated 3-column statistics bar (Chapters | Sections | Languages).
class LawBanner extends StatelessWidget {
  final LawMetadata law;

  const LawBanner({
    super.key,
    required this.law,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return EditorialCard(
      key: Key('law_banner_${law.actCode}'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      borderRadius: 16,
      borderColor:
          isDark ? AppColors.darkBorder : AppColors.champagneBorder,
      borderWidth: 0.95,
      child: Container(
        margin: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13.5),
          border: Border.all(
            color: isDark
                ? AppColors.darkDivider.withValues(alpha: 0.7)
                : AppColors.champagneBorder.withValues(alpha: 0.42),
            width: 0.75,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 330;
              final emblemWidth = isCompact ? 68.0 : 86.0;
              final emblemHeight = isCompact ? 80.0 : 98.0;

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  isCompact ? 12 : 14,
                  14,
                  isCompact ? 12 : 16,
                  14,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Official Indian National Emblem Container
                    Container(
                      key: Key('law_emblem_${law.actCode}'),
                      width: emblemWidth,
                      height: emblemHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: isDark
                            ? null
                            : const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFFFAF3E4),
                                  Color(0xFFF3E6CB),
                                ],
                              ),
                        color: isDark ? AppColors.darkSurfaceVariant : null,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : AppColors.champagneBorder,
                          width: 0.9,
                        ),
                      ),
                      child: Center(
                        child: Image.asset(
                          'assets/images/emblem_of_india.png',
                          fit: BoxFit.contain,
                          color: isDark
                              ? AppColors.darkTextPrimary.withValues(alpha: 0.9)
                              : AppColors.legalNavy.withValues(alpha: 0.88),
                          semanticLabel: 'State Emblem of India',
                          errorBuilder: (context, _, __) => Icon(
                            Icons.account_balance_rounded,
                            size: 34,
                            color: isDark
                                ? AppColors.antiqueGoldLight
                                : AppColors.legalNavy,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: isCompact ? 12 : 15),

                    // Law Headline, Enactment & Replacement Info, Scope Summary
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            law.officialTitle,
                            style: AppTypography.legislationHeadline(
                              context,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.legalNavy,
                            ).copyWith(fontSize: isCompact ? 17.5 : 20),
                          ),
                          const SizedBox(height: 7),
                          if (constraints.maxWidth >= 460)
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 12.5,
                                  color: isDark
                                      ? AppColors.antiqueGoldLight
                                      : AppColors.champagneGoldText,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Enacted: ${law.enactmentYear}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.bodyText,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    '|',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? AppColors.darkBorder
                                          : AppColors.champagneBorder,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.sync_alt_rounded,
                                  size: 13,
                                  color: isDark
                                      ? AppColors.antiqueGoldLight
                                      : AppColors.champagneGoldText,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Replaces: ${law.replacedAct}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11.8,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.bodyText,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 12.5,
                                  color: isDark
                                      ? AppColors.antiqueGoldLight
                                      : AppColors.champagneGoldText,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Enacted: ${law.enactmentYear}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.bodyText,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1.5),
                                  child: Icon(
                                    Icons.sync_alt_rounded,
                                    size: 13,
                                    color: isDark
                                        ? AppColors.antiqueGoldLight
                                        : AppColors.champagneGoldText,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'Replaces: ${law.replacedAct}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11.8,
                                      fontWeight: FontWeight.w600,
                                      height: 1.25,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.bodyText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            law.description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 12.8,
                              height: 1.42,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // Warm Cream Integrated 3-Column Statistics Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceVariant.withValues(alpha: 0.72)
                  : AppColors.editorialPanelFooter,
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? AppColors.darkDivider
                      : AppColors.subtleOutlineLight,
                  width: 0.9,
                ),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    flex: 9,
                    child: Semantics(
                      label: '${law.totalChapters} Chapters',
                      child: _buildStatBlock(
                        icon: Icons.menu_book_rounded,
                        primary: '${law.totalChapters}',
                        secondary: 'Chapters',
                        isDark: isDark,
                      ),
                    ),
                  ),
                  _buildVerticalHairline(isDark),
                  Expanded(
                    flex: 9,
                    child: Semantics(
                      label: '${law.totalSections} Sections',
                      child: _buildStatBlock(
                        icon: Icons.article_outlined,
                        primary: '${law.totalSections}',
                        secondary: 'Sections',
                        isDark: isDark,
                      ),
                    ),
                  ),
                  _buildVerticalHairline(isDark),
                  Expanded(
                    flex: 13,
                    child: Semantics(
                      label: law.hasTelugu
                          ? 'Languages: Telugu & English'
                          : 'Languages: English Only',
                      child: _buildStatBlock(
                        icon: Icons.language_outlined,
                        primary: 'Languages',
                        secondary:
                            law.hasTelugu ? 'Telugu & English' : 'English Only',
                        isDark: isDark,
                        smallPrimary: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildVerticalHairline(bool isDark) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 2),
      color: isDark
          ? AppColors.darkBorder
          : AppColors.champagneBorder.withValues(alpha: 0.7),
    );
  }

  Widget _buildStatBlock({
    required IconData icon,
    required String primary,
    required String secondary,
    required bool isDark,
    bool smallPrimary = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              icon,
              size: 16,
              color: isDark
                  ? AppColors.antiqueGoldLight
                  : AppColors.legalNavy.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  primary,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: smallPrimary
                        ? null
                        : AppTypography.displaySerifFamily,
                    fontSize: smallPrimary ? 12.5 : 15,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.legalNavy,
                    fontFamilyFallback: AppTypography.editorialSerifFallbacks,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  secondary,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.bodyText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
