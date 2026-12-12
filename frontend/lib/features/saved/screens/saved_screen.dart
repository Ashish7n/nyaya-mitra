import '../../../core/utils/nav_guard.dart';
import '../../../shared/widgets/entrance_slide.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../core/utils/section_heading.dart';
import '../../../shared/widgets/delayed_appear.dart';
import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../../shared/widgets/editorial_skeleton.dart';
import '../../../shared/widgets/error_view.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../bookmarks/models/bookmarked_section.dart';
import '../../browse/screens/explore_laws_screen.dart';
import '../../sections/models/law_metadata.dart';
import '../../history/controllers/history_controller.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';

/// Reference-driven Premium Editorial Bookmarks screen displaying locally
/// persisted statutory provisions grouped strictly BNS -> BNSS -> BSA inside
/// collapsible deep midnight navy group cards, sorted numerically ascending.
class SavedScreen extends StatefulWidget {
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final SectionRepository? sectionRepository;
  final LanguageController? languageController;
  final VoidCallback? onBrowsePressed;

  const SavedScreen({
    super.key,
    this.bookmarkController,
    this.historyController,
    this.sectionRepository,
    this.languageController,
    this.onBrowsePressed,
  });

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  late final BookmarkController _bookmarkController;
  late final SectionRepository _repository;
  final Set<String> _collapsedGroups = {};
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    if (widget.bookmarkController != null) {
      _bookmarkController = widget.bookmarkController!;
      _ownsController = false;
    } else {
      _bookmarkController = BookmarkController();
      _ownsController = true;
    }

