import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/section_heading.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../models/bookmarked_section.dart';

/// Animated bookmark card with entrance and smooth collapse-on-removal.
class BookmarkCard extends StatelessWidget {
  const BookmarkCard({
    super.key,
    required this.isDark,
    required this.bookmark,
    required this.onTap,
    required this.onRemove,
  });

  final bool isDark;
  final BookmarkedSection bookmark;
  final VoidCallback onTap;
  final Future<void> Function() onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actPrefix = bookmark.actCode.trim().toUpperCase();
    final headingText = bookmark.headingEn.trim().isNotEmpty
        ? displaySectionHeading(bookmark.headingEn)
        : 'Section ${bookmark.sectionNumber}';

    return AnimatedBookmarkItem(
      key: ValueKey('bm_${bookmark.actCode}_${bookmark.sectionNumber}'),
      onRemove: onRemove,
      builder: (context, remove, removing) => EditorialCard(
        key: Key('saved_card_${bookmark.actCode}_${bookmark.sectionNumber}'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
        borderRadius: 8,
        borderWidth: 0.85,
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 48,
              child: Text(
                bookmark.sectionNumber.toString(),
                maxLines: 1,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displaySerifFamily,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.antiqueGold,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headingText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.legalNavy,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    actPrefix,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: Key(
                'remove_bookmark_${bookmark.actCode}_${bookmark.sectionNumber}',
              ),
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  removing
                      ? Icons.bookmark_border_rounded
                      : Icons.bookmark_rounded,
                  key: ValueKey(removing),
                  size: 23,
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.champagneGoldSolid,
                ),
              ),
              tooltip: 'Remove $actPrefix Section ${bookmark.sectionNumber}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: removing ? null : remove,
            ),
          ],
        ),
      ),
    );
  }
}

/// Bookmark card with an entrance and an animated removal: the icon turns to
/// an outline, then the row fades and collapses before it is really removed.
class AnimatedBookmarkItem extends StatefulWidget {
  const AnimatedBookmarkItem({
    super.key,
    required this.onRemove,
    required this.builder,
  });

  final Future<void> Function() onRemove;
  final Widget Function(
    BuildContext context,
    VoidCallback remove,
    bool removing,
  )
  builder;

  @override
  State<AnimatedBookmarkItem> createState() => _AnimatedBookmarkItemState();
}

class _AnimatedBookmarkItemState extends State<AnimatedBookmarkItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  bool _removing = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  Future<void> _remove() async {
    if (_removing) return;
    setState(() => _removing = true);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!reduced) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      await _c.reverse();
      if (!mounted) return;
    }
    await widget.onRemove();
    if (!mounted) return;
    // Only reached when removal failed (a removed row is no longer built).
    setState(() => _removing = false);
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic);
    return SizeTransition(
      sizeFactor: t,
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(
        opacity: t,
        child: widget.builder(context, _remove, _removing),
      ),
    );
  }
}
