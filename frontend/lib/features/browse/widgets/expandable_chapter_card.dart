import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../sections/models/bns_section.dart';
import '../../sections/models/chapter.dart';

/// Expandable accordion card for displaying a statute chapter and its contained sections.
/// Adheres strictly to legal ordering, displays official chapter titles, and collapses
/// when other chapters are expanded.
class ExpandableChapterCard extends StatelessWidget {
  final ChapterSummary chapter;
  final bool isExpanded;
  final bool isLoadingSections;
  final List<BnsSectionSummary>? sections;
  final VoidCallback onToggle;
  final void Function(dynamic sectionNumber) onSectionTap;

  const ExpandableChapterCard({
    super.key,
    required this.chapter,
    required this.isExpanded,
    this.isLoadingSections = false,
    this.sections,
    required this.onToggle,
    required this.onSectionTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final rangeText = chapter.sectionRange ??
        (sections != null && sections!.isNotEmpty
            ? (sections!.first.sectionNumber == sections!.last.sectionNumber
                ? 'Section ${sections!.first.sectionNumber}'
                : 'Sections ${sections!.first.sectionNumber}–${sections!.last.sectionNumber}')
            : (chapter.totalSections != null
                ? '${chapter.totalSections} Sections'
                : ''));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpanded
              ? (isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold)
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: isExpanded ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header tile
          InkWell(
            key: Key('chapter_card_${chapter.chapterNumber}'),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chapter ${chapter.chapterNumber}: ${chapter.headingEn}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.legalNavy,
                            height: 1.3,
                          ),
                        ),
                        if (rangeText.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            '($rangeText)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Expand/collapse chevron icon
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.antiqueGold,
                    size: 26,
                  ),
                ],
              ),
            ),
          ),

          // Expanded section rows
          if (isExpanded) ...[
            const Divider(height: 1),
            if (isLoadingSections)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.antiqueGold,
                    ),
                  ),
                ),
              )
            else if (sections == null || sections!.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Text(
                  'No provisions recorded for this chapter.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                    color: isDark
                        ? AppColors.darkTextMuted
                        : AppColors.lightTextMuted,
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: sections!.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
                ),
                itemBuilder: (context, index) {
                  final section = sections![index];
                  return _buildSectionRow(context, section, isDark);
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionRow(
    BuildContext context,
    BnsSectionSummary section,
    bool isDark,
  ) {
    return InkWell(
      key: Key('chapter_${chapter.chapterNumber}_section_${section.sectionNumber}'),
      onTap: () => onSectionTap(section.sectionNumber),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section pill/tag
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.lightSurfaceVariant),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '§ ${section.sectionNumber}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: AppColors.antiqueGold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Section heading
            Expanded(
              child: Text(
                section.headingEn,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.bodyText,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Right arrow
            Icon(
              Icons.chevron_right,
              size: 18,
              color: isDark
                  ? AppColors.darkTextMuted
                  : AppColors.lightTextMuted,
            ),
          ],
        ),
      ),
    );
  }
}

