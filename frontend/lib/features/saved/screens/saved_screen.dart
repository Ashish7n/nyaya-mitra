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
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$actPrefix Section ${bookmark.sectionNumber} removed from bookmarks',
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.legalNavy,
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
              const Icon(Icons.error_outline, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Failed to remove bookmark: $e')),
            ],
          ),
          backgroundColor: AppColors.statusError,
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Retry',
            textColor: Colors.white,
            onPressed: () => _removeBookmark(bookmark),
          ),
        ),
      );
    }
  }

  void _openSectionDetail(BookmarkedSection bookmark) {
    final actCode = bookmark.actCode.trim().toLowerCase();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: bookmark.sectionNumber,
          act: actCode,
          repository: _repository.withAct(actCode),
          bookmarkController: _bookmarkController,
          historyController: widget.historyController,
          languageController: widget.languageController,
        ),
      ),
    );
  }

  void _navigateToExplore() {
    if (widget.onBrowsePressed != null) {
      widget.onBrowsePressed!();
      return;
    }
    Navigator.of(context).push(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeroHeader(context, theme, isDark, totalCount),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: _buildBody(
                        context: context,
                        theme: theme,
                        isDark: isDark,
                        grouped: grouped,
                        totalCount: totalCount,
                      ),
                    ),
                  ),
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

    return Stack(
      children: [
        // Matching atmospheric warm dawn/sky wash (airy slate-blue sky tint melting into ivory paper)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? const [Color(0xFF1A2B45), AppColors.darkBackground]
                    : const [
                        Color(0xFFE3E0DD),
                        AppColors.editorialCream,
                        AppColors.lightBackground,
                      ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Opacity(
            opacity: isDark ? 0.12 : 0.34,
            child: Image.asset(
              'assets/images/indian_parliament.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(-0.4, -0.7),
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.58, 1.0],
                colors: isDark
                    ? [
                        AppColors.darkSurface.withValues(alpha: 0.72),
                        AppColors.darkSurface.withValues(alpha: 0.88),
                        AppColors.darkBackground,
                      ]
                    : [
                        AppColors.ivory.withValues(alpha: 0.42),
                        AppColors.editorialCream.withValues(alpha: 0.68),
                        AppColors.lightBackground,
                      ],
              ),
            ),
          ),
        ),
        Align(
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
                          color: Colors.white,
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
      ],
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required Map<String, List<BookmarkedSection>> grouped,
    required int totalCount,
  }) {
    if (_bookmarkController.isLoading && !_bookmarkController.isInitialized) {
      return const SingleChildScrollView(
        padding: EdgeInsets.only(top: 10, bottom: 24),
        child: EditorialSkeletonList(itemCount: 4, compact: true),
      );
    }

    if (_bookmarkController.errorMessage != null && totalCount == 0) {
      return ErrorView(
        title: 'Unable to Load Bookmarks',
        message: 'Could not read saved legal provisions from local storage.',
        onRetry: _bookmarkController.initialize,
      );
    }

    // Empty state shown ONLY when all bookmarks are empty
    if (totalCount == 0 || grouped.isEmpty) {
      return _buildPremiumEmptyState(context, theme, isDark);
    }

    final entries = grouped.entries.toList(growable: false);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      itemCount: entries.length,
      itemBuilder: (context, groupIndex) {
        final entry = entries[groupIndex];
        return _buildLawGroup(
          context: context,
          theme: theme,
          isDark: isDark,
          actCode: entry.key,
          items: entry.value,
          isLastGroup: groupIndex == entries.length - 1,
        );
      },
    );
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
      backgroundColor: isDark
          ? AppColors.darkSurface
          : AppColors.editorialPanelFooter,
      borderColor: isDark ? AppColors.darkBorder : AppColors.subtleOutlineLight,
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
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: isDark
                      ? [AppColors.darkSurfaceVariant, AppColors.darkSurface]
                      : [AppColors.legalNavyDeep, AppColors.legalNavyElevated],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontFamily: AppTypography.displaySerifFamily,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: AppColors.white,
                        fontFamilyFallback:
                            AppTypography.editorialSerifFallbacks,
                      ),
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
                    child: const Icon(
                      Icons.keyboard_arrow_up_rounded,
                      color: AppColors.white,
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
        ? bookmark.headingEn.trim()
        : 'Section ${bookmark.sectionNumber}';

    return EditorialCard(
      key: Key('saved_card_${bookmark.actCode}_${bookmark.sectionNumber}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
      borderRadius: 11,
      borderWidth: 0.85,
      onTap: () => _openSectionDetail(bookmark),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Warm Cream-Gold Left Law Abbreviation Box
          Container(
            constraints: const BoxConstraints(minWidth: 50, minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              gradient: isDark ? null : AppColors.warmSandGradient,
              color: isDark ? AppColors.champagneTintDark : null,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: Text(
                actPrefix,
                style: TextStyle(
                  fontFamily: AppTypography.bodySerifFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.legalNavy,
                  fontFamilyFallback: AppTypography.editorialSerifFallbacks,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Section Title + English Description
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Section ${bookmark.sectionNumber}',
                  style: AppTypography.editorialSerifHeading(
                    context,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.legalNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  headingText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.6,
                    fontWeight: FontWeight.w500,
                    height: 1.32,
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
            icon: Icon(
              Icons.bookmark_rounded,
              size: 23,
              color: isDark
                  ? AppColors.antiqueGoldLight
                  : AppColors.champagneGoldSolid,
            ),
            tooltip: 'Remove $actPrefix Section ${bookmark.sectionNumber}',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => _removeBookmark(bookmark),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumEmptyState(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        child: EditorialCard(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
          borderRadius: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Open Book Illustration with Decorative Gold Sparkles
              SizedBox(
                width: 112,
                height: 62,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 14,
                      top: 10,
                      child: Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.champagneGoldBright,
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 6,
                      child: Icon(
                        Icons.auto_awesome,
                        size: 18,
                        color: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.champagneGoldSolid,
                      ),
                    ),
                    Positioned(
                      right: 6,
                      bottom: 12,
                      child: Icon(
                        Icons.star_rounded,
                        size: 11,
                        color: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.champagneGoldBright,
                      ),
                    ),
                    Icon(
                      Icons.menu_book_outlined,
                      size: 46,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.legalNavy,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'No bookmarks yet!',
                textAlign: TextAlign.center,
                style: AppTypography.legislationHeadline(
                  context,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.legalNavy,
                ).copyWith(fontSize: 19.5),
              ),
              const SizedBox(height: 8),
              Text(
                'Explore laws and save important sections for quick access.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  height: 1.4,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 22),

              // Prominent Gold Gradient "Explore Laws ->" Action
              Container(
                decoration: BoxDecoration(
                  gradient: AppColors.richGoldGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x38966924),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('bookmarks_explore_laws_cta'),
                    borderRadius: BorderRadius.circular(24),
                    onTap: _navigateToExplore,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Explore Laws',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppTypography.bodySerifFamily,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                                color: AppColors.white,
                                fontFamilyFallback:
                                    AppTypography.editorialSerifFallbacks,
                              ),
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: AppColors.white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
