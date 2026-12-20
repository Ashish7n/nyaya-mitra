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
    this.leading,
    this.trailing,
    this.backdrop = true,
    this.showBrand = true,
  });

  final String title;
  final String? subtitle;
  final double horizontal;
  final Widget? leading;
  final Widget? trailing;
  final bool backdrop;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
    );

    final content = Padding(
      padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 14),
      child: showBrand
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (leading != null) leading!,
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
                    if (trailing != null) trailing!,
                  ],
                ),
                const SizedBox(height: 14),
                titleBlock,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) leading!,
                Expanded(child: titleBlock),
                if (trailing != null) trailing!,
              ],
            ),
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
      ),
      child: Stack(
        children: [
          if (backdrop)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: isDark
                        ? const [Color(0xFF1A2B45), AppColors.darkBackground]
                        : const [
                            Color(0xFFE3E0DD),
                            AppColors.editorialCream,
                            AppColors.lightBackground,
                          ],
                  ),
                ),
              ),
            ),
          if (backdrop)
            Positioned.fill(
              child: Opacity(
                opacity: isDark ? 0.12 : 0.34,
                child: Image.asset(
                  'assets/images/indian_parliament.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(-0.4, -0.7),
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          if (backdrop)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.58, 1.0],
                    colors: isDark
                        ? [
                            AppColors.darkSurface.withValues(alpha: 0.72),
                            AppColors.darkSurface.withValues(alpha: 0.88),
                            AppColors.darkBackground,
                          ]
                        : [
                            AppColors.ivory.withValues(alpha: 0.42),
                            AppColors.editorialCream.withValues(alpha: 0.68),
                            AppColors.lightBackground,
                          ],
                  ),
                ),
              ),
            ),
          content,
        ],
      ),
    );
  }
}
