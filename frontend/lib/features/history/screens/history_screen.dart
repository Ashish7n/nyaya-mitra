import '../../../core/utils/nav_guard.dart';
import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../bookmarks/controllers/bookmark_controller.dart';
import '../../sections/models/law_metadata.dart';
import '../../sections/screens/section_detail_screen.dart';
import '../../sections/services/section_repository.dart';
import '../controllers/history_controller.dart';

/// Full reading history, most recent first. Opens the exact provision.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    super.key,
    required this.historyController,
    this.bookmarkController,
    this.languageController,
  });

  final HistoryController historyController;
  final BookmarkController? bookmarkController;
  final LanguageController? languageController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Scaffold(
      appBar: AppBar(title: const Text('Reading History')),
      body: ListenableBuilder(
        listenable: historyController,
        builder: (context, _) {
          final items = historyController.history;
          if (items.isEmpty) {
            return Center(
              child: Text(
                'Your reading journey starts here',
                style: theme.textTheme.titleMedium,
              ),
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
                  NavGuard.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SectionDetailScreen(
                        sectionNumber: item.sectionNumber,
                        act: act,
                        maxSectionNumber: LawMetadata.forAct(act).totalSections,
                        repository: SectionRepository().withAct(act),
                        bookmarkController: bookmarkController,
                        historyController: historyController,
                        languageController: languageController,
                      ),
                    ),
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
        },
      ),
    );
  }
}
