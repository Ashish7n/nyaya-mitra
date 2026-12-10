import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Shared page heading used by every screen: gold scales + "Nyaya Mitra",
/// editorial page title, optional subtitle and a hairline divider.
/// Matches the approved Explore Laws and Bookmarks headings.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.horizontal = 18,
  });

  final String title;
  final String? subtitle;
  final double horizontal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ShaderMask(
                shaderCallback: (b) =>
                    AppColors.richGoldGradient.createShader(b),
                child: const Icon(
                  Icons.balance_rounded,
                  size: 24,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Nyaya Mitra',
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.brandTitle(context, color: ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(title, style: AppTypography.editorialTitle(context, color: ink)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
