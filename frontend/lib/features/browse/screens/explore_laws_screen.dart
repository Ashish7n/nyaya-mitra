import '../../../shared/widgets/no_copy_shield.dart';
import '../../../core/utils/nav_guard.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/utils/section_heading.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/delayed_appear.dart';
import '../../../core/config/debug_loading.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/editorial_card.dart';
import '../../../shared/widgets/editorial_search_field.dart';
import '../../../shared/widgets/editorial_skeleton.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/law_label_badge.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../history/controllers/history_controller.dart';
import '../../sections/models/bns_section.dart';
import '../../sections/models/chapter.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../widgets/expandable_chapter_card.dart';
import '../widgets/law_banner.dart';

/// Premium Editorial Explore Laws screen allowing users to browse and search
/// strictly within one of the three criminal statutes: BNS, BNSS, or BSA.
class ExploreLawsScreen extends StatefulWidget {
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
  State<ExploreLawsScreen> createState() => ExploreLawsScreenState();
}

class ExploreLawsScreenState extends State<ExploreLawsScreen> {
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
    _repository = widget.repository ?? SectionRepository();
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
    NavGuard.push(
      context,
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: sectionNumber,
          heroTag: 'sec_$sectionNumber',
          act: _selectedAct,
          repository: _repository,
          bookmarkController: widget.bookmarkController,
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
                              Text(
                                'Searching within ${activeLaw.shortName}',
                                key: const Key('explore_search_scope_label'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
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
      )),
    );
  }

  void _showCompendiumInfoSheet(BuildContext context, LawMetadata activeLaw) {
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
                  Text(
                    'Nyaya Mitra Statutory Compendium',
                    style: AppTypography.legislationHeadline(
                      sheetCtx,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.legalNavy,
                    ).copyWith(fontSize: 18),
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

  Widget _buildSegmentedLawSelector(ThemeData theme, bool isDark) {
    const laws = LawMetadata.allLaws;
    final activeIdx = laws.indexWhere((l) => l.actCode == _selectedAct);
    final selectedIdx = activeIdx < 0 ? 0 : activeIdx;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.champagneBorder,
          width: 0.9,
        ),
        boxShadow: isDark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x1614243B),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / laws.length;

          return SizedBox(
            height: 44,
            child: Stack(
              children: [
                // Subtle hairline separators between adjacent segments
                for (int sep = 1; sep < laws.length; sep++)
                  Positioned(
                    left: segmentWidth * sep - 0.5,
                    top: 11,
                    bottom: 11,
                    child: Container(
                      width: 1,
                      color: isDark
                          ? AppColors.darkDivider
                          : AppColors.subtleOutlineLight,
                    ),
                  ),

                // Smoothly gliding opaque burnished champagne-gold block
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubic,
                  left: segmentWidth * selectedIdx,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: Container(
                    key: const Key('explore_tab_indicator'),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.antiqueGold,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: isDark
                          ? const []
                          : const [
                              BoxShadow(
                                color: Color(0x38966924),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                    ),
                  ),
                ),

                // Interactive tab labels on top of the sliding bar
                Row(
                  children: [
                    for (int i = 0; i < laws.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: laws[i].actCode == _selectedAct,
                          label: '${laws[i].shortName} law tab',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: Key('explore_tab_${laws[i].actCode}'),
                              onTap: () => selectLaw(laws[i].actCode),
                              borderRadius: BorderRadius.circular(10),
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                  style: TextStyle(
                                    fontFamily: AppTypography.bodySerifFamily,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                    color: laws[i].actCode == _selectedAct
                                        ? (isDark
                                              ? AppColors.darkBackground
                                              : AppColors.white)
                                        : (isDark
                                              ? AppColors.darkTextPrimary
                                              : AppColors.legalNavy),
                                    fontFamilyFallback:
                                        AppTypography.editorialSerifFallbacks,
                                  ),
                                  child: Text(laws[i].shortName),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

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
  }) {
    final chapterTitle = section.displayChapterTitle;
    final snippet = _extractNonKeywordSnippet(section, _currentSearchQuery);

    return EditorialCard(
      key: Key('search_result_${activeLaw.actCode}_${section.sectionNumber}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderRadius: 12,
      onTap: () => _openSectionDetail(section.sectionNumber),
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
                _buildHighlightedText(
                  text: section.headingEn.trim().isNotEmpty
                      ? displaySectionHeading(section.headingEn)
                      : 'Section ${section.sectionNumber}',
                  query: _currentSearchQuery,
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
                  _buildHighlightedText(
                    text: snippet,
                    query: _currentSearchQuery,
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
  String? _extractNonKeywordSnippet(BnsSectionSummary section, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return null;

    if (section.headingEn.toLowerCase().contains(q)) {
      return null; // Already highlighted in main heading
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

  Widget _buildHighlightedText({
    required String text,
    required String query,
    required TextStyle baseStyle,
    required bool isDark,
    int? maxLines,
  }) {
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
              Text(
                'CHAPTERS (${_chapters.length})',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.champagneGoldText,
                ),
              ),
              Text(
                'Scope: ${activeLaw.shortName}',
                key: const Key('explore_search_scope_label'),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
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
