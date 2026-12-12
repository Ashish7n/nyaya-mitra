import '../../../core/utils/nav_guard.dart';
import '../../../core/utils/section_heading.dart';
import 'package:flutter/material.dart';

import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/reveal.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../browse/screens/explore_laws_screen.dart';
import '../../history/controllers/history_controller.dart';
import '../../history/models/history_item.dart';
import '../../history/screens/history_screen.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../widgets/home_hero.dart';
import '../widgets/home_law_card.dart';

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
  late BookmarkController _bookmarkController;
  late HistoryController _historyController;

  bool _ownsBookmarkController = false;
  bool _ownsHistoryController = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        HomeEntrance.played = true;
      }
    });

    _initializeControllers();
  }

  void _initializeControllers() {
    if (widget.bookmarkController != null) {
      _bookmarkController = widget.bookmarkController!;
    } else {
      _bookmarkController = BookmarkController();
      _ownsBookmarkController = true;
    }

    if (!_bookmarkController.isInitialized) {
      if (_ownsBookmarkController) {
        _bookmarkController.initialize();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_bookmarkController.isInitialized) {
            _bookmarkController.initialize();
          }
        });
      }
    }

    if (widget.historyController != null) {
      _historyController = widget.historyController!;
    } else {
      _historyController = HistoryController();
      _ownsHistoryController = true;
    }

    if (!_historyController.isInitialized) {
      if (_ownsHistoryController) {
        _historyController.initialize();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_historyController.isInitialized) {
            _historyController.initialize();
          }
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.bookmarkController != widget.bookmarkController) {
      if (_ownsBookmarkController) {
        _bookmarkController.dispose();
      }

      if (widget.bookmarkController != null) {
        _bookmarkController = widget.bookmarkController!;
        _ownsBookmarkController = false;
      } else {
        _bookmarkController = BookmarkController();
        _ownsBookmarkController = true;
      }

      if (!_bookmarkController.isInitialized) {
        _bookmarkController.initialize();
      }
    }

    if (oldWidget.historyController != widget.historyController) {
      if (_ownsHistoryController) {
        _historyController.dispose();
      }

      if (widget.historyController != null) {
        _historyController = widget.historyController!;
        _ownsHistoryController = false;
      } else {
        _historyController = HistoryController();
        _ownsHistoryController = true;
      }

      if (!_historyController.isInitialized) {
        _historyController.initialize();
      }
    }
  }

  @override
  void dispose() {
    if (_ownsBookmarkController) {
      _bookmarkController.dispose();
    }

    if (_ownsHistoryController) {
      _historyController.dispose();
    }

    super.dispose();
  }

  void _openLaw(String actCode) {
    if (widget.onLawSelected != null) {
      widget.onLawSelected!(actCode);
      return;
    }

    if (widget.onBrowsePressed != null) {
      widget.onBrowsePressed!();
      return;
    }

    NavGuard.push(
      context,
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

  void _openSectionDetail(dynamic sectionNumber, {String act = 'bns'}) {
    NavGuard.push(
      context,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _bookmarkController,
            _historyController,
          ]),
          builder: (context, _) {
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader(
                    title: 'Home',
                    subtitle: 'Indian criminal law, clearly explained.',
                    backdrop: false,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Reveal(
                          order: 1,
                          enabled: !HomeEntrance.played,
                          child: const HomeHero(),
                        ),
                        const SizedBox(height: 28),

                        Reveal(
                          order: 2,
                          enabled: !HomeEntrance.played,
                          child: Text(
                            'Explore Indian Laws',
                            style:
                                AppTypography.legislationHeadline(
                                  context,
                                  color: isDark
                                      ? AppColors.darkTextPrimary
                                      : AppColors.legalNavy,
                                ).copyWith(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        for (final (i, law) in [
                          LawMetadata.bns,
                          LawMetadata.bnss,
                          LawMetadata.bsa,
                        ].indexed) ...[
                          Reveal(
                            order: 3 + i,
                            enabled: !HomeEntrance.played,
                            child: HomeLawCard(
                              law: law,
                              shade: i,
                              onTap: () => _openLaw(law.actCode),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        const SizedBox(height: 12),

                        Reveal(
                          order: 6,
                          enabled: !HomeEntrance.played,
                          child: _buildRecentSection(theme, isDark),
                        ),

                        const SizedBox(height: 24),

                        Reveal(
                          order: 7,
                          enabled: !HomeEntrance.played,
                          child: _buildSavedSection(theme, isDark),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _sectionHeading(
    String text,
    ThemeData theme,
    bool isDark, {
    VoidCallback? onViewAll,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.legislationHeadline(
                context,
                color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
              ).copyWith(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          if (onViewAll != null)
            TextButton(
              onPressed: onViewAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'View All',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.antiqueGold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _provisionRow({
    required Key key,
    required String act,
    required dynamic number,
    required String heading,
    required VoidCallback onTap,
    required ThemeData theme,
    required bool isDark,
    bool saved = false,
  }) {
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;

    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: line)),
        ),
        child: Row(
          children: [
            if (saved)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Icon(Icons.bookmark, size: 16, color: gold),
              ),

            SizedBox(
              width: 50,
              child: Text(
                act.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: gold,
                ),
              ),
            ),

            SizedBox(
              width: 44,
              child: Text(
                '$number',
                style: TextStyle(
                  fontFamily: AppTypography.displaySerifFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.legalNavy,
                ),
              ),
            ),

            Expanded(
              child: Text(
                heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentSection(ThemeData theme, bool isDark) {
    final items = _historyController.history.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeading(
          'Continue Reading',
          theme,
          isDark,
          onViewAll: items.isEmpty
              ? null
              : () {
                  NavGuard.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => HistoryScreen(
                        historyController: _historyController,
                        bookmarkController: _bookmarkController,
                        languageController: widget.languageController,
                      ),
                    ),
                  );
                },
        ),

        if (items.isEmpty)
          _buildEmptyHistoryCard(theme, isDark)
        else
          ...items.map((item) => _buildRecentItemCard(item, theme, isDark)),
      ],
    );
  }

  Widget _buildEmptyHistoryCard(ThemeData theme, bool isDark) {
    return Container(
      key: const Key('home_empty_history'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
      ),
      child: Text(
        'Your reading journey starts here',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildRecentItemCard(HistoryItem item, ThemeData theme, bool isDark) {
    return _provisionRow(
      key: Key('recent_${item.actCode}_${item.sectionNumber}'),
      act: item.actCode,
      number: item.sectionNumber,
      heading: item.headingEn.trim().isNotEmpty
          ? displaySectionHeading(item.headingEn)
          : 'Section ${item.sectionNumber}',
      onTap: () => _openSectionDetail(item.sectionNumber, act: item.actCode),
      theme: theme,
      isDark: isDark,
    );
  }

  Widget _buildSavedSection(ThemeData theme, bool isDark) {
    final saved = _bookmarkController.bookmarks.toList()
      ..sort((a, b) => b.bookmarkedAt.compareTo(a.bookmarkedAt));

    final items = saved.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeading(
          'Saved Provisions',
          theme,
          isDark,
          onViewAll: saved.isNotEmpty ? widget.onSavedPressed : null,
        ),

        if (items.isEmpty)
          Container(
            key: const Key('home_empty_saved'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
            ),
            child: Text(
              'No saved provisions yet',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else
          ...items.map(
            (bookmark) => _provisionRow(
              key: Key('saved_${bookmark.actCode}_${bookmark.sectionNumber}'),
              act: bookmark.actCode,
              number: bookmark.sectionNumber,
              heading: bookmark.headingEn.trim().isNotEmpty
                  ? displaySectionHeading(bookmark.headingEn)
                  : 'Section ${bookmark.sectionNumber}',
              onTap: () => _openSectionDetail(
                bookmark.sectionNumber,
                act: bookmark.actCode,
              ),
              theme: theme,
              isDark: isDark,
              saved: true,
            ),
          ),
      ],
    );
  }
}
