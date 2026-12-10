import '../../../shared/widgets/delayed_appear.dart';
import '../models/law_metadata.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/settings/reading_prefs.dart';
import '../navigation/section_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/loading_view.dart';
import '../models/bns_section.dart';
import '../services/section_repository.dart';
import '../widgets/language_selector.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../bookmarks/models/bookmarked_section.dart';
import '../../history/controllers/history_controller.dart';
import '../../history/models/history_item.dart';

/// Screen displaying the full legal provision text, language switching,
/// translation verification status, source provenance, copy capabilities,
/// and sequential Previous/Next BNS section navigation.
class SectionDetailScreen extends StatefulWidget {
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
  });

  @override
  State<SectionDetailScreen> createState() => SectionDetailScreenState();
}

class SectionDetailScreenState extends State<SectionDetailScreen> {
  late SectionRepository _repository;
  late final BookmarkController _bookmarkController;
  bool _ownsBookmarkController = false;

  late final HistoryController _historyController;
  bool _ownsHistoryController = false;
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
    ReadingPrefs.load();
    _currentSectionNumber = widget.sectionNumber;
    _currentLanguage =
        widget.initialLanguage ??
        widget.languageController?.defaultLanguage ??
        'en';
    final baseRepo = widget.repository ?? SectionRepository();
    _repository = (widget.act != null && widget.act!.isNotEmpty)
        ? baseRepo.withAct(widget.act!)
        : baseRepo;

