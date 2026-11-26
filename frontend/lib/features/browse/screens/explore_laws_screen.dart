import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../history/controllers/history_controller.dart';
import '../../sections/models/bns_section.dart';
import '../../sections/models/chapter.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../widgets/expandable_chapter_card.dart';
import '../widgets/law_banner.dart';

/// Dedicated Explore Laws screen allowing users to browse and search across
/// the three criminal statutes: BNS (2023), BNSS (2023), and BSA (2023).
///
/// Features:
/// - Three selectable tabs: BNS | BNSS | BSA with gold active pill indicator.
/// - Selected statute metadata banner (enactment year, replaced law, overview, stats).
/// - Law-specific search scoped strictly to the selected statute.
/// - Expandable accordion chapter cards (only one chapter expanded at a time).
/// - Inline section provisions under expanded chapters.
/// - Full transition to SectionDetailScreen with correct act provenance.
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

  // Chapter loading & cache
  bool _isLoadingChapters = true;
  String? _chaptersErrorMessage;
  List<ChapterSummary> _chapters = [];
  dynamic _expandedChapterNumber;
  final Map<String, List<BnsSectionSummary>> _chapterSectionsCache = {};
  bool _isLoadingChapterSections = false;

  // Search state
  String _currentSearchQuery = '';
  bool _isSearching = false;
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

  /// Changes the currently active statute and resets transient search and expansion state.
  void selectLaw(String actCode) {
    final cleanAct = actCode.trim().toLowerCase();
    widget.onLawChanged?.call(cleanAct);
    if (cleanAct == _selectedAct && !_isLoadingChapters) return;

    setState(() {
      _selectedAct = cleanAct;
      _searchController.clear();
      _currentSearchQuery = '';
      _isSearching = false;
      _searchResults = [];
      _expandedChapterNumber = null;
      _chapterSectionsCache.clear();
    });

    _loadChaptersForAct(cleanAct);
  }

  /// Programmatically executes a search query.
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
      final chapters = await _repository.getChapters(targetAct: actCode);

      if (!mounted || generation != _activeRequestGeneration) return;

      setState(() {
        _chapters = chapters;
        _isLoadingChapters = false;
        _chaptersErrorMessage = null;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _activeRequestGeneration) return;
      setState(() {
        _isLoadingChapters = false;
        _chaptersErrorMessage = e.message;
      });
    } catch (e) {
      if (!mounted || generation != _activeRequestGeneration) return;
      setState(() {
        _isLoadingChapters = false;
        _chaptersErrorMessage =
            'Unable to load chapters for ${_selectedAct.toUpperCase()}. Please check server connection.';
      });
    }
  }

  void _toggleChapterExpansion(dynamic chapterNumber) async {
    if (_expandedChapterNumber == chapterNumber) {
      // Collapse currently expanded chapter
      setState(() {
        _expandedChapterNumber = null;
      });
      return;
    }

    setState(() {
      _expandedChapterNumber = chapterNumber;
    });

    final cacheKey = '${_selectedAct}_$chapterNumber';
    if (_chapterSectionsCache.containsKey(cacheKey)) {
      return;
    }

    setState(() {
      _isLoadingChapterSections = true;
    });

    try {
      final detail = await _repository.getChapterDetail(
        chapterNumber,
        targetAct: _selectedAct,
      );

      if (!mounted || _expandedChapterNumber != chapterNumber) return;

      setState(() {
        _chapterSectionsCache[cacheKey] = detail.sections;
        _isLoadingChapterSections = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingChapterSections = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _executeSearch(query);
    });
  }

  void _executeSearch(String query) async {
    final clean = query.trim();
    if (clean == _currentSearchQuery && !_isSearching) return;

    if (clean.isEmpty) {
      setState(() {
        _currentSearchQuery = '';
        _isSearching = false;
        _searchResults = [];
        _searchErrorMessage = null;
      });
      return;
    }

    final generation = ++_searchGeneration;

    setState(() {
      _currentSearchQuery = clean;
      _isSearching = true;
      _searchErrorMessage = null;
    });

    try {
      final response = await _repository
          .withAct(_selectedAct)
          .getSections(page: 1, pageSize: 50, search: clean);

      if (!mounted || generation != _searchGeneration) return;

      setState(() {
        _searchResults = response.sections;
        _isSearching = false;
      });
    } on ApiException catch (e) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _isSearching = false;
        _searchErrorMessage = e.message;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _isSearching = false;
        _searchErrorMessage =
            'Search error while querying ${_selectedAct.toUpperCase()}.';
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _debounceTimer?.cancel();
    setState(() {
      _currentSearchQuery = '';
      _isSearching = false;
      _searchResults = [];
      _searchErrorMessage = null;
    });
  }

  void _openSectionDetail(dynamic sectionNumber) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: sectionNumber,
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
      body: SafeArea(
        child: Column(
          children: [
            // Top Navigation & Screen Title
            _buildTopHeader(theme, isDark),

            // Three Law Selection Tabs
            _buildLawTabs(theme, isDark),

            // Content Area (Banner, Search, and Chapter Accordion or Search Results)
            Expanded(
              child: RefreshIndicator(
                color: AppColors.antiqueGold,
                onRefresh: () async => _loadChaptersForAct(_selectedAct),
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    // Law Information Banner
                    LawBanner(law: activeLaw),

                    // Law-specific search bar
                    _buildSearchBar(theme, isDark, activeLaw),

                    // Search Results or Chapter Accordion
                    if (_currentSearchQuery.isNotEmpty)
                      _buildSearchResults(theme, isDark, activeLaw)
                    else
                      _buildChapterAccordion(theme, isDark, activeLaw),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(ThemeData theme, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          if (Navigator.of(context).canPop() || widget.onBack != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: widget.onBack ?? () => Navigator.of(context).maybePop(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chevron_left,
                      color: isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy,
                      size: 22,
                    ),
                    Text(
                      'Back',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.antiqueGoldLight : AppColors.legalNavy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(width: 8),
          Text(
            'Explore Laws',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLawTabs(ThemeData theme, bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceVariant : const Color(0xFFE8E2D2),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: LawMetadata.allLaws.map((law) {
          final isSelected = law.actCode == _selectedAct;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${law.shortName} law tab',
              child: InkWell(
                key: Key('explore_tab_${law.actCode}'),
                onTap: () => selectLaw(law.actCode),
                borderRadius: BorderRadius.circular(24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      law.shortName,
                      style: TextStyle(
                        color: isSelected
                            ? (isDark ? AppColors.darkBackground : AppColors.white)
                            : (isDark ? AppColors.darkTextSecondary : AppColors.legalNavy),
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 14,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme, bool isDark, LawMetadata activeLaw) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        onSubmitted: _executeSearch,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search within ${activeLaw.shortName}...',
          hintStyle: TextStyle(
            fontSize: 13.5,
            color: isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
          ),
          prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.antiqueGold),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  key: const Key('explore_search_clear_button'),
                  icon: const Icon(Icons.clear, size: 18),
                  tooltip: 'Clear search',
                  onPressed: _clearSearch,
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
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
        padding: EdgeInsets.symmetric(vertical: 40),
        child: LoadingView(message: 'Searching provisions...'),
      );
    }

    if (_searchErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: ErrorView(
          message: _searchErrorMessage!,
          onRetry: () => _executeSearch(_currentSearchQuery),
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: EmptyState(
          icon: Icons.search_off_outlined,
          title: 'No ${activeLaw.shortName} provisions found',
          message: 'No sections in ${activeLaw.shortName} matched "$_currentSearchQuery".',
          actionLabel: 'Clear Search',
          onAction: _clearSearch,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(
            '${_searchResults.length} matching sections in ${activeLaw.shortName}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
        ),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          itemCount: _searchResults.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final section = _searchResults[index];
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: ListTile(
                key: Key('search_result_${activeLaw.actCode}_${section.sectionNumber}'),
                onTap: () => _openSectionDetail(section.sectionNumber),
                leading: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurfaceVariant : AppColors.lightSurfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '§ ${section.sectionNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppColors.antiqueGold,
                    ),
                  ),
                ),
                title: Text(
                  section.headingEn,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildChapterAccordion(
    ThemeData theme,
    bool isDark,
    LawMetadata activeLaw,
  ) {
    if (_isLoadingChapters) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: LoadingView(
          message: 'Loading ${activeLaw.shortName} chapters...',
        ),
      );
    }

    if (_chaptersErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: ErrorView(
          message: _chaptersErrorMessage!,
          onRetry: () => _loadChaptersForAct(_selectedAct),
        ),
      );
    }

    if (_chapters.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: EmptyState(
          icon: Icons.menu_book_outlined,
          title: 'No chapters available',
          message: 'No chapters found for ${activeLaw.officialTitle}.',
          actionLabel: 'Retry',
          onAction: () => _loadChaptersForAct(_selectedAct),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(
            'CHAPTERS (${_chapters.length})',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold,
            ),
          ),
        ),
        ..._chapters.map((chapter) {
          final isExpanded = _expandedChapterNumber == chapter.chapterNumber;
          final cacheKey = '${_selectedAct}_${chapter.chapterNumber}';
          final sections = _chapterSectionsCache[cacheKey];

          return ExpandableChapterCard(
            chapter: chapter,
            isExpanded: isExpanded,
            isLoadingSections: isExpanded && _isLoadingChapterSections && sections == null,
            sections: sections,
            onToggle: () => _toggleChapterExpansion(chapter.chapterNumber),
            onSectionTap: _openSectionDetail,
          );
        }),
      ],
    );
  }
}
