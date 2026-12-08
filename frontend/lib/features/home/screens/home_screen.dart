import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../browse/screens/explore_laws_screen.dart';
import '../../history/controllers/history_controller.dart';
import '../../history/models/history_item.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../widgets/law_card.dart';

/// Primary functional Home Dashboard for LexIndia-AI (Nyaya Mitra).
///
/// Features:
/// - Nyaya Mitra brand identity with bilingual (Telugu/English) scales of justice emblem.
/// - Universal search bar querying across BNS, BNSS, and BSA provisions.
/// - Three visually differentiated law cards:
///   1. Bharatiya Nyaya Sanhita, 2023 (Deep Navy)
///   2. Bharatiya Nagarik Suraksha Sanhita, 2023 (Warm Golden Yellow)
///   3. Bharatiya Sakshya Adhiniyam, 2023 (Light Ivory / Cream)
/// - One-tap card navigation to the shared Explore Laws screen with preselected statute.
/// - Recently viewed provisions (up to 5 unique items, most recent first).
/// - Saved provisions summary with exact singular/plural counts and direct navigation.
/// - Clean first-launch guidance when history or bookmarks are empty.
/// - Operates fully offline using cached local controller state.
class HomeScreen extends StatefulWidget {
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final SectionRepository? sectionRepository;
  final LanguageController? languageController;
  final void Function(String query)? onSearchSubmitted;
  final VoidCallback? onBrowsePressed;
  final VoidCallback? onSavedPressed;
  final void Function(String actCode)? onLawSelected;

  const HomeScreen({
    super.key,
    this.bookmarkController,
    this.historyController,
    this.sectionRepository,
    this.languageController,
    this.onSearchSubmitted,
    this.onBrowsePressed,
    this.onSavedPressed,
    this.onLawSelected,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late final BookmarkController _bookmarkController;
  late final HistoryController _historyController;
  bool _ownsBookmarkController = false;
  bool _ownsHistoryController = false;

  @override
  void initState() {
    super.initState();
    if (widget.bookmarkController != null) {
      _bookmarkController = widget.bookmarkController!;
      _ownsBookmarkController = false;
    } else {
      _bookmarkController = BookmarkController();
      _ownsBookmarkController = true;
    }
    if (!_bookmarkController.isInitialized) {
      if (_ownsBookmarkController) {
        _bookmarkController.initialize();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_bookmarkController.isInitialized) {
            _bookmarkController.initialize();
          }
        });
      }
    }

    if (widget.historyController != null) {
      _historyController = widget.historyController!;
      _ownsHistoryController = false;
    } else {
      _historyController = HistoryController();
      _ownsHistoryController = true;
    }
    if (!_historyController.isInitialized) {
      if (_ownsHistoryController) {
        _historyController.initialize();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_historyController.isInitialized) {
            _historyController.initialize();
          }
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookmarkController != widget.bookmarkController &&
        widget.bookmarkController != null) {
      if (_ownsBookmarkController) {
        _bookmarkController.dispose();
      }
      _bookmarkController = widget.bookmarkController!;
      _ownsBookmarkController = false;
      if (!_bookmarkController.isInitialized) {
        _bookmarkController.initialize();
      }
    }

    if (oldWidget.historyController != widget.historyController &&
        widget.historyController != null) {
      if (_ownsHistoryController) {
        _historyController.dispose();
      }
      _historyController = widget.historyController!;
      _ownsHistoryController = false;
      if (!_historyController.isInitialized) {
        _historyController.initialize();
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_ownsBookmarkController) {
      _bookmarkController.dispose();
    }
    if (_ownsHistoryController) {
      _historyController.dispose();
    }
    super.dispose();
  }

  void _handleSearchSubmit(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _searchFocusNode.unfocus();
    if (widget.onSearchSubmitted != null) {
      widget.onSearchSubmitted!(trimmed);
    } else if (widget.onBrowsePressed != null) {
      widget.onBrowsePressed!();
    }
  }