    if (widget.bookmarkController != null) {
      _bookmarkController = widget.bookmarkController!;
      _ownsBookmarkController = false;
    } else {
      _bookmarkController = BookmarkController();
      _ownsBookmarkController = true;
    }
    _bookmarkController.addListener(_onBookmarkChanged);
    if (!_bookmarkController.isInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_bookmarkController.isInitialized) {
          _bookmarkController.initialize();
        }
      });
    }

    if (widget.historyController != null) {
      _historyController = widget.historyController!;
      _ownsHistoryController = false;
    } else {
      _historyController = HistoryController();
      _ownsHistoryController = true;
    }
    if (!_historyController.isInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_historyController.isInitialized) {
          _historyController.initialize();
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
      if (widget.bookmarkController != null) {
        _bookmarkController = widget.bookmarkController!;
        _ownsBookmarkController = false;
      } else {
        _bookmarkController = BookmarkController();
        _ownsBookmarkController = true;
      }
      _bookmarkController.addListener(_onBookmarkChanged);
      if (!_bookmarkController.isInitialized) {
        _bookmarkController.initialize();
      }
    }
    if (oldWidget.historyController != widget.historyController) {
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
    if (oldWidget.act != widget.act) {
      final baseRepo = widget.repository ?? SectionRepository();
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
    _bookmarkController.removeListener(_onBookmarkChanged);
    if (_ownsBookmarkController) {
      _bookmarkController.dispose();
    }
    if (_ownsHistoryController) {
      _historyController.dispose();
    }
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
  HistoryController get historyControllerForTesting => _historyController;

  @visibleForTesting
  String get currentLanguageForTesting => _currentLanguage;

  Future<void> _onLanguageChanged(String language) async {
    if (_currentLanguage == language) return;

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

  void _copyToClipboard() {
    final heading = _languageSection?.heading ?? _detail?.headingEn ?? '';
    final text = _languageSection?.text ?? _detail?.textEn ?? '';

    final copyText =
        '''
Bharatiya Nyaya Sanhita, 2023
Section $_currentSectionNumber: $heading

$text

[Source: ${_detail?.source ?? 'India Code'}]
'''
            .trim();

    Clipboard.setData(ClipboardData(text: copyText));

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
            Text('BNS Section $_currentSectionNumber copied to clipboard'),
          ],
        ),
        backgroundColor: AppColors.legalNavy,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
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
      final isNowSaved = await _bookmarkController.toggleBookmark(bookmark);
      if (!mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isNowSaved ? Icons.bookmark : Icons.bookmark_border,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isNowSaved
                      ? '$actPrefix Section ${detail.sectionNumber} saved to bookmarks'
                      : '$actPrefix Section ${detail.sectionNumber} removed from bookmarks',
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
              Expanded(child: Text('Failed to update bookmark: $e')),
            ],
          ),
          backgroundColor: AppColors.statusError,
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Retry',
            textColor: Colors.white,
            onPressed: _toggleBookmark,
          ),
        ),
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
      await _historyController.recordVisit(historyItem);
    } catch (_) {
      // Non-fatal: persistence failure should not disrupt legal provision reading
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSaved = _resolvedActCode == 'bns'
        ? _bookmarkController.isBookmarked(_currentSectionNumber)
        : _bookmarkController.isBookmarkedForAct(
            _currentSectionNumber,
            _resolvedActCode,
          );
    final actPrefix = (widget.act?.trim().toUpperCase() == "BNSS")
        ? "BNSS"
        : (widget.act?.trim().toUpperCase() == "BSA")
        ? "BSA"
        : "BNS";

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
      body: SafeArea(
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
                        (_isLoading || _errorMessage != null || _detail == null)
                        ? null
                        : _toggleBookmark,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<double>(
                valueListenable: ReadingPrefs.scale,
                builder: (context, scale, _) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: _buildBody(theme, isDark),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, bool isDark) {
    if (_isLoading) {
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
        (_languageSection?.isMissingTelugu ??
            (_detail?.hasValidTelugu != true));

    return Column(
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

                if (!isUntranslatedTelugu) _buildReadingSurface(theme, isDark),

                // Structured IPC references, New Provision badge, and Keywords
                if (_detail != null && _detail!.hasRelatedIpc) ...[
                  const SizedBox(height: 16),
                  _buildIpcPanel(isDark, _detail!),
                ],

                const SizedBox(height: 20),
                _buildDisclaimer(theme, isDark),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumb(ThemeData theme, bool isDark) {
    final actName = (widget.act?.trim().toUpperCase() == 'BNSS')
        ? 'BNSS'
        : (widget.act?.trim().toUpperCase() == 'BSA')
        ? 'BSA'
        : 'BNS';
    final chNum = _detail?.chapterNumber;
    final chHeading = _detail?.chapterHeadingEn;
    final chNameTe = _detail?.resolvedChapterNameTe.trim() ?? '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceVariant
            : AppColors.lightSurfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.gavel,
              size: 14,
              color: isDark
                  ? AppColors.antiqueGoldLight
                  : AppColors.antiqueGold,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chNum != null
                      ? '$actName / Chapter $chNum${chHeading != null && chHeading.isNotEmpty ? ": $chHeading" : ""} / Section $_currentSectionNumber'
                      : '$actName / Section $_currentSectionNumber',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (chNameTe.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    chNameTe,
                    key: const Key('section_detail_chapter_name_te'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.legalNavy,
                    ),
                  ),
                ],
              ],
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

    final actLabel = (widget.act?.trim().toUpperCase() == 'BNSS')
        ? 'BNSS'
        : (widget.act?.trim().toUpperCase() == 'BSA')
        ? 'BSA'
        : 'BNS';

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
            ? () => _openSequenceEntry(prev, cur)
            : null,
        onNext: ready && next != null
            ? () => _openSequenceEntry(next, cur)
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
      onPrevious: canGoPrevious ? () => _navigateToSection(prevSection) : null,
      onNext: canGoNext ? () => _navigateToSection(nextSection) : null,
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

  void _openSequenceEntry(({String act, dynamic number}) entry, String cur) {
    final act = entry.act.toLowerCase();
    if (act == cur) {
      _fetchSectionData(entry.number);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SectionDetailScreen(
          sectionNumber: entry.number,
          act: act,
          minSectionNumber: 1,
          maxSectionNumber: LawMetadata.forAct(act).totalSections,
          repository: (widget.repository ?? SectionRepository()).withAct(act),
          bookmarkController: widget.bookmarkController,
          historyController: widget.historyController,
          languageController: widget.languageController,
          bookmarkSequence: widget.bookmarkSequence,
        ),
      ),
    );
  }

  String _displayHeading(String h) {
    final m = RegExp(r'[.\s]*[—–]').firstMatch(h);
    var t = (m == null ? h : h.substring(0, m.start)).trim();
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
    return t.isEmpty ? h.trim() : t;
  }

  /// Bold first line of the reading surface ("103. Punishment for murder.").
  /// Skipped when the stored text already starts with the section number.
  String? _surfaceTitle() {
    final text = _getDisplayText();
    final num = _currentSectionNumber.toString();
    if (RegExp('^\\s*${RegExp.escape(num)}\\.').hasMatch(text)) return null;
    final h = _displayHeading(_getDisplayHeading());
    if (h.isEmpty) return null;
    return '$num. $h.';
  }

  Widget _buildLanguagePills(bool isDark) {
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.champagneBorder;
    Widget pill(String code, String label) {
      final on = _currentLanguage == code;
      return GestureDetector(
        key: Key('language_pill_$code'),
        onTap: _isLoading ? null : () => _onLanguageChanged(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOutCubic,
          width: 92,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on
                ? gold
                : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? gold : line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              color: on
                  ? (isDark ? AppColors.darkBackground : AppColors.legalNavy)
                  : (isDark ? AppColors.darkTextPrimary : AppColors.legalNavy),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        pill('en', 'English'),
        const SizedBox(height: 6),
        pill('te', 'తెలుగు'),
      ],
    );
  }

  Widget _buildIpcPanel(bool isDark, BnsSectionDetail detail) {
    final act = (widget.act ?? 'bns').toLowerCase();
    final refs = detail.relatedIpcSections
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final law = LawMetadata.forAct(act).replacedAct;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      key: const Key('section_related_ipc_card'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: line),
          bottom: BorderSide(color: line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            act == 'bns' ? 'RELATED IPC REFERENCE' : 'RELATED REFERENCE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: gold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            key: const Key('section_related_ipc_value'),
            '$law · ${refs.length == 1 ? 'Section' : 'Sections'} ${refs.join(', ')}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
            ),
          ),
        ],
      ),
    );
  }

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
        child: _StatuteText(
          title: _surfaceTitle(),
          text: _getDisplayText(),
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
    final heading = d == null ? '' : _displayHeading(_getDisplayHeading());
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
                Text(
                  'SECTION $_currentSectionNumber',
                  key: const Key('section_identity_number'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: gold,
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

  bool _hasGenuineTeluguHeading() {
    final langHead = _languageSection?.heading.trim() ?? '';
    if (langHead.isNotEmpty) return true;
    return _detail?.hasTeluguHeading ?? false;
  }

  String _getDisplayHeading() {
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
    if (_currentLanguage == 'te') {
      final langText = _languageSection?.text.trim() ?? '';
      if (langText.isNotEmpty) return langText;
      if (_detail != null && _detail!.hasTeluguText) {
        return _detail!.textTe.trim();
      }
    }
    return _detail?.textEn.trim() ?? '';
  }

  Widget _buildSuppliedTeluguCard(
    ThemeData theme,
    bool isDark,
    BnsSectionDetail detail,
  ) {
    return Container(
      key: const Key('section_telugu_translation_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceVariant
            : AppColors.lightSurfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.antiqueGold.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.translate,
                size: 16,
                color: AppColors.antiqueGold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TELUGU TEXT / TRANSLATION',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: AppColors.antiqueGold,
                  ),
                ),
              ),
            ],
          ),
          if (detail.hasTeluguHeading) ...[
            const SizedBox(height: 10),
            Text(
              detail.headingTe.trim(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 8),
          SelectableText(
            detail.textTe.trim(),
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.65,
              color: isDark ? AppColors.darkTextPrimary : AppColors.bodyText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnglishStatutoryCard(
    ThemeData theme,
    bool isDark,
    BnsSectionDetail detail,
  ) {
    return Container(
      key: const Key('section_english_statutory_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceVariant
            : AppColors.lightSurfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.article_outlined,
                size: 16,
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.legalNavy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ENGLISH STATUTORY TEXT',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.legalNavy,
                  ),
                ),
              ),
            ],
          ),
          if (detail.headingEn.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              detail.headingEn.trim(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
                height: 1.35,
              ),
            ),
          ],
          if (detail.textEn.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              detail.textEn.trim(),
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.65,
                color: isDark ? AppColors.darkTextPrimary : AppColors.bodyText,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatutoryMetadataSection(
    ThemeData theme,
    bool isDark,
    BnsSectionDetail detail,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail.hasRelatedIpc)
          Container(
            key: const Key('section_related_ipc_card'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Related IPC Sections:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
                Text(
                  detail.formattedIpcReferences,
                  key: const Key('section_related_ipc_value'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.legalNavy,
                  ),
                ),
              ],
            ),
          )
        else if (detail.isNewProvision)
          Container(
            key: const Key('section_new_provision_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.antiqueGold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.antiqueGold.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.fiber_new_outlined,
                  size: 16,
                  color: AppColors.antiqueGold,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'New Provision in BNS (No IPC Equivalent)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.legalNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (false) ...[
          if (detail.hasRelatedIpc || detail.isNewProvision)
            const SizedBox(height: 12),
          Container(
            key: const Key('section_keywords_section'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'KEYWORDS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: detail.keywords.map((kw) {
                    return Container(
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
                        kw,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.bodyText,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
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

  Widget _buildProvenanceCard(ThemeData theme, bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.verified_outlined,
                  size: 16,
                  color: AppColors.antiqueGold,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'STATUTORY PROVENANCE',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.antiqueGold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _detail?.source ?? 'India Code — Bharatiya Nyaya Sanhita, 2023',
              style: theme.textTheme.bodySmall,
            ),
            if (_detail?.updatedAt != null &&
                _detail!.updatedAt!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Database record updated: ${_detail!.updatedAt}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.darkTextMuted
                      : AppColors.lightTextMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Statutory text with hanging sub-section numbers. The wording is shown
/// exactly as stored; only the layout (indent and number column) is added.
class _StatuteText extends StatelessWidget {
  const _StatuteText({
    this.title,
    required this.text,
    required this.isDark,
    required this.isTelugu,
  });

  final String? title;
  final String text;
  final bool isDark;
  final bool isTelugu;

  static final _clause = RegExp(
    r'^\s*\(([0-9]+[A-Za-z]?|[a-z]{1,4}|[A-Z])\)\s*(.*)$',
  );
  static final _lead = RegExp(
    r'^(.*?[\u2014\u2013]+)\s*\(([0-9]+[A-Za-z]?)\)\s*(.*)$',
  );
  static final _roman = RegExp(r'^(i|ii|iii|iv|v|vi|vii|viii|ix|x)$');

  int _level(String n) {
    if (RegExp(r'^[0-9]').hasMatch(n)) return 0;
    if (_roman.hasMatch(n)) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final base =
        theme.textTheme.bodyLarge?.copyWith(
          fontSize: 17,
          height: isTelugu ? 1.9 : 1.75,
          color: ink,
        ) ??
        TextStyle(fontSize: 17, height: 1.75, color: ink);
    final numStyle = base.copyWith(fontWeight: FontWeight.w700, color: gold);

    Widget clause(String n, String body) {
      final lvl = _level(n);
      return Padding(
        padding: EdgeInsets.only(top: 10, left: lvl * 22.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 34, child: Text('($n)', style: numStyle)),
            Expanded(child: Text(body, style: base)),
          ],
        ),
      );
    }

    final children = <Widget>[];
    if (title != null) {
      children.add(
        Text(title!, style: base.copyWith(fontWeight: FontWeight.w700)),
      );
    }
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 8));
        continue;
      }
      final lead = _lead.firstMatch(line);
      if (lead != null) {
        children.add(
          Text(
            lead.group(1)!,
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
        );
        children.add(clause(lead.group(2)!, lead.group(3)!));
        continue;
      }
      final c = _clause.firstMatch(line);
      if (c != null) {
        children.add(clause(c.group(1)!, c.group(2)!));
        continue;
      }
      final lower = line.trimLeft();
      final emphasised =
          lower.startsWith('Explanation') ||
          lower.startsWith('Illustration') ||
          lower.startsWith('Provided');
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            line,
            style: emphasised
                ? base.copyWith(fontWeight: FontWeight.w600)
                : base,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
