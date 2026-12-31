import '../../../shared/widgets/app_snack.dart';
import '../../../shared/widgets/no_copy_shield.dart';
import '../../../shared/widgets/delayed_appear.dart';
import '../models/law_metadata.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/language_provider.dart';
import '../../../core/providers/reading_scale_provider.dart';
import '../../bookmarks/providers/bookmark_provider.dart';
import '../../history/providers/history_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../navigation/section_nav.dart';
import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/loading_view.dart';
import '../models/legal_section.dart';
import '../services/approved_content.dart';
import '../../account/providers/account_provider.dart';
import '../../account/services/admin_navigation.dart';
import '../../admin/section_video.dart';
import '../services/section_repository.dart';
import '../widgets/section_detail_panels.dart';
import '../widgets/section_text_view.dart';
import '../../../core/utils/nav_guard.dart';
import '../../../core/utils/section_heading.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../bookmarks/models/bookmarked_section.dart';
import '../../history/controllers/history_controller.dart';
import '../../history/models/history_item.dart';

/// Screen displaying the full legal provision text, language switching,
/// translation verification status, source provenance, copy capabilities,
/// and sequential Previous/Next BNS section navigation.
class SectionDetailScreen extends ConsumerStatefulWidget {
  final dynamic sectionNumber;
  final SectionRepository? repository;
  final BookmarkController? bookmarkController;
  final HistoryController? historyController;
  final LanguageController? languageController;
  final String? initialLanguage;
  final int minSectionNumber;
  final int maxSectionNumber;
  final String? act;

  /// Saved provisions in Bookmarks order. When set, Previous and Next walk
  /// this list only (and may cross from one law to another).
  final List<({String act, dynamic number})>? bookmarkSequence;

  /// Shared-element tag from the list row that opened this section.
  final String? heroTag;

  const SectionDetailScreen({
    super.key,
    required this.sectionNumber,
    this.repository,
    this.bookmarkController,
    this.historyController,
    this.languageController,
    this.initialLanguage,
    this.minSectionNumber = 1,
    this.maxSectionNumber = 358,
    this.act,
    this.bookmarkSequence,
    this.heroTag,
  });

  /// Pushes a guarded route to view [sectionNumber] under [act].
  static Future<T?> push<T>(
    BuildContext context, {
    required dynamic sectionNumber,
    String? act,
    SectionRepository? repository,
    BookmarkController? bookmarkController,
    HistoryController? historyController,
    LanguageController? languageController,
    String? initialLanguage,
    int minSectionNumber = 1,
    int maxSectionNumber = 358,
    List<({String act, dynamic number})>? bookmarkSequence,
    String? heroTag,
  }) {
    return NavGuard.push<T>(
      context,
      MaterialPageRoute<T>(
        builder: (_) => SectionDetailScreen(
          sectionNumber: sectionNumber,
          act: act,
          repository: repository,
          bookmarkController: bookmarkController,
          historyController: historyController,
          languageController: languageController,
          initialLanguage: initialLanguage,
          minSectionNumber: minSectionNumber,
          maxSectionNumber: maxSectionNumber,
          bookmarkSequence: bookmarkSequence,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  ConsumerState<SectionDetailScreen> createState() =>
      SectionDetailScreenState();
}

class SectionDetailScreenState extends ConsumerState<SectionDetailScreen> {
  late SectionRepository _repository;
  BookmarkController? _bookmarkController;
  HistoryController? _historyController;
  final ScrollController _scrollController = ScrollController();

  late dynamic _currentSectionNumber;
  dynamic _pendingSectionNumber;
  late String _currentLanguage;
  bool _isLoading = true;
  String _loadingMessage = 'Loading section provision...';
  String? _errorMessage;

  BnsSectionDetail? _detail;
  BnsLanguageSection? _languageSection;

  // Stale response protection tokens
  int _languageRequestId = 0;
  int _navigationRequestId = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(readingScaleProvider.notifier).initialize();
      }
    });
    _currentSectionNumber = widget.sectionNumber;
    _currentLanguage =
        widget.initialLanguage ??
        widget.languageController?.defaultLanguage ??
        ref.read(languageProvider);
    if (!LawMetadata.forAct((widget.act ?? 'bns').toLowerCase()).hasTelugu) {
      _currentLanguage = 'en';
    }
    final SectionRepository baseRepo =
        widget.repository ?? ref.read(sectionRepositoryProvider);
    _repository = (widget.act != null && widget.act!.isNotEmpty)
        ? baseRepo.withAct(widget.act!)
        : baseRepo;

    _bookmarkController = widget.bookmarkController;
    final bm = _bookmarkController;
    if (bm != null) {
      bm.addListener(_onBookmarkChanged);
      if (!bm.isInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !bm.isInitialized) {
            bm.initialize();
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

    _historyController = widget.historyController;
    final hist = _historyController;
    if (hist != null) {
      if (!hist.isInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !hist.isInitialized) {
            hist.initialize();
          }
        });
      }
    } else {
      Future.microtask(() {
        if (mounted && !ref.read(historyProvider).isInitialized) {
          ref.read(historyProvider.notifier).initialize();
        }
      });
    }

