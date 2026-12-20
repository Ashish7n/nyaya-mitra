import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../../shared/widgets/empty_state.dart';
import '../controllers/history_controller.dart';
import '../models/history_item.dart';
import '../providers/history_provider.dart';

/// Full reading history, most recent first. Opens the exact provision.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({
    super.key,
    this.historyController,
    this.bookmarkController,
    this.languageController,
  });

  final HistoryController? historyController;
  final BookmarkController? bookmarkController;
  final LanguageController? languageController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final legacyHistory = historyController;

    Widget buildList(List<HistoryItem> items) {
      if (items.isEmpty) {
        return const EmptyState(
          icon: Icons.history_rounded,
          title: 'No reading history yet',
          message: 'Your reading journey starts here',
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          final heading = item.headingEn.trim().isNotEmpty
              ? item.headingEn.trim()
              : 'Section ${item.sectionNumber}';
          return InkWell(
            onTap: () {
              final act = item.actCode.trim().toLowerCase();
              SectionDetailScreen.push(
                context,
                sectionNumber: item.sectionNumber,
                act: act,
                maxSectionNumber: LawMetadata.forAct(act).totalSections,
                repository: ref.read(sectionRepositoryProvider).withAct(act),
                bookmarkController: bookmarkController,
                historyController: historyController,
                languageController: languageController,
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: line)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 50,
                    child: Text(
                      item.actCode.toUpperCase(),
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
                          '${item.sectionNumber}',
                          style: TextStyle(
                            fontFamily: AppTypography.displaySerifFamily,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: ink,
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
          },
        );
      }

      return Scaffold(
        appBar: AppBar(title: const Text('Reading History')),
        body: legacyHistory != null
            ? ListenableBuilder(
                listenable: legacyHistory,
                builder: (context, _) => buildList(legacyHistory.history),
              )
            : buildList(ref.watch(historyProvider).history),
      );
    }
  }
