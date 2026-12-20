import '../../../shared/widgets/no_copy_shield.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../core/theme/app_motion.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/delayed_appear.dart';
import '../../../core/config/debug_loading.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/providers/core_providers.dart';
import '../../../navigation/navigation_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/editorial_search_field.dart';
import '../../../shared/widgets/editorial_skeleton.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../history/controllers/history_controller.dart';
import '../../sections/models/legal_section.dart';
import '../../sections/models/chapter.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../widgets/compendium_info_sheet.dart';
import '../widgets/expandable_chapter_card.dart';
import '../widgets/law_banner.dart';
import '../widgets/law_selector_bar.dart';
import '../widgets/search_result_card.dart';

/// Premium Editorial Explore Laws screen allowing users to browse and search
/// strictly within one of the three criminal statutes: BNS, BNSS, or BSA.
class ExploreLawsScreen extends ConsumerStatefulWidget {
  final SectionRepository? repository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final LanguageController? languageController;
  final String initialAct;
  final String? initialQuery;
  final ValueChanged<String>? onLawChanged;
  final VoidCallback? onBack;

  const ExploreLawsScreen({
    super.key,
    this.repository,
    this.bookmarkController,
    this.historyController,
    this.languageController,
    this.initialAct = 'bns',
    this.initialQuery,
    this.onLawChanged,
    this.onBack,
  });

  @override
  ConsumerState<ExploreLawsScreen> createState() => ExploreLawsScreenState();
}

class ExploreLawsScreenState extends ConsumerState<ExploreLawsScreen> {
  late final SectionRepository _repository;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late String _selectedAct;
  Timer? _debounceTimer;

  // Stale request protection tokens
  int _activeRequestGeneration = 0;
  int _searchGeneration = 0;

  // Chapter loading & cache scoped to active act
  bool _isLoadingChapters = true;
  bool _hasEverLoaded = false;
  String? _chaptersErrorMessage;
  List<ChapterSummary> _chapters = [];
  dynamic _expandedChapterNumber;
  final Map<String, ChapterDetail> _chapterDetailsCache = {};
  final Map<String, List<BnsSectionSummary>> _chapterSectionsCache = {};
  bool _isLoadingChapterSections = false;

