import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Shared editorial header block used across top-level Nyaya Mitra screens.
/// Combines a subtle gold hairline rule, optional kicker label, serif-inspired
/// bold heading, supporting copy, and an optional trailing badge/pill.
class EditorialPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? kicker;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const EditorialPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.kicker,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 12),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kicker != null && kicker!.trim().isNotEmpty) ...[
            Row(
              children: [
                Container(
                  width: 18,
                  height: 2,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.antiqueGoldLight
                        : AppColors.antiqueGold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    kicker!.trim().toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.champagneGoldText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: AppTypography.editorialTitle(
                  context,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.legalNavy,
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!.trim(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
