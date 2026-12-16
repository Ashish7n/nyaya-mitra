import '../../../core/theme/app_motion.dart';
import '../../../core/utils/section_heading.dart';
import '../../../shared/widgets/pressable_scale.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../../shared/widgets/editorial_skeleton.dart';
import '../../../shared/widgets/law_label_badge.dart';
import '../../sections/models/legal_section.dart';
import '../../sections/models/chapter.dart';

/// Reference-driven expandable accordion card for displaying a statute chapter,
/// warm sand-gold chapter index panel, serif English title, dynamic section range
/// while collapsed, Telugu heading groups when expanded, and separated section rows.
class ExpandableChapterCard extends StatelessWidget {
  final ChapterSummary chapter;
  final ChapterDetail? chapterDetail;
  final bool isExpanded;
  final bool isLoadingSections;
  final List<BnsSectionSummary>? sections;
  final VoidCallback onToggle;
  final void Function(dynamic sectionNumber) onSectionTap;

  const ExpandableChapterCard({
    super.key,
    required this.chapter,
    this.chapterDetail,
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
    final rangeText = _resolvedSectionRange;

    return EditorialCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5.5),
      borderRadius: 8,
      borderWidth: 0.9,
      borderColor: isDark
          ? (isExpanded
                ? AppColors.antiqueGoldLight.withValues(alpha: 0.45)
                : AppColors.darkBorder)
          : AppColors.subtleOutlineLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Collapsed / Persistent Chapter Header
          InkWell(
            key: Key('chapter_card_${chapter.chapterNumber}'),
            onTap: onToggle,
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(8),
              bottom: Radius.circular(isExpanded ? 0 : 8),
            ),
            splashColor: AppColors.antiqueGold.withValues(alpha: 0.08),
            highlightColor: AppColors.antiqueGold.withValues(alpha: 0.04),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 12.5,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Warm Sand-Gold Chapter Number Square
                  Container(
                    key: Key('chapter_number_badge_${chapter.chapterNumber}'),
                    constraints: const BoxConstraints(minWidth: 40),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${chapter.chapterNumber}',
                        style: TextStyle(
                          fontFamily: AppTypography.displaySerifFamily,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isDark
                              ? AppColors.antiqueGoldLight
                              : AppColors.antiqueGold,
                          fontFamilyFallback:
                              AppTypography.editorialSerifFallbacks,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Editorial Serif Chapter Title + Persistent Dynamic Section Range
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chapter.headingEn,
                          style: AppTypography.editorialSerifHeading(
                            context,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.legalNavy,
                          ),
                        ),
                        if (rangeText.isNotEmpty) ...[
                          const SizedBox(height: 2.5),
                          Text(
                            rangeText,
                            key: Key(
                              'chapter_section_range_${chapter.chapterNumber}',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Warm Bronze Expansion Indicator
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.champagneGoldText,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Smooth Animated Expansion Content
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: isExpanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: isDark
                            ? AppColors.darkDivider
                            : AppColors.subtleOutlineLight,
                      ),
                      if (_resolvedHeadingTe.isNotEmpty)
                        _buildTeluguHeaderBlock(context, isDark),
                      _buildExpandedSectionsBody(context, theme, isDark),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  String get _resolvedSectionRange {
    final fromDetail = chapterDetail?.sectionRange?.trim() ?? '';
    if (fromDetail.isNotEmpty) return fromDetail;

    final fromSummary = chapter.sectionRange?.trim() ?? '';
    if (fromSummary.isNotEmpty) return fromSummary;

    if (sections != null && sections!.isNotEmpty) {
      final first = sections!.first.sectionNumber;
      final last = sections!.last.sectionNumber;
      return first.toString() == last.toString()
          ? 'Section $first'
          : 'Sections $first–$last';
    }

    if (chapter.totalSections != null && chapter.totalSections! > 0) {
      return '${chapter.totalSections} Sections';
    }
    return '';
  }

  String get _resolvedHeadingTe {
    final detailTe = chapterDetail?.headingTe.trim() ?? '';
    if (detailTe.isNotEmpty) return detailTe;
    return chapter.headingTe.trim();
  }

  List<String> get _resolvedAdditionalHeadingsTe {
    final detailAdditional =
        chapterDetail?.additionalTeluguHeadings ?? const <String>[];
    final rawList = detailAdditional.isNotEmpty
        ? detailAdditional
        : chapter.additionalTeluguHeadings;
    return rawList
        .map((heading) => heading.trim())
        .where((heading) => heading.isNotEmpty)
        .toList(growable: false);
  }

  List<ChapterHeadingGroup> get _resolvedHeadingGroups {
    final detailGroups =
        chapterDetail?.headingGroups ?? const <ChapterHeadingGroup>[];
    return detailGroups.isNotEmpty ? detailGroups : chapter.headingGroups;
  }

  Widget _buildTeluguHeaderBlock(BuildContext context, bool isDark) {
    final additionalHeadings = _resolvedAdditionalHeadingsTe;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      color: isDark
          ? AppColors.darkSurfaceVariant.withValues(alpha: 0.4)
          : AppColors.editorialCream,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _resolvedHeadingTe,
            key: Key('chapter_detail_heading_te_${chapter.chapterNumber}'),
            style: AppTypography.teluguHeading(
              context,
              isPrimary: true,
              color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
            ).copyWith(fontSize: 17.5, fontWeight: FontWeight.w700),
          ),
          if (additionalHeadings.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              key: Key('chapter_detail_aliases_${chapter.chapterNumber}'),
              spacing: 8,
              runSpacing: 4,
              children: additionalHeadings
                  .asMap()
                  .entries
                  .map(
                    (entry) => Text(
                      entry.value,
                      key: Key(
                        'chapter_${chapter.chapterNumber}_alias_${entry.key}',
                      ),
                      style: AppTypography.teluguHeading(
                        context,
                        isPrimary: false,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.bodyText,
                      ).copyWith(fontSize: 13.2),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpandedSectionsBody(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    if (isLoadingSections) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: EditorialSkeletonList(
          itemCount: 3,
          compact: true,
          padding: EdgeInsets.zero,
        ),
      );
    }

    if (sections == null || sections!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Text(
          'No provisions recorded for this chapter.',
          style: theme.textTheme.bodySmall?.copyWith(
            fontStyle: FontStyle.italic,
            color: isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
          ),
        ),
      );
    }

    final groups = _partitionSectionsByHeading(sections!);
    final showGroupHeaders =
        groups.length > 1 &&
        groups.every((group) => group.headingTe.trim().isNotEmpty);

    return Container(
      color: isDark
          ? AppColors.darkBackground.withValues(alpha: 0.45)
          : AppColors.editorialCream,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: showGroupHeaders
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (
                  int groupIdx = 0;
                  groupIdx < groups.length;
                  groupIdx++
                ) ...[
                  if (groupIdx > 0) const SizedBox(height: 6),
                  _buildGroupHeader(
                    context,
                    theme,
                    isDark,
                    groups[groupIdx],
                    groupIdx,
                  ),
                  const SizedBox(height: 6),
                  for (final section in groups[groupIdx].sections)
                    _buildSectionCardRow(context, section, isDark),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final section in sections!)
                  _buildSectionCardRow(context, section, isDark),
              ],
            ),
    );
  }

  List<_ChapterSectionGroup> _partitionSectionsByHeading(
    List<BnsSectionSummary> sectionList,
  ) {
    final sectionById = <String, BnsSectionSummary>{
      for (final sec in sectionList) sec.sectionNumber.toString().trim(): sec,
    };

    if (_resolvedHeadingGroups.isNotEmpty) {
      final usedIds = <String>{};
      final apiResult = <_ChapterSectionGroup>[];

      for (final apiGroup in _resolvedHeadingGroups) {
        final matched = <BnsSectionSummary>[];
        for (final numId in apiGroup.sectionNumbers) {
          final idStr = numId.toString().trim();
          final sec = sectionById[idStr];
          if (sec != null && usedIds.add(idStr)) {
            matched.add(sec);
          }
        }
        if (matched.isNotEmpty) {
          apiResult.add(
            _ChapterSectionGroup(
              headingTe: apiGroup.headingTe,
              isPrimary: apiGroup.isPrimary,
              sections: matched,
            ),
          );
        }
      }

      if (apiResult.isNotEmpty) {
        final remaining = sectionList
            .where((s) => !usedIds.contains(s.sectionNumber.toString().trim()))
            .toList();
        if (remaining.isEmpty) {
          return apiResult;
        }
      }
    }

    final buckets = <String, List<BnsSectionSummary>>{};
    for (final section in sectionList) {
      buckets.putIfAbsent(section.chapterNameTe, () => []).add(section);
    }

    final result = <_ChapterSectionGroup>[];
    int idx = 0;
    for (final entry in buckets.entries) {
      final key = entry.key;
      final isPrimary =
          idx == 0 && (key.trim().isEmpty || key.trim() == _resolvedHeadingTe);
      result.add(
        _ChapterSectionGroup(
          headingTe: key,
          isPrimary: isPrimary,
          sections: entry.value,
        ),
      );
      idx++;
    }
    return result;
  }

  Widget _buildGroupHeader(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    _ChapterSectionGroup group,
    int groupIndex,
  ) {
    final first = group.sections.first.sectionNumber;
    final last = group.sections.last.sectionNumber;
    final rangeLabel = first.toString() == last.toString()
        ? 'Section $first'
        : 'Sections $first–$last';

    return Container(
      key: Key('chapter_${chapter.chapterNumber}_group_$groupIndex'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: group.isPrimary
                  ? (isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.champagneGoldSolid)
                  : (isDark
                        ? AppColors.darkTextMuted
                        : AppColors.lightTextMuted),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              group.headingTe.trim(),
              key: Key(
                'chapter_${chapter.chapterNumber}_group_heading_$groupIndex',
              ),
              style: AppTypography.teluguHeading(
                context,
                isPrimary: group.isPrimary,
                color: group.isPrimary
                    ? (isDark ? AppColors.darkTextPrimary : AppColors.legalNavy)
                    : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.bodyText),
              ).copyWith(fontSize: group.isPrimary ? 14 : 12.8),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceVariant
                  : AppColors.champagneCreamPill,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              rangeLabel,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.legalNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCardRow(
    BuildContext context,
    BnsSectionSummary section,
    bool isDark,
  ) {
    return _SectionRowEntrance(
      child: PressableScale(
        onTap: () => onSectionTap(section.sectionNumber),
        builder: (context, pressed) => EditorialCard(
          key: Key(
            'chapter_${chapter.chapterNumber}_section_${section.sectionNumber}',
          ),
          margin: const EdgeInsets.only(bottom: 7.5),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10.5),
          borderRadius: 10,
          borderWidth: 0.85,
          borderColor: isDark
              ? AppColors.darkBorder
              : AppColors.subtleOutlineLight,
          boxShadow: isDark
              ? const []
              : const [
                  BoxShadow(
                    color: Color(0x0914243B),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Hero(
                tag: 'sec_${section.sectionNumber}',
                child: Material(
                  type: MaterialType.transparency,
                  child: SectionNumberPill(
                    sectionNumber: section.sectionNumber,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // English section heading only (never Telugu section heading or keywords)
              Expanded(
                child: Text(
                  displaySectionHeading(section.headingEn),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.legalNavy,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isDark
                    ? AppColors.darkTextMuted
                    : AppColors.lightTextMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChapterSectionGroup {
  final String headingTe;
  final bool isPrimary;
  final List<BnsSectionSummary> sections;

  const _ChapterSectionGroup({
    required this.headingTe,
    required this.isPrimary,
    required this.sections,
  });
}

/// Section rows ease in when a chapter is expanded.
class _SectionRowEntrance extends StatelessWidget {
  const _SectionRowEntrance({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 6),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