  // Search state scoped to active act
  String _currentSearchQuery = '';
  bool _isSearching = false;
  bool _isLoadingMoreSearch = false;
  int _searchPage = 1;
  int _searchTotal = 0;
  List<BnsSectionSummary> _searchResults = [];
  String? _searchErrorMessage;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ref.read(sectionRepositoryProvider);
    _selectedAct = widget.initialAct.trim().toLowerCase();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      final q = widget.initialQuery!.trim();
      _searchController.text = q;
      _currentSearchQuery = q;
      _isSearching = true;
      _executeSearch(q);
    }
    _loadChaptersForAct(_selectedAct);
  }

  @override
  void didUpdateWidget(covariant ExploreLawsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialAct != oldWidget.initialAct &&
        widget.initialAct.trim().toLowerCase() != _selectedAct) {
      selectLaw(widget.initialAct);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Changes the active statute cleanly while invalidating stale requests.
  void selectLaw(String actCode) {
    final cleanAct = actCode.trim().toLowerCase();
    widget.onLawChanged?.call(cleanAct);
    if (cleanAct == _selectedAct && !_isLoadingChapters) return;

    _debounceTimer?.cancel();
    _searchGeneration++;

    setState(() {
      _selectedAct = cleanAct;
      _searchController.clear();
      _currentSearchQuery = '';
      _isSearching = false;
      _isLoadingMoreSearch = false;
      _searchPage = 1;
      _searchTotal = 0;
      _searchResults = [];
      _searchErrorMessage = null;
      _chapters = [];
      _expandedChapterNumber = null;
      _chapterDetailsCache.clear();
      _chapterSectionsCache.clear();
      _isLoadingChapterSections = false;
    });

    _loadChaptersForAct(cleanAct);
  }

  /// Programmatically executes a search query within the currently selected law.
  void setSearchQuery(String query) {
    _searchController.text = query;
    _executeSearch(query);
  }

  Future<void> _loadChaptersForAct(String actCode) async {
    final generation = ++_activeRequestGeneration;

    setState(() {
      _isLoadingChapters = true;
      _chaptersErrorMessage = null;
    });

    try {
      await DebugLoading.hold();
      final chapters = await _repository.getChapters(targetAct: actCode);

      if (!mounted || generation != _activeRequestGeneration) return;

      setState(() {
        _chapters = chapters;
        _isLoadingChapters = false;
        _hasEverLoaded = true;
        _chaptersErrorMessage = null;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _activeRequestGeneration) return;
      setState(() {
        _isLoadingChapters = false;
        _hasEverLoaded = true;
        _chaptersErrorMessage = e.message;
      });
    } catch (_) {
      if (!mounted || generation != _activeRequestGeneration) return;
      setState(() {
        _isLoadingChapters = false;
        _hasEverLoaded = true;
        _chaptersErrorMessage =
            'Unable to load chapters for ${_selectedAct.toUpperCase()}. Please check your server connection.';
      });
    }
  }

  void _toggleChapterExpansion(dynamic chapterNumber) async {
    if (_expandedChapterNumber == chapterNumber) {
      setState(() {
        _expandedChapterNumber = null;
      });
      return;
    }

    setState(() {
      _expandedChapterNumber = chapterNumber;
    });

    final targetAct = _selectedAct;
    final cacheKey = '${targetAct}_$chapterNumber';
    if (_chapterSectionsCache.containsKey(cacheKey)) {
      return;
    }

    setState(() {
      _isLoadingChapterSections = true;
    });

    try {
      final detail = await _repository.getChapterDetail(
        chapterNumber,
        targetAct: targetAct,
      );

      if (!mounted ||
          _selectedAct != targetAct ||
          _expandedChapterNumber != chapterNumber) {
        return;
      }

      setState(() {
        _chapterDetailsCache[cacheKey] = detail;
        _chapterSectionsCache[cacheKey] = detail.sections;
        _isLoadingChapterSections = false;
      });
    } catch (_) {
      if (!mounted || _selectedAct != targetAct) return;
      setState(() {
        _isLoadingChapterSections = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    if (query.trim().isEmpty) {
      _clearSearch();
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      _executeSearch(query);
    });
  }

  void _executeSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) {
      _clearSearch();
      return;
    }
    if (clean == _currentSearchQuery &&
        !_isSearching &&
        _searchErrorMessage == null &&
        _searchResults.isNotEmpty) {
      return;
    }

    final targetAct = _selectedAct;
    final generation = ++_searchGeneration;

    setState(() {
      _currentSearchQuery = clean;
      _isSearching = true;
      _isLoadingMoreSearch = false;
      _searchPage = 1;
      _searchErrorMessage = null;
    });

    try {
      final response = await _repository
          .withAct(targetAct)
          .searchRankedSections(page: 1, pageSize: 100, search: clean);

      if (!mounted ||
          generation != _searchGeneration ||
          _selectedAct != targetAct) {
        return;
      }

      setState(() {
        _searchTotal = response.total;
        _searchResults = rankAndFilterSections(
          response.sections,
          clean,
          actCode: targetAct,
        );
        _isSearching = false;
      });
    } on ApiException catch (e) {
      if (!mounted ||
          generation != _searchGeneration ||
          _selectedAct != targetAct) {
        return;
      }
      setState(() {
        _isSearching = false;
        _searchErrorMessage = e.message;
      });
    } catch (_) {
      if (!mounted ||
          generation != _searchGeneration ||
          _selectedAct != targetAct) {
        return;
      }
      setState(() {
        _isSearching = false;
        _searchErrorMessage =
            'Unable to search ${targetAct.toUpperCase()} provisions right now.';
      });
    }
  }

  Future<void> _loadMoreSearchResults() async {
    if (_isLoadingMoreSearch || _currentSearchQuery.isEmpty) return;

    final targetAct = _selectedAct;
    final generation = _searchGeneration;
    final nextPage = _searchPage + 1;

    setState(() {
      _isLoadingMoreSearch = true;
    });

    try {
      final response = await _repository
          .withAct(targetAct)
          .searchRankedSections(
            page: nextPage,
            pageSize: 100,
            search: _currentSearchQuery,
          );

      if (!mounted ||
          generation != _searchGeneration ||
          _selectedAct != targetAct) {
        return;
      }

      setState(() {
        _searchPage = nextPage;
        _searchTotal = response.total;
        _searchResults = rankAndFilterSections(
          [..._searchResults, ...response.sections],
          _currentSearchQuery,
          actCode: targetAct,
        );
        _isLoadingMoreSearch = false;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _isLoadingMoreSearch = false;
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _debounceTimer?.cancel();
    _searchGeneration++;
    setState(() {
      _currentSearchQuery = '';
      _isSearching = false;
      _isLoadingMoreSearch = false;
      _searchPage = 1;
      _searchTotal = 0;
      _searchResults = [];
      _searchErrorMessage = null;
    });
  }

  void _openSectionDetail(dynamic sectionNumber) {
    SectionDetailScreen.push(
      context,
      sectionNumber: sectionNumber,
      heroTag: 'sec_$sectionNumber',
      act: _selectedAct,
      repository: _repository,
      bookmarkController: widget.bookmarkController,
      historyController: widget.historyController,
      languageController: widget.languageController,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<NavigationState>(navigationProvider, (previous, next) {
      if (previous?.browseLawRevision != next.browseLawRevision) {
        if (next.selectedBrowseLaw != _selectedAct || _isLoadingChapters) {
          selectLaw(next.selectedBrowseLaw);
        }
      }
      if (previous?.browseQueryRevision != next.browseQueryRevision &&
          next.browseQuery != null) {
        setSearchQuery(next.browseQuery!);
      }
    });

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeLaw = LawMetadata.forAct(_selectedAct);

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      body: NoCopyShield(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: isDark
                ? AppColors.antiqueGoldLight
                : AppColors.champagneGoldSolid,
            onRefresh: () async => _loadChaptersForAct(_selectedAct),
            child: ListView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 28),
              children: [
                // Reference-Matched Full-Bleed Architectural Hero + Overlapping Selector
                _buildHeroWithSelector(context, theme, isDark),

                // Centered Publication Column
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),

                        // Reference Legislation Panel (with Emblem + 3-Col Stats Strip)
                        _hasEverLoaded
                            ? LawBanner(
                                key: ValueKey('banner_${activeLaw.actCode}'),
                                law: activeLaw,
                              )
                            : const DelayedAppear(
                                delay: Duration(milliseconds: 300),
                                child: LawCardSkeleton(),
                              ),

                        // Pill Search Control matching Reference
                        _hasEverLoaded
                            ? EditorialSearchField(
                                controller: _searchController,
                                clearButtonKey: const Key(
                                  'explore_search_clear_button',
                                ),
                                hintText:
                                    'Search sections, provisions or topics...',
                                margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                                onChanged: _onSearchChanged,
                                onSubmitted: _executeSearch,
                                onClear: _clearSearch,
                              )
                            : const DelayedAppear(
                                delay: Duration(milliseconds: 300),
                                child: SearchFieldSkeleton(),
                              ),

                        // Search Results or Chapters List
                        if (_currentSearchQuery.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.filter_center_focus_rounded,
                                  size: 13,
                                  color: isDark
                                      ? AppColors.antiqueGoldLight
                                      : AppColors.champagneGoldText,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Searching within ${activeLaw.shortName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    key: const Key(
                                      'explore_search_scope_label',
                                    ),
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
                          ),
                          _buildSearchResults(theme, isDark, activeLaw),
                        ] else
                          _buildChapterAccordion(theme, isDark, activeLaw),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCompendiumInfoSheet(BuildContext context, LawMetadata activeLaw) =>
      showCompendiumInfoSheet(context, activeLaw);

  Widget _buildHeroWithSelector(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final canPop = Navigator.of(context).canPop();
    final activeLaw = LawMetadata.forAct(_selectedAct);
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Parliament photograph: one clean full-width band.
            SizedBox(
              key: const Key('indian_parliament_header_photo'),
              height: 178,
              width: double.infinity,
              child: ClipRect(
                child: AnimatedBuilder(
                  animation: _scrollController,
                  builder: (context, _) {
                    final o =
                        (_scrollController.hasClients &&
                            !AppMotion.reduced(context))
                        ? (_scrollController.offset * 0.2).clamp(0.0, 20.0)
                        : 0.0;
                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: -20 + o,
                          height: 198,
                          child: Image.asset(
                            'assets/images/indian_parliament.jpg',
                            fit: BoxFit.cover,
                            alignment: const Alignment(-0.3, -0.2),
                            semanticLabel: 'New Parliament Building, New Delhi',
                            errorBuilder: (context, _, __) => Container(
                              color: isDark
                                  ? AppColors.darkSurface
                                  : AppColors.editorialCream,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            PageHeader(
              title: 'Explore Laws',
              subtitle: 'Understand. Search. Learn.',
              horizontal: 16,
              backdrop: false,
              leading: canPop
                  ? Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap:
                            widget.onBack ??
                            () => Navigator.of(context).maybePop(),
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 16,
                          color: ink,
                        ),
                      ),
                    )
                  : null,
              trailing: IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(Icons.info_outline_rounded, size: 22, color: ink),
                tooltip: 'About statutory compendium',
                onPressed: () => _showCompendiumInfoSheet(context, activeLaw),
              ),
            ),
            const SizedBox(height: 14),
            _buildSegmentedLawSelector(theme, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedLawSelector(ThemeData theme, bool isDark) =>
      SegmentedLawSelector(
        selectedAct: _selectedAct,
        isDark: isDark,
        onSelectLaw: selectLaw,
      );

  Widget _buildSearchResults(
    ThemeData theme,
    bool isDark,
    LawMetadata activeLaw,
  ) {
    if (_isSearching) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: DelayedAppear(
          delay: Duration(milliseconds: 300),
          child: EditorialSkeletonList(
            itemCount: 4,
            compact: true,
            showBook: true,
          ),
        ),
      );
    }

    if (_searchErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: ErrorView(
          title: 'Search Unavailable',
          message: _searchErrorMessage!,
          onRetry: () => _executeSearch(_currentSearchQuery),
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching provisions found',
          message:
              'No sections in ${activeLaw.shortName} matched "$_currentSearchQuery". Try searching by section number (e.g. 5, 25), statutory title, chapter topic, or Telugu term.',
          actionLabel: 'Clear Search',
          onAction: _clearSearch,
        ),
      );
    }

    final hasMore = _searchTotal > _searchResults.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_searchResults.length}${_searchTotal > _searchResults.length ? " of $_searchTotal" : ""} matching sections in ${activeLaw.shortName}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ),
              TextButton(onPressed: _clearSearch, child: const Text('Clear')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: _searchResults.map((section) {
              return _FadeIn(
                _buildSearchResultCard(
                  theme: theme,
                  isDark: isDark,
                  activeLaw: activeLaw,
                  section: section,
                ),
              );
            }).toList(),
          ),
        ),
        if (hasMore)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton(
              onPressed: _isLoadingMoreSearch ? null : _loadMoreSearchResults,
              child: Text(
                _isLoadingMoreSearch
                    ? 'Loading more...'
                    : 'Show more results (${_searchTotal - _searchResults.length} remaining)',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchResultCard({
    required ThemeData theme,
    required bool isDark,
    required LawMetadata activeLaw,
    required BnsSectionSummary section,
  }) => ExploreSearchResultCard(
    isDark: isDark,
    activeLaw: activeLaw,
    section: section,
    query: _currentSearchQuery,
    onTap: () => _openSectionDetail(section.sectionNumber),
  );

  Widget _buildChapterAccordion(
    ThemeData theme,
    bool isDark,
    LawMetadata activeLaw,
  ) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(
        key: ValueKey('chapters_${_selectedAct}_$_isLoadingChapters'),
        child: _buildChapterAccordionBody(theme, isDark, activeLaw),
      ),
    );
  }

  Widget _buildChapterAccordionBody(
    ThemeData theme,
    bool isDark,
    LawMetadata activeLaw,
  ) {
    if (_isLoadingChapters) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: DelayedAppear(
          delay: Duration(milliseconds: 300),
          child: EditorialSkeletonList(itemCount: 5, showBook: true),
        ),
      );
    }

    if (_chaptersErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: ErrorView(
          title: 'Unable to Load ${activeLaw.shortName} Chapters',
          message: _chaptersErrorMessage!,
          onRetry: () => _loadChaptersForAct(_selectedAct),
        ),
      );
    }

    if (_chapters.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: EmptyState(
          icon: Icons.menu_book_outlined,
          title: 'No chapters available',
          message: 'No chapters found for ${activeLaw.officialTitle}.',
          actionLabel: 'Retry',
          actionIcon: Icons.refresh,
          onAction: () => _loadChaptersForAct(_selectedAct),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'CHAPTERS (${_chapters.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.champagneGoldText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Scope: ${activeLaw.shortName}',
                  key: const Key('explore_search_scope_label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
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
        ),
        ..._chapters.indexed.map((entry) {
          final chapter = entry.$2;
          final isExpanded = _expandedChapterNumber == chapter.chapterNumber;
          final cacheKey = '${_selectedAct}_${chapter.chapterNumber}';
          final sections = _chapterSectionsCache[cacheKey];

          return Reveal(
            order: entry.$1 < 8 ? entry.$1 : 8,
            child: ExpandableChapterCard(
              chapter: chapter,
              chapterDetail: _chapterDetailsCache[cacheKey],
              isExpanded: isExpanded,
              isLoadingSections:
                  isExpanded && _isLoadingChapterSections && sections == null,
              sections: sections,
              onToggle: () => _toggleChapterExpansion(chapter.chapterNumber),
              onSectionTap: _openSectionDetail,
            ),
          );
        }),
      ],
    );
  }
}

/// Short fade for search results as they appear.
class _FadeIn extends StatelessWidget {
  const _FadeIn(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: child,
    );
  }
}
