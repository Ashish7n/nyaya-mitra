import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Shared white editorial surface card with whisper-subtle border,
/// restrained ambient depth, optional editorial accent spine, and tap feedback.
class EditorialCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final Color? leftAccentColor;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  const EditorialCard({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.borderRadius = 14,
    this.borderColor,
    this.borderWidth = 0.85,
    this.backgroundColor,
    this.leftAccentColor,
    this.boxShadow,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBg =
        backgroundColor ??
        (isDark ? AppColors.darkSurface : AppColors.lightSurface);
    final resolvedBorder =
        borderColor ??
        (isDark ? AppColors.darkBorder : AppColors.subtleOutlineLight);

    Widget content = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    if (leftAccentColor != null) {
      content = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3.5, color: leftAccentColor),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: resolvedBorder, width: borderWidth),
        boxShadow: boxShadow ?? AppColors.editorialShadows(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(borderRadius),
                splashColor: AppColors.antiqueGold.withValues(alpha: 0.08),
                highlightColor: AppColors.antiqueGold.withValues(alpha: 0.04),
                child: content,
              ),
            )
          : content,
    );
  }
}
