import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/section_heading.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../../shared/widgets/law_label_badge.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/models/legal_section.dart';

/// Card displaying a single statutory search result with highlighted query matches.
class ExploreSearchResultCard extends StatelessWidget {
  const ExploreSearchResultCard({
    super.key,
    required this.isDark,
    required this.activeLaw,
    required this.section,
    required this.query,
    required this.onTap,
  });

  final bool isDark;
  final LawMetadata activeLaw;
  final BnsSectionSummary section;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chapterTitle = section.displayChapterTitle;
    final snippet = _extractNonKeywordSnippet(section, query);

    return EditorialCard(
      key: Key('search_result_${activeLaw.actCode}_${section.sectionNumber}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderRadius: 12,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LawLabelBadge(actCode: activeLaw.shortName),
                    SectionNumberPill(sectionNumber: section.sectionNumber),
                    if (chapterTitle.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          chapterTitle,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _HighlightedText(
                  text: section.headingEn.trim().isNotEmpty
                      ? displaySectionHeading(section.headingEn)
                      : 'Section ${section.sectionNumber}',
                  query: query,
                  baseStyle:
                      theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.legalNavy,
                        height: 1.35,
                      ) ??
                      const TextStyle(),
                  isDark: isDark,
                ),
                if (snippet != null && snippet.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  _HighlightedText(
                    text: snippet,
                    query: query,
                    maxLines: 2,
                    baseStyle:
                        theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          height: 1.4,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ) ??
                        const TextStyle(),
                    isDark: isDark,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
          ),
        ],
      ),
    );
  }

  /// Extracts a brief context snippet strictly from displayed non-keyword fields.
  /// Never exposes internal keywords.
  static String? _extractNonKeywordSnippet(
    BnsSectionSummary section,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return null;

    if (section.headingEn.toLowerCase().contains(q)) {
      return null;
    }

    for (final candidate in [
      section.headingTe.trim(),
      section.chapterNameTe.trim(),
      section.textEn.trim(),
      section.textTe.trim(),
    ]) {
      if (candidate.isEmpty) continue;
      final idx = candidate.toLowerCase().indexOf(q);
      if (idx >= 0) {
        if (candidate.length <= 120) return candidate;
        final start = idx > 36 ? idx - 36 : 0;
        final end = (start + 120) < candidate.length
            ? start + 120
            : candidate.length;
        final prefix = start > 0 ? '...' : '';
        final suffix = end < candidate.length ? '...' : '';
        return '$prefix${candidate.substring(start, end).trim()}$suffix';
      }
    }
    return null;
  }
}

class _HighlightedText extends StatelessWidget {
  const _HighlightedText({
    required this.text,
    required this.query,
    required this.baseStyle,
    required this.isDark,
    this.maxLines,
  });

  final String text;
  final String query;
  final TextStyle baseStyle;
  final bool isDark;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        overflow: maxLines != null ? TextOverflow.ellipsis : null,
      );
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = q.toLowerCase();
    final matchIndex = lowerText.indexOf(lowerQuery);
    if (matchIndex < 0) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        overflow: maxLines != null ? TextOverflow.ellipsis : null,
      );
    }

    final matchEnd = matchIndex + q.length;
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (matchIndex > 0) TextSpan(text: text.substring(0, matchIndex)),
          TextSpan(
            text: text.substring(matchIndex, matchEnd),
            style: baseStyle.copyWith(
              backgroundColor: isDark
                  ? AppColors.antiqueGold.withValues(alpha: 0.35)
                  : AppColors.champagneTint,
              color: isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (matchEnd < text.length) TextSpan(text: text.substring(matchEnd)),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip,
    );
  }
}
