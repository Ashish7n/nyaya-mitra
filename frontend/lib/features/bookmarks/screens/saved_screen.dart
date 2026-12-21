import '../../../shared/widgets/app_snack.dart';
import '../../../core/utils/nav_guard.dart';
import '../../../shared/widgets/entrance_slide.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/delayed_appear.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../../shared/widgets/editorial_skeleton.dart';
import '../../../shared/widgets/error_view.dart';
import '../controllers/bookmark_controller.dart';
import '../models/bookmarked_section.dart';
import '../providers/bookmark_provider.dart';
import '../widgets/bookmark_card.dart';
import '../widgets/bookmarks_empty_state.dart';
import '../../browse/screens/explore_laws_screen.dart';
import '../../sections/models/law_metadata.dart';
import '../../history/controllers/history_controller.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';

/// Reference-driven Premium Editorial Bookmarks screen displaying locally
/// persisted statutory provisions grouped strictly BNS -> BNSS -> BSA inside
/// collapsible deep midnight navy group cards, sorted numerically ascending.
class SavedScreen extends ConsumerStatefulWidget {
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
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  late final SectionRepository _repository;
  final Set<String> _collapsedGroups = {};

  BookmarkController? get _legacyController => widget.bookmarkController;

  @override
  void initState() {
    super.initState();
    final legacy = _legacyController;
    if (legacy != null) {
      if (!legacy.isInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !legacy.isInitialized) {
            legacy.initialize();
          }
        });
      }
    } else {
      Future.microtask(() {
        if (mounted && !ref.read(bookmarkProvider).isInitialized) {
          ref.read(bookmarkProvider.notifier).initialize();
        }
      });
    }

    _repository =
        widget.sectionRepository ?? ref.read(sectionRepositoryProvider);
  }

  Future<void> _removeBookmark(BookmarkedSection bookmark) async {
    final actPrefix = bookmark.actCode.trim().toUpperCase();
    try {
      final legacy = _legacyController;
      if (legacy != null) {
        await legacy.removeBookmarkForAct(
          bookmark.sectionNumber,
          bookmark.actCode,
        );
      } else {
        await ref
            .read(bookmarkProvider.notifier)
            .removeBookmarkForAct(bookmark.sectionNumber, bookmark.actCode);
      }
      if (!mounted) return;

      AppSnack.show(
        context,
        '$actPrefix Section ${bookmark.sectionNumber} removed from bookmarks',
        kind: SnackKind.success,
      );
    } catch (e) {
      if (!mounted) return;

      AppSnack.show(
        context,
        'Failed to remove bookmark. Please try again.',
        kind: SnackKind.error,
        actionLabel: 'Retry',
        onAction: () => _removeBookmark(bookmark),
      );
    }
  }

  List<({String act, dynamic number})> _bookmarkSequence(
    List<BookmarkedSection> rawBookmarks,
  ) {
    int n(dynamic v) => int.tryParse(v.toString()) ?? 0;
    final out = <({String act, dynamic number})>[];
    for (final act in const ['bns', 'bnss', 'bsa']) {
      final items =
          rawBookmarks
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
    final rawBookmarks =
        _legacyController?.bookmarks ?? ref.read(bookmarkProvider).bookmarks;
    SectionDetailScreen.push(
      context,
      sectionNumber: bookmark.sectionNumber,
      act: actCode,
      repository: _repository.withAct(actCode),
      bookmarkController: _legacyController,
      historyController: widget.historyController,
      languageController: widget.languageController,
      bookmarkSequence: _bookmarkSequence(rawBookmarks),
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
          bookmarkController: _legacyController,
          historyController: widget.historyController,
          languageController: widget.languageController,
        ),
      ),
    );
  }

  Widget _buildScaffold({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required List<BookmarkedSection> rawBookmarks,
    required Map<String, List<BookmarkedSection>> grouped,
    required bool isLoading,
    required bool isInitialized,
    required String? errorMessage,
    required VoidCallback onRetry,
  }) {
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
              isLoading: isLoading,
              isInitialized: isInitialized,
              errorMessage: errorMessage,
              onRetry: onRetry,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final legacy = _legacyController;

    if (legacy != null) {
      return ListenableBuilder(
        listenable: legacy,
        builder: (context, _) {
          final rawBookmarks = legacy.bookmarks;
          return _buildScaffold(
            context: context,
            theme: theme,
            isDark: isDark,
            rawBookmarks: rawBookmarks,
            grouped: BookmarkController.groupBookmarks(rawBookmarks),
            isLoading: legacy.isLoading,
            isInitialized: legacy.isInitialized,
            errorMessage: legacy.errorMessage,
            onRetry: legacy.initialize,
          );
        },
      );
    }

    final bmState = ref.watch(bookmarkProvider);
    final grouped = ref.watch(groupedBookmarksProvider);
    return _buildScaffold(
      context: context,
      theme: theme,
      isDark: isDark,
      rawBookmarks: bmState.bookmarks,
      grouped: grouped,
      isLoading: bmState.isLoading,
      isInitialized: bmState.isInitialized,
      errorMessage: bmState.errorMessage,
      onRetry: () => ref.read(bookmarkProvider.notifier).initialize(),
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
    );
  }

  List<Widget> _buildBodySlivers({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required Map<String, List<BookmarkedSection>> grouped,
    required int totalCount,
    required bool isLoading,
    required bool isInitialized,
    required String? errorMessage,
    required VoidCallback onRetry,
  }) {
    if (isLoading && !isInitialized) {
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

    if (errorMessage != null && totalCount == 0) {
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
                onRetry: onRetry,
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
  }) => BookmarkCard(
    isDark: isDark,
    bookmark: bookmark,
    onTap: () => _openSectionDetail(bookmark),
    onRemove: () => _removeBookmark(bookmark),
  );

  Widget _buildPremiumEmptyState(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) =>
      BookmarksEmptyState(isDark: isDark, onExplorePressed: _navigateToExplore);
}