  void _openLaw(String actCode) {
    if (widget.onLawSelected != null) {
      widget.onLawSelected!(actCode);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ExploreLawsScreen(
            initialAct: actCode,
            repository: widget.sectionRepository,
            bookmarkController: _bookmarkController,
            historyController: _historyController,
            languageController: widget.languageController,
          ),
        ),
      );
    }
  }

  void _openSectionDetail(dynamic sectionNumber, {String act = 'bns'}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: sectionNumber,
          act: act,
          repository: widget.sectionRepository ?? SectionRepository(),
          bookmarkController: _bookmarkController,
          historyController: _historyController,
          languageController: widget.languageController,
        ),
      ),
    );
  }

  String _formatSavedCount(int count) {
    if (count == 0) {
      return 'No saved provisions';
    } else if (count == 1) {
      return '1 provision saved';
    } else {
      return '$count provisions saved';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('LexIndia-AI')),
      body: ListenableBuilder(
        listenable: Listenable.merge([_bookmarkController, _historyController]),
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Reference-Matched Brand Identity Banner (NYAYA MITRA)
                _buildNyayaMitraHeader(theme, isDark),
                const SizedBox(height: 12),

                // 2. Universal Multi-Law Search Bar
                _buildUniversalSearchBar(theme, isDark),
                const SizedBox(height: 12),

                // 3. Quick Browse Shortcut (Preserves test compatibility)
                _buildBrowseShortcut(theme, isDark),
                const SizedBox(height: 18),

                // 4. Three Distinct Law Cards
                _buildThreeLawCards(theme, isDark),
                const SizedBox(height: 24),

                // 5. Recently Viewed Provisions Section (max 5)
                _buildRecentSection(theme, isDark),
                const SizedBox(height: 24),

                // 6. Saved Provisions Summary Card
                _buildSavedSection(theme, isDark),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Reference-matched Header with scales emblem, Telugu script, and English Nyaya Mitra branding.
  Widget _buildNyayaMitraHeader(ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  const Color(0xFF14253F),
                  const Color(0xFF1B355A),
                  const Color(0xFF0C1726),
                ]
              : [
                  const Color(0xFF8A641B),
                  const Color(0xFFA67B24),
                  const Color(0xFF755415),
                ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Scales of Justice Emblem
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.antiqueGoldLight.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.balance,
              color: AppColors.antiqueGoldLight,
              size: 22,
            ),
          ),
          const SizedBox(height: 6),

          // Telugu script: న్యాయమిత్ర
          const Text(
            'న్యాయమిత్ర',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),

          // English NYAYA MITRA
          const Text(
            'NYAYA MITRA',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 2),

          // Tagline
          Text(
            'Your Guide to New Indian Laws',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),

          const SizedBox(height: 8),
          // Legal disclaimer and subtitle (preserves test verification)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              children: [
                const Text(
                  'BHARATIYA NYAYA SANHITA, 2023',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  'Legal Reference Application',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 8.5,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Legal information reference only. Not legal advice.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 8,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Universal Search Bar querying across BNS, BNSS, and BSA
  Widget _buildUniversalSearchBar(ThemeData theme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Find Legal Provision',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextField(
            key: const Key('home_search_input'),
            controller: _searchController,
            focusNode: _searchFocusNode,
            textInputAction: TextInputAction.search,
            onSubmitted: _handleSearchSubmit,
            decoration: InputDecoration(
              hintText: 'Search sections, offences, or keywords...',
              hintStyle: TextStyle(
                color: isDark
                    ? AppColors.darkTextMuted
                    : AppColors.lightTextMuted,
                fontSize: 13.5,
              ),
              prefixIcon: const Icon(
                Icons.search,
                color: AppColors.antiqueGold,
                size: 22,
              ),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, _) {
                  final hasText = value.text.isNotEmpty;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasText)
                        IconButton(
                          key: const Key('home_search_clear_button'),
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        ),
                      IconButton(
                        key: const Key('home_search_submit_button'),
                        icon: const Icon(Icons.arrow_forward, size: 20),
                        color: AppColors.antiqueGold,
                        tooltip: 'Search provisions',
                        onPressed: () =>
                            _handleSearchSubmit(_searchController.text),
                      ),
                    ],
                  );
                },
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Three vertically stacked, visually distinct Law Cards
  Widget _buildThreeLawCards(ThemeData theme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'SELECT A STATUTE',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: isDark
                  ? AppColors.antiqueGoldLight
                  : AppColors.antiqueGold,
            ),
          ),
        ),
        // 1. BNS Card
        LawCard(law: LawMetadata.bns, onTap: () => _openLaw('bns')),
        const SizedBox(height: 12),

        // 2. BNSS Card
        LawCard(law: LawMetadata.bnss, onTap: () => _openLaw('bnss')),
        const SizedBox(height: 12),

        // 3. BSA Card
        LawCard(law: LawMetadata.bsa, onTap: () => _openLaw('bsa')),
      ],
    );
  }

  /// Browse shortcut card (retains test compatibility for "Browse 358 BNS Sections")
  Widget _buildBrowseShortcut(ThemeData theme, bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.menu_book,
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.antiqueGold,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'QUICK ACCESS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.antiqueGold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Browse all chapters and sections across BNS, BNSS, and BSA.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  if (widget.onBrowsePressed != null) {
                    widget.onBrowsePressed!();
                  } else {
                    _openLaw('bns');
                  }
                },
                icon: const Icon(Icons.explore_outlined, size: 18),
                label: const Text('Browse 358 BNS Sections'),
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.legalNavy,
                  foregroundColor: isDark
                      ? AppColors.darkBackground
                      : AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentSection(ThemeData theme, bool isDark) {
    final recentItems = _historyController.history.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Recently Viewed',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (recentItems.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceVariant
                      : AppColors.lightSurfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${recentItems.length} recent',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.antiqueGold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (recentItems.isEmpty)
          _buildEmptyHistoryCard(theme, isDark)
        else
          ...recentItems.map(
            (item) => _buildRecentItemCard(item, theme, isDark),
          ),
      ],
    );
  }

  Widget _buildEmptyHistoryCard(ThemeData theme, bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Row(
          children: [
            Icon(
              Icons.history,
              size: 28,
              color: isDark
                  ? AppColors.darkTextMuted
                  : AppColors.lightTextMuted,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No recently viewed provisions',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Provisions you read will appear here for fast access.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentItemCard(HistoryItem item, ThemeData theme, bool isDark) {
    final language = widget.languageController?.defaultLanguage ?? 'en';
    final heading = item.getHeading(language);

    final actUpper = item.actCode.toUpperCase();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        key: Key(
          item.actCode == 'bns'
              ? 'recent_section_card_${item.sectionNumber}'
              : 'recent_section_card_${item.actCode}_${item.sectionNumber}',
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () =>
              _openSectionDetail(item.sectionNumber, act: item.actCode),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.lightSurfaceVariant,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$actUpper SECTION ${item.sectionNumber}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.legalNavy,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        heading,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (item.hasTelugu && language == 'te') ...[
                        const SizedBox(height: 2),
                        Text(
                          item.headingEn,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppColors.darkTextMuted
                                : AppColors.lightTextMuted,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 14,
                  color: isDark
                      ? AppColors.darkTextMuted
                      : AppColors.lightTextMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSavedSection(ThemeData theme, bool isDark) {
    final bookmarks = _bookmarkController.bookmarks;
    final count = bookmarks.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Saved Provisions',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (count > 0 && widget.onSavedPressed != null) ...[
              const SizedBox(width: 8),
              TextButton.icon(
                key: const Key('home_view_all_saved_button'),
                icon: const Icon(Icons.arrow_forward, size: 14),
                label: const Text('View All'),
                onPressed: widget.onSavedPressed,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Card(
          key: const Key('home_saved_summary_card'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: count == 0
                ? Row(
                    children: [
                      Icon(
                        Icons.bookmark_border,
                        size: 28,
                        color: isDark
                            ? AppColors.darkTextMuted
                            : AppColors.lightTextMuted,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatSavedCount(0),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tap the bookmark icon on any section while reading to save it here for quick reference.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? AppColors.darkTextMuted
                                    : AppColors.lightTextMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.antiqueGold.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.bookmark,
                              color: AppColors.antiqueGold,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatSavedCount(count),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Access your pinned provisions anytime offline.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.lightTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.onSavedPressed != null)
                            FilledButton.tonal(
                              key: const Key('home_open_saved_button'),
                              onPressed: widget.onSavedPressed,
                              child: const Text('Open'),
                            ),
                        ],
                      ),
                      if (count > 0) ...[
                        const SizedBox(height: 12),
                        const Divider(),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: bookmarks.take(4).map((b) {
                            final actCode = b.actCode.trim().toLowerCase();
                            final actPrefix = actCode.toUpperCase();
                            return ActionChip(
                              key: Key(
                                'saved_preview_chip_${actCode}_${b.sectionNumber}',
                              ),
                              avatar: const Icon(
                                Icons.bookmark,
                                size: 13,
                                color: AppColors.antiqueGold,
                              ),
                              label: Text(
                                '$actPrefix Section ${b.sectionNumber}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              tooltip:
                                  'Open $actPrefix Section ${b.sectionNumber}: ${b.headingEn}',
                              onPressed: () => _openSectionDetail(
                                b.sectionNumber,
                                act: actCode,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
