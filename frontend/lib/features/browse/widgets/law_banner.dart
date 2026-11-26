import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../sections/models/law_metadata.dart';

/// Compact statutory information banner displayed on the Explore Laws screen.
/// Summarizes enactment year, replaced previous statute, legislative scope, and verified stats.
class LawBanner extends StatelessWidget {
  final LawMetadata law;

  const LawBanner({
    super.key,
    required this.law,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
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
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title and enactment year
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  law.officialTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.antiqueGold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: AppColors.antiqueGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '${law.enactmentYear}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.antiqueGoldLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Replaced legislation pill
          Row(
            children: [
              Icon(
                Icons.history_edu,
                size: 15,
                color: isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Replaces: ${law.replacedAct}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Statutory description / legislative scope
          Text(
            law.description,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.4,
              color: isDark ? AppColors.darkTextSecondary : AppColors.bodyText,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // Metadata stats row
          Row(
            children: [
              _buildStatPill(
                context,
                icon: Icons.menu_book_outlined,
                label: '${law.totalChapters} Chapters',
                isDark: isDark,
              ),
              const SizedBox(width: 10),
              _buildStatPill(
                context,
                icon: Icons.article_outlined,
                label: '${law.totalSections} Sections',
                isDark: isDark,
              ),
              const SizedBox(width: 10),
              _buildStatPill(
                context,
                icon: Icons.translate,
                label: law.hasTelugu ? 'Telugu' : 'English Only',
                isDark: isDark,
                accentColor: law.hasTelugu ? AppColors.statusSuccess : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool isDark,
    Color? accentColor,
  }) {
    final color = accentColor ?? (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