    _loadInitialData();
  }

  void _onBookmarkChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SectionDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookmarkController != widget.bookmarkController) {
      oldWidget.bookmarkController?.removeListener(_onBookmarkChanged);
      _bookmarkController = widget.bookmarkController;
      final bm = _bookmarkController;
      if (bm != null) {
        bm.addListener(_onBookmarkChanged);
        if (!bm.isInitialized) {
          bm.initialize();
        }
      }
    }
    if (oldWidget.historyController != widget.historyController) {
      _historyController = widget.historyController;
      final hist = _historyController;
      if (hist != null && !hist.isInitialized) {
        hist.initialize();
      }
    }
    if (oldWidget.act != widget.act) {
      final SectionRepository baseRepo =
          widget.repository ?? ref.read(sectionRepositoryProvider);
      _repository = (widget.act != null && widget.act!.isNotEmpty)
          ? baseRepo.withAct(widget.act!)
          : baseRepo;
      _loadInitialData();
    }
    if (oldWidget.sectionNumber != widget.sectionNumber) {
      _currentSectionNumber = widget.sectionNumber;
      _loadInitialData();
    }
  }

  @override
  void dispose() {
    _bookmarkController?.removeListener(_onBookmarkChanged);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    _loadingMessage = 'Loading section provision...';
    await _fetchSectionData(_currentSectionNumber, isInitial: true);
  }

  Future<void> _fetchSectionData(
    dynamic sectionNumber, {
    bool isInitial = false,
  }) async {
    final requestId = ++_navigationRequestId;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _pendingSectionNumber = sectionNumber;
      if (isInitial) {
        _loadingMessage = 'Loading section provision...';
      } else {
        _loadingMessage = 'Loading Section $sectionNumber provision...';
      }
    });

    try {
      // Fetch full detail for provenance source and updated_at
      final detail = await _repository.getSectionDetail(sectionNumber);
      // Fetch provision in currently selected language
      final langSection = await _repository.getSectionByLanguage(
        sectionNumber,
        _currentLanguage,
      );

      if (!mounted || requestId != _navigationRequestId) return;

      setState(() {
        _currentSectionNumber = sectionNumber;
        _pendingSectionNumber = null;
        _detail = detail;
        _prevChapter = null;
        _nextChapter = null;
        _languageSection = langSection;
        _isLoading = false;
        _errorMessage = null;
      });

      // Record viewing history for successfully loaded section
      _recordHistoryVisit(detail);
      _loadNeighbourChapters();

      // Reset scroll position to top of new section
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0.0);
        }
      });
    } on NotFoundException {
      if (!mounted || requestId != _navigationRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Section $sectionNumber was not found in the BNS database.';
      });
    } on NetworkException catch (e) {
      if (!mounted || requestId != _navigationRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } on ApiException catch (e) {
      if (!mounted || requestId != _navigationRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted || requestId != _navigationRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'An unexpected error occurred while loading section $sectionNumber.';
      });
    }
  }

  int get _effectiveMaxSectionNumber {
    final actClean = widget.act?.trim().toLowerCase();
    if (actClean == 'bnss') {
      return widget.maxSectionNumber == 358 ? 531 : widget.maxSectionNumber;
    }
    if (actClean == 'bsa') {
      return widget.maxSectionNumber == 358 ? 170 : widget.maxSectionNumber;
    }
    return widget.maxSectionNumber;
  }

  Future<void> _navigateToSection(dynamic targetSection) async {
    final int? numVal = targetSection is int
        ? targetSection
        : int.tryParse(targetSection.toString());
    if (numVal != null &&
        (numVal < widget.minSectionNumber ||
            numVal > _effectiveMaxSectionNumber)) {
      return;
    }
    await _fetchSectionData(targetSection);
  }

  @visibleForTesting
  Future<void> navigateToSectionForTesting(dynamic targetSection) async {
    await _navigateToSection(targetSection);
  }

  @visibleForTesting
  bool get isLoadingForTesting => _isLoading;

  @visibleForTesting
  String? get errorMessageForTesting => _errorMessage;

  @visibleForTesting
  BnsSectionDetail? get detailForTesting => _detail;

  @visibleForTesting
  HistoryController? get historyControllerForTesting => _historyController;

  @visibleForTesting
  String get currentLanguageForTesting => _currentLanguage;

  Future<void> _onLanguageChanged(String language) async {
    if (_currentLanguage == language) return;
    _navDirection = 0;

    final requestId = ++_languageRequestId;
    setState(() {
      _currentLanguage = language;
      _isLoading = true;
      _loadingMessage = 'Updating language provision...';
      _errorMessage = null;
    });

    try {
      final langSection = await _repository.getSectionByLanguage(
        _currentSectionNumber,
        language,
      );

      if (!mounted || requestId != _languageRequestId) return;

      setState(() {
        _languageSection = langSection;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || requestId != _languageRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted || requestId != _languageRequestId) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load $language version. Please try again.';
      });
    }
  }

  String get _resolvedActCode {
    final fromDetail = _detail?.actCode?.trim().toLowerCase();
    if (fromDetail != null && fromDetail.isNotEmpty) return fromDetail;
    final fromWidget = widget.act?.trim().toLowerCase();
    if (fromWidget != null && fromWidget.isNotEmpty) return fromWidget;
    return 'bns';
  }

  String get _resolvedActPrefix => _resolvedActCode.toUpperCase();

  Future<void> _toggleBookmark() async {
    final detail = _detail;
    if (detail == null) return;

    final actCode = _resolvedActCode;
    final actPrefix = _resolvedActPrefix;
    final bookmark = BookmarkedSection.fromDetail(detail, actCode: actCode);

    try {
      final legacy = _bookmarkController;
      final isNowSaved = legacy != null
          ? await legacy.toggleBookmark(bookmark)
          : await ref.read(bookmarkProvider.notifier).toggleBookmark(bookmark);
      if (!mounted) return;

      AppSnack.show(
        context,
        isNowSaved
            ? '$actPrefix Section ${detail.sectionNumber} saved to bookmarks'
            : '$actPrefix Section ${detail.sectionNumber} removed from bookmarks',
        kind: SnackKind.success,
      );
    } catch (e) {
      if (!mounted) return;

      AppSnack.show(
        context,
        'Failed to update bookmark. Please try again.',
        kind: SnackKind.error,
        actionLabel: 'Retry',
        onAction: _toggleBookmark,
      );
    }
  }

  Future<void> _recordHistoryVisit(BnsSectionDetail detail) async {
    try {
      final act =
          (detail.actCode != null && detail.actCode!.isNotEmpty
                  ? detail.actCode!
                  : widget.act ?? 'bns')
              .trim()
              .toLowerCase();
      final historyItem = HistoryItem.fromDetail(detail, actCode: act);
      final legacy = _historyController;
      if (legacy != null) {
        await legacy.recordVisit(historyItem);
      } else {
        await ref.read(historyProvider.notifier).recordVisit(historyItem);
      }
    } catch (_) {
      // Non-fatal: persistence failure should not disrupt legal provision reading
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(approvedContentProvider);
    final canEdit = canEditContent(
      ref.watch(accountControllerProvider).profile?.role,
    );
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final legacyBm = _bookmarkController;
    final isSaved = legacyBm != null
        ? (_resolvedActCode == 'bns'
              ? legacyBm.isBookmarked(_currentSectionNumber)
              : legacyBm.isBookmarkedForAct(
                  _currentSectionNumber,
                  _resolvedActCode,
                ))
        : ref.watch(
            isBookmarkedProvider((
              actCode: _resolvedActCode,
              sectionNumber: _currentSectionNumber.toString(),
            )),
          );

    return Scaffold(
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            child: _buildBottomNavigation(theme, isDark),
          ),
        ),
      ),
      body: NoCopyShield(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('section_back_button'),
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Back',
                      iconSize: 24,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    if (canEdit && _detail != null)
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Edit provision',
                        onPressed: () => openAdminPanel(
                          context,
                          act: _resolvedActCode,
                          section: _currentSectionNumber.toString(),
                          language: _currentLanguage,
                        ),
                      ),
                    IconButton(
                      key: const Key('bookmark_action_button'),
                      icon: Icon(
                        isSaved ? Icons.bookmark : Icons.bookmark_outline,
                        color: isSaved ? AppColors.antiqueGold : null,
                      ),
                      tooltip: isSaved ? 'Remove bookmark' : 'Bookmark section',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed:
                          (_isLoading ||
                              _errorMessage != null ||
                              _detail == null)
                          ? null
                          : _toggleBookmark,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(
                      ref.watch(readingScaleProvider),
                    ),
                  ),
                  child: _buildBody(theme, isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, bool isDark) {
    if (_isLoading && _detail == null) {
      return DelayedAppear(
        delay: const Duration(milliseconds: 120),
        child: LoadingView(message: _loadingMessage),
      );
    }

    if (_errorMessage != null) {
      return ErrorView(
        message: _errorMessage!,
        onRetry: () => _fetchSectionData(
          _pendingSectionNumber ?? _currentSectionNumber,
          isInitial: _detail == null,
        ),
      );
    }

    final isUntranslatedTelugu =
        _currentLanguage == 'te' &&
        _approvedProvision == null &&
        (_languageSection?.isMissingTelugu ??
            (_detail?.hasValidTelugu != true));

    return _wrapContent(
      Column(
        children: [
          // Main Provision Body
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildIdentityBlock(theme, isDark),
                  if (_approvedProvision != null) ...[
                    Container(
                      key: const Key('approved_revision_notice'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.champagneTintDark
                            : AppColors.champagneTint,
                        borderRadius: BorderRadius.circular(6),
                        border: Border(
                          left: BorderSide(
                            width: 3,
                            color: isDark
                                ? AppColors.antiqueGoldLight
                                : AppColors.champagneGoldText,
                          ),
                        ),
                      ),
                      child: Text(
                        'Showing an approved content revision.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Untranslated Telugu Notice
                  if (isUntranslatedTelugu) ...[
                    _buildUntranslatedNotice(theme, isDark),
                    const SizedBox(height: 20),
                  ] else if (_currentLanguage == 'te') ...[
                    // Translated Telugu Notice & Label
                    _buildTranslationDisclaimerTag(theme, isDark),
                    const SizedBox(height: 10),
                    Text(
                      'TELUGU TEXT / TRANSLATION',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.antiqueGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],

                  if (!isUntranslatedTelugu)
                    _buildReadingSurface(theme, isDark),

                  // Structured IPC references, New Provision badge, and Keywords
                  if (_detail != null && _detail!.hasRelatedIpc) ...[
                    const SizedBox(height: 16),
                    _buildIpcPanel(isDark, _detail!),
                  ],

                  const SizedBox(height: 20),
                  if (_detail != null)
                    SectionVideoCard(
                      act: _resolvedActCode,
                      number: _currentSectionNumber.toString(),
                      canEdit: canEditContent(
                        ref.watch(accountControllerProvider).profile?.role,
                      ),
                    ),
                  const SizedBox(height: 16),
                  _buildDisclaimer(theme, isDark),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  NavTones? _lastTones;

  Widget _buildBottomNavigation(ThemeData theme, bool isDark) {
    // While a section loads, keep the previous colours (not red) and block taps.
    if (_isLoading && _lastTones != null) {
      return SectionNavButtons(tones: _lastTones!);
    }
    final int? currentNum = _currentSectionNumber is int
        ? _currentSectionNumber as int
        : int.tryParse(_currentSectionNumber.toString());

    // Continuous section navigation resolution across chapter boundaries
    dynamic prevSection = _detail?.previousSectionNumber;
    dynamic nextSection = _detail?.nextSectionNumber;

    if (prevSection == null &&
        _detail == null &&
        currentNum != null &&
        currentNum > widget.minSectionNumber) {
      prevSection = currentNum - 1;
    } else if (prevSection == null &&
        currentNum != null &&
        currentNum > widget.minSectionNumber &&
        _detail != null &&
        _detail!.previousSectionNumber == null &&
        _detail!.sectionNumber != 1) {
      prevSection = currentNum - 1;
    }

    if (nextSection == null &&
        _detail == null &&
        currentNum != null &&
        currentNum < _effectiveMaxSectionNumber) {
      nextSection = currentNum + 1;
    } else if (nextSection == null &&
        currentNum != null &&
        currentNum < _effectiveMaxSectionNumber &&
        _detail != null &&
        _detail!.nextSectionNumber == null &&
        _detail!.sectionNumber != _effectiveMaxSectionNumber) {
      nextSection = currentNum + 1;
    }

    final canGoPrevious = !_isLoading && _detail != null && prevSection != null;
    final canGoNext = !_isLoading && _detail != null && nextSection != null;

    final seq = widget.bookmarkSequence;
    if (seq != null) {
      final cur = (widget.act ?? 'bns').toLowerCase();
      final i = seq.indexWhere(
        (e) =>
            e.act.toLowerCase() == cur &&
            e.number.toString() == _currentSectionNumber.toString(),
      );
      final prev = i > 0 ? seq[i - 1] : null;
      final next = (i >= 0 && i < seq.length - 1) ? seq[i + 1] : null;
      final ready = !_isLoading && _detail != null;
      final seqTones = computeNavTones(
        hasPrevious: ready && prev != null,
        hasNext: ready && next != null,
        previousCrosses: prev != null && prev.act.toLowerCase() != cur,
        nextCrosses: next != null && next.act.toLowerCase() != cur,
      );
      if (ready) _lastTones = seqTones;
      return SectionNavButtons(
        key: const Key('section_nav_buttons'),
        tones: seqTones,
        onPrevious: ready && prev != null
            ? () {
                _navDirection = -1;
                _openSequenceEntry(prev, cur);
              }
            : null,
        onNext: ready && next != null
            ? () {
                _navDirection = 1;
                _openSequenceEntry(next, cur);
              }
            : null,
      );
    }
    final curChapter = _detail?.chapterNumber?.toString();
    final tones = computeNavTones(
      hasPrevious: canGoPrevious,
      hasNext: canGoNext,
      previousCrosses:
          canGoPrevious &&
          _prevChapter != null &&
          _prevChapter.toString() != curChapter,
      nextCrosses:
          canGoNext &&
          _nextChapter != null &&
          _nextChapter.toString() != curChapter,
    );
    if (_detail != null && !_isLoading) _lastTones = tones;
    return SectionNavButtons(
      key: const Key('section_nav_buttons'),
      tones: tones,
      onPrevious: canGoPrevious
          ? () {
              _navDirection = -1;
              _navigateToSection(prevSection);
            }
          : null,
      onNext: canGoNext
          ? () {
              _navDirection = 1;
              _navigateToSection(nextSection);
            }
          : null,
    );
  }

  dynamic _prevChapter;
  dynamic _nextChapter;
  int _neighbourGen = 0;

  Future<void> _loadNeighbourChapters() async {
    final gen = ++_neighbourGen;
    final d = _detail;
    if (d == null) return;
    final repo = _repository;
    Future<dynamic> chapterOf(dynamic n) async {
      if (n == null) return null;
      try {
        return (await repo.getSectionDetail(n)).chapterNumber;
      } catch (_) {
        return null;
      }
    }

    final p = await chapterOf(d.previousSectionNumber);
    final n = await chapterOf(d.nextSectionNumber);
    if (!mounted || gen != _neighbourGen) return;
    setState(() {
      _prevChapter = p;
      _nextChapter = n;
    });
  }

  bool _replacing = false;

  void _openSequenceEntry(({String act, dynamic number}) entry, String cur) {
    if (_replacing) return;
    final act = entry.act.toLowerCase();
    if (act == cur) {
      _fetchSectionData(entry.number);
      return;
    }
    final SectionRepository nextRepo =
        widget.repository ?? ref.read(sectionRepositoryProvider);
    _replacing = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: entry.number,
          act: act,
          minSectionNumber: 1,
          maxSectionNumber: LawMetadata.forAct(act).totalSections,
          repository: nextRepo.withAct(act),
          bookmarkController: widget.bookmarkController,
          historyController: widget.historyController,
          languageController: widget.languageController,
          bookmarkSequence: widget.bookmarkSequence,
        ),
      ),
    );
  }

  /// Bold first line of the reading surface ("103. Punishment for murder.").
  /// Skipped when the stored text already starts with the section number.
  String? _surfaceTitle() {
    final text = _getDisplayText();
    final num = _currentSectionNumber.toString();
    if (_approvedProvision == null &&
        RegExp('^\\s*${RegExp.escape(num)}\\.').hasMatch(text)) {
      return null;
    }
    final h = displaySectionHeading(_getDisplayHeading());
    if (h.isEmpty) return null;
    return '$num. $h.';
  }

  Widget _buildLanguagePills(bool isDark) => SectionLanguagePills(
    act: widget.act ?? 'bns',
    currentLanguage: _currentLanguage,
    isLoading: _isLoading,
    isDark: isDark,
    onLanguageChanged: _onLanguageChanged,
  );

  Widget _buildIpcPanel(bool isDark, BnsSectionDetail detail) =>
      RelatedIpcPanel(act: widget.act ?? 'bns', detail: detail, isDark: isDark);

  Widget _buildReadingSurface(ThemeData theme, bool isDark) {
    return Container(
      key: const Key('section_reading_surface'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: SelectionArea(
        contextMenuBuilder: (context, state) => const SizedBox.shrink(),
        child: StatuteText(
          title: _surfaceTitle(),
          text: _getDisplayText(),
          blocks: _approvedProvision?.blocks,
          isDark: isDark,
          isTelugu: _currentLanguage == 'te',
        ),
      ),
    );
  }

  Widget _buildDisclaimer(ThemeData theme, bool isDark) {
    return Text(
      'Statutory text is based on the original source document used by '
      'Nyaya Mitra. The Telugu translation has been independently prepared by '
      'Nyaya Mitra. Reasonable care has been taken, but translation '
      'discrepancies or errors may occur. For authoritative interpretation, '
      'refer to the official statutory publication.',
      key: const Key('section_disclaimer'),
      style: theme.textTheme.bodySmall?.copyWith(
        height: 1.6,
        color: isDark ? AppColors.darkTextMuted : AppColors.lightTextSecondary,
      ),
    );
  }

  Widget _buildIdentityBlock(ThemeData theme, bool isDark) {
    final act = (widget.act ?? 'bns').toLowerCase();
    final law = LawMetadata.forAct(act);
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final d = _detail;
    final heading = d == null
        ? ''
        : displaySectionHeading(_getDisplayHeading());
    final chapter = d?.chapterNumber == null
        ? null
        : 'Chapter ${d!.chapterNumber}'
              '${(d.chapterHeadingEn ?? '').trim().isEmpty ? '' : ' · ${d.chapterHeadingEn!.trim()}'}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  law.officialTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: sub,
                  ),
                ),
                const SizedBox(height: 12),
                Hero(
                  tag:
                      widget.heroTag ??
                      'section_hero_unused_${widget.act}_$_currentSectionNumber',
                  child: Material(
                    type: MaterialType.transparency,
                    child: Text(
                      'SECTION $_currentSectionNumber',
                      key: const Key('section_identity_number'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: gold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  heading,
                  key: const Key('section_identity_heading'),
                  style: TextStyle(
                    fontFamily: AppTypography.displaySerifFamily,
                    fontSize: 26,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                if (chapter != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    chapter,
                    style: TextStyle(fontSize: 13, height: 1.5, color: sub),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          _buildLanguagePills(isDark),
        ],
      ),
    );
  }

  double _navDirection = 0;

  /// Keeps the old provision visible (dimmed) while the next one loads, then
  /// fades and slides the new one in.
  Widget _wrapContent(Widget content) {
    return AnimatedOpacity(
      opacity: _isLoading ? 0.5 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: IgnorePointer(
        ignoring: _isLoading,
        child: ContentEntrance(
          triggerKey:
              '${identityHashCode(_detail)}|${identityHashCode(_languageSection)}',
          dx: _navDirection * 0.05,
          child: content,
        ),
      ),
    );
  }

  ApprovedProvision? get _approvedProvision => ref
      .read(approvedContentProvider)
      .get(_resolvedActCode, _currentSectionNumber, _currentLanguage);

  String _getDisplayHeading() {
    final approved = _approvedProvision;
    if (approved != null) return approved.heading;
    if (_currentLanguage == 'te') {
      final langHead = _languageSection?.heading.trim() ?? '';
      if (langHead.isNotEmpty) return langHead;
      if (_detail != null &&
          _detail!.hasTeluguHeading &&
          _detail!.hasValidTelugu) {
        return _detail!.headingTe.trim();
      }
    }
    return _detail?.headingEn.trim() ?? 'Section $_currentSectionNumber';
  }

  String _getDisplayText() {
    final approved = _approvedProvision;
    if (approved != null) {
      return approved.blocks
          .map(
            (block) => block.marker.isEmpty
                ? block.text
                : '${block.marker} ${block.text}',
          )
          .join('\n');
    }
    if (_currentLanguage == 'te') {
      final langText = _languageSection?.text.trim() ?? '';
      if (langText.isNotEmpty) return langText;
      if (_detail != null && _detail!.hasTeluguText) {
        return _detail!.textTe.trim();
      }
    }
    return _detail?.textEn.trim() ?? '';
  }

  Widget _buildUntranslatedNotice(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceVariant
            : AppColors.lightSurfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppColors.antiqueGold.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                color: AppColors.antiqueGold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Telugu translation is not yet available for this section.',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'The official English text is available and verified from the source Act. You can switch back to English to read the legal provision.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _onLanguageChanged('en'),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('View English Provision'),
            style: FilledButton.styleFrom(
              backgroundColor: isDark
                  ? AppColors.antiqueGoldLight
                  : AppColors.legalNavy,
              foregroundColor: isDark
                  ? AppColors.darkBackground
                  : AppColors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTranslationDisclaimerTag(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.antiqueGold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: AppColors.antiqueGold.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.gavel_outlined,
            size: 16,
            color: AppColors.antiqueGold,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Telugu reference translation (Draft / Informational reference only).',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.legalNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
