import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import 'book_loader.dart';
import 'editorial_card.dart';

/// Restrained editorial skeleton cards preserving layout shape during loading
/// without jarring shimmer loops or abrupt jumps.
class EditorialSkeletonList extends StatelessWidget {
  final int itemCount;
  final bool compact;
  final bool showBook;
  final EdgeInsetsGeometry padding;

  const EditorialSkeletonList({
    super.key,
    this.itemCount = 4,
    this.compact = false,
    this.showBook = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = isDark
        ? AppColors.darkSurfaceVariant
        : AppColors.lightSurfaceVariant;

    final skeleton = Padding(
      padding: padding,
      child: Column(
        children: List.generate(itemCount, (index) {
          return EditorialCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: compact
                ? const EdgeInsets.all(14)
                : const EdgeInsets.symmetric(horizontal: 13, vertical: 12.5),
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

    final pulsing = _Pulse(child: skeleton);
    if (!showBook) return pulsing;
    // The book sits over the placeholders, so it never shifts the layout.
    return Stack(
      children: [
        pulsing,
        Positioned(
          left: 0,
          right: 0,
          bottom: 24,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.lightSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.champagneBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2214243B),
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: const BookLoader(),
            ),
          ),
        ),
      ],
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );
  late final Animation<double> _opacity = _c.drive(
    Tween(begin: 0.55, end: 1.0),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
      _c.value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}