    if (!_bookmarkController.isInitialized) {
      if (_ownsController) {
        _bookmarkController.initialize();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_bookmarkController.isInitialized) {
            _bookmarkController.initialize();
          }
        });
      }
    }

    _repository = widget.sectionRepository ?? SectionRepository();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _bookmarkController.dispose();
    }
    super.dispose();
  }

  Future<void> _removeBookmark(BookmarkedSection bookmark) async {
    final actPrefix = bookmark.actCode.trim().toUpperCase();
    try {
      await _bookmarkController.removeBookmarkForAct(
        bookmark.sectionNumber,
        bookmark.actCode,
      );
      if (!mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: AppColors.legalNavy,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$actPrefix Section ${bookmark.sectionNumber} removed from bookmarks',
                  style: const TextStyle(
                    color: AppColors.legalNavy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.ivory,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.error_outline,
                color: AppColors.legalNavy,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Failed to remove bookmark: $e',
                  style: const TextStyle(
                    color: AppColors.legalNavy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.ivory,
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Retry',
            textColor: AppColors.antiqueGold,
            onPressed: () => _removeBookmark(bookmark),
          ),
        ),
      );
    }
  }

  List<({String act, dynamic number})> _bookmarkSequence() {
    int n(dynamic v) => int.tryParse(v.toString()) ?? 0;
    final out = <({String act, dynamic number})>[];
    for (final act in const ['bns', 'bnss', 'bsa']) {
      final items =
          _bookmarkController.bookmarks
              .where((b) => b.actCode.trim().toLowerCase() == act)
              .toList()
            ..sort((a, b) => n(a.sectionNumber).compareTo(n(b.sectionNumber)));
      for (final b in items) {
        out.add((act: act, number: b.sectionNumber));
      }
    }
    return out;
  }

  void _openSectionDetail(BookmarkedSection bookmark) {
    final actCode = bookmark.actCode.trim().toLowerCase();
    NavGuard.push(
      context,
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: bookmark.sectionNumber,
          act: actCode,
          repository: _repository.withAct(actCode),
          bookmarkController: _bookmarkController,
          historyController: widget.historyController,
          languageController: widget.languageController,
          bookmarkSequence: _bookmarkSequence(),
        ),
      ),
    );
  }

  void _navigateToExplore() {
    if (widget.onBrowsePressed != null) {
      widget.onBrowsePressed!();
      return;
    }
    NavGuard.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExploreLawsScreen(
          repository: _repository,
          bookmarkController: _bookmarkController,
          historyController: widget.historyController,
          languageController: widget.languageController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: _bookmarkController,
      builder: (context, _) {
        final rawBookmarks = _bookmarkController.bookmarks;
        final grouped = BookmarkController.groupBookmarks(rawBookmarks);
        final totalCount = rawBookmarks.length;

        return Scaffold(
          backgroundColor: isDark
              ? AppColors.darkBackground
              : AppColors.lightBackground,
          body: SafeArea(
            bottom: false,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeroHeader(context, theme, isDark, totalCount),
                ),
                ..._buildBodySlivers(
                  context: context,
                  theme: theme,
                  isDark: isDark,
                  grouped: grouped,
                  totalCount: totalCount,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    int totalCount,
  ) {
    final semanticCount =
        '$totalCount ${totalCount == 1 ? "provision" : "provisions"} saved';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Identity Bar: Golden Scales + "Nyaya Mitra" + Bookmark Emblem
                Row(
                  children: [
                    ShaderMask(
                      shaderCallback: (bounds) =>
                          AppColors.richGoldGradient.createShader(bounds),
                      child: const Icon(
                        Icons.balance_rounded,
                        size: 24,
                        color: AppColors.legalNavy,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Nyaya Mitra',
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.brandTitle(
                          context,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.legalNavy,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.bookmark_outline_rounded,
                      size: 22,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.legalNavy,
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Editorial Title Row + Compact Dynamic Count Badge
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'My Bookmarks',
                      style: AppTypography.editorialTitle(
                        context,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.legalNavy,
                      ),
                    ),
                    Semantics(
                      label: semanticCount,
                      child: Container(
                        key: const Key('saved_count_label'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.champagneTintDark
                              : AppColors.lightSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.champagneBorder,
                            width: 0.85,
                          ),
                          boxShadow: isDark
                              ? const []
                              : const [
                                  BoxShadow(
                                    color: Color(0x0D14243B),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bookmark_outline_rounded,
                              size: 14,
                              color: isDark
                                  ? AppColors.antiqueGoldLight
                                  : AppColors.legalNavy,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$totalCount',
                              style: TextStyle(
                                fontFamily: AppTypography.bodySerifFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: isDark
                                    ? AppColors.antiqueGoldLight
                                    : AppColors.legalNavy,
                                fontFamilyFallback:
                                    AppTypography.editorialSerifFallbacks,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Your saved legal provisions',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildBodySlivers({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required Map<String, List<BookmarkedSection>> grouped,
    required int totalCount,
  }) {
    if (_bookmarkController.isLoading && !_bookmarkController.isInitialized) {
      return [
        SliverToBoxAdapter(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: const DelayedAppear(
                delay: Duration(milliseconds: 300),
                child: Padding(
                  padding: EdgeInsets.only(top: 10, bottom: 24),
                  child: BookmarkGroupsSkeleton(),
                ),
              ),
            ),
          ),
        ),
      ];
    }

    if (_bookmarkController.errorMessage != null && totalCount == 0) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ErrorView(
                title: 'Unable to Load Bookmarks',
                message:
                    'Could not read saved legal provisions from local storage.',
                onRetry: _bookmarkController.initialize,
              ),
            ),
          ),
        ),
      ];
    }

    // Empty state shown ONLY when all bookmarks are empty
    if (totalCount == 0 || grouped.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: EntranceSlide(
                id: 'bookmarks_empty',
                child: _buildPremiumEmptyState(context, theme, isDark),
              ),
            ),
          ),
        ),
      ];
    }

    final entries = grouped.entries.toList(growable: false);

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        sliver: SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, groupIndex) {
            final entry = entries[groupIndex];
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Reveal(
                  order: groupIndex,
                  child: _buildLawGroup(
                    context: context,
                    theme: theme,
                    isDark: isDark,
                    actCode: entry.key,
                    items: entry.value,
                    isLastGroup: groupIndex == entries.length - 1,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildLawGroup({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required String actCode,
    required List<BookmarkedSection> items,
    required bool isLastGroup,
  }) {
    final isCollapsed = _collapsedGroups.contains(actCode);
    final isExpanded = !isCollapsed;
    final label = actCode.trim().toUpperCase();

    return EditorialCard(
      key: Key('bookmarks_group_$actCode'),
      margin: EdgeInsets.only(bottom: isLastGroup ? 0 : 14),
      borderRadius: 14,
      backgroundColor: Colors.transparent,
      borderWidth: 0,
      boxShadow: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Deep Midnight Navy Collapsible Group Header
          InkWell(
            key: Key('bookmarks_group_header_$actCode'),
            onTap: () {
              setState(() {
                if (isCollapsed) {
                  _collapsedGroups.remove(actCode);
                } else {
                  _collapsedGroups.add(actCode);
                }
              });
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? AppColors.darkBorder : AppColors.legalNavy,
                    width: 2,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AppTypography.displaySerifFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.legalNavy,
                            fontFamilyFallback:
                                AppTypography.editorialSerifFallbacks,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            LawMetadata.forAct(actCode).officialTitle
                                .replaceFirst('Bharatiya ', '')
                                .split(',')
                                .first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: isDark ? null : AppColors.warmSandGradient,
                      color: isDark ? AppColors.champagneTintDark : null,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${items.length} saved',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.legalNavy,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: isExpanded ? 0.0 : 0.5,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.legalNavy,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Collapsible Saved Section Cards List
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: isExpanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: items
                          .map(
                            (bookmark) => _buildBookmarkCard(
                              context: context,
                              theme: theme,
                              isDark: isDark,
                              bookmark: bookmark,
                            ),
                          )
                          .toList(),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildBookmarkCard({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required BookmarkedSection bookmark,
  }) {
    final actPrefix = bookmark.actCode.trim().toUpperCase();
    final headingText = bookmark.headingEn.trim().isNotEmpty
        ? displaySectionHeading(bookmark.headingEn)
        : 'Section ${bookmark.sectionNumber}';

    return _AnimatedBookmarkItem(
      key: ValueKey('bm_${bookmark.actCode}_${bookmark.sectionNumber}'),
      onRemove: () => _removeBookmark(bookmark),
      builder: (context, remove, removing) => EditorialCard(
        key: Key('saved_card_${bookmark.actCode}_${bookmark.sectionNumber}'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
        borderRadius: 8,
        borderWidth: 0.85,
        onTap: () => _openSectionDetail(bookmark),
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

            // English heading + law label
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

            // Solid Antique Gold Bookmark Action (48x48 accessible target)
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

  Widget _buildPremiumEmptyState(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 20, 32, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(150, 100),
              painter: _OpenBookPainter(
                ink: ink,
                gold: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.antiqueGold,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'No bookmarks yet!',
              textAlign: TextAlign.center,
              style: AppTypography.legislationHeadline(
                context,
                color: ink,
              ).copyWith(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Save a section and it will appear here, grouped by law.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.7,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: Material(
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.antiqueGold,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  key: const Key('bookmarks_explore_laws_cta'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: _navigateToExplore,
                  child: const Center(
                    child: Text(
                      'Explore Laws',
                      style: TextStyle(
                        fontFamily: AppTypography.displaySerifFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppColors.legalNavy,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpenBookPainter extends CustomPainter {
  const _OpenBookPainter({required this.ink, required this.gold});
  final Color ink;
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 150;
    final sy = size.height / 100;
    Path scale(Path p) => p.transform(
      (Matrix4.identity()..scaleByDouble(sx, sy, 1.0, 1.0)).storage,
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    final book = Path()
      ..moveTo(75, 22)
      ..cubicTo(60, 8, 35, 8, 12, 14)
      ..lineTo(12, 84)
      ..cubicTo(35, 78, 60, 78, 75, 92)
      ..cubicTo(90, 78, 115, 78, 138, 84)
      ..lineTo(138, 14)
      ..cubicTo(115, 8, 90, 8, 75, 22)
      ..lineTo(75, 92);
    canvas.drawPath(scale(book), line);
    final text = Path()
      ..moveTo(27, 32)
      ..cubicTo(40, 30, 52, 32, 62, 37)
      ..moveTo(27, 48)
      ..cubicTo(40, 46, 52, 48, 62, 53)
      ..moveTo(88, 37)
      ..cubicTo(98, 32, 110, 30, 123, 32)
      ..moveTo(88, 53)
      ..cubicTo(98, 48, 110, 46, 123, 48);
    canvas.drawPath(scale(text), line..color = gold);
  }

  @override
  bool shouldRepaint(_OpenBookPainter old) =>
      old.ink != ink || old.gold != gold;
}

/// Bookmark card with an entrance and an animated removal: the icon turns to
/// an outline, then the row fades and collapses before it is really removed.
class _AnimatedBookmarkItem extends StatefulWidget {
  const _AnimatedBookmarkItem({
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
  State<_AnimatedBookmarkItem> createState() => _AnimatedBookmarkItemState();
}

class _AnimatedBookmarkItemState extends State<_AnimatedBookmarkItem>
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
      axisAlignment: -1,
      child: FadeTransition(
        opacity: t,
        child: widget.builder(context, _remove, _removing),
      ),
    );
  }
}
