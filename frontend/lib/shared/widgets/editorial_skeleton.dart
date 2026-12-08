import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'editorial_card.dart';

/// Restrained editorial skeleton cards preserving layout shape during loading
/// without jarring shimmer loops or abrupt jumps.
class EditorialSkeletonList extends StatelessWidget {
  final int itemCount;
  final bool compact;
  final EdgeInsetsGeometry padding;

  const EditorialSkeletonList({
    super.key,
    this.itemCount = 4,
    this.compact = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = isDark
        ? AppColors.darkSurfaceVariant
        : AppColors.lightSurfaceVariant;

    return Padding(
      padding: padding,
      child: Column(
        children: List.generate(itemCount, (index) {
          return EditorialCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: EdgeInsets.all(compact ? 14 : 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: compact ? 54 : 38,
                  height: compact ? 24 : 38,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.champagneTintDark
                        : AppColors.champagneTint.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 13,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 10,
                        width: compact ? 140 : 120,
                        decoration: BoxDecoration(
                          color: barColor.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
