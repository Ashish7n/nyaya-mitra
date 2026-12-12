import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'dart:async';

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
        children: _withLoader(
          isDark,
          List.generate(itemCount, (index) {
            return _StaggerIn(
              index: index,
              child: EditorialCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: compact
                    ? const EdgeInsets.all(14)
                    : const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 12.5,
                      ),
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
              ),
            );
          }),
        ),
      ),
    );

    return _Pulse(child: skeleton);
  }

  /// Puts the book loader right after the second row (near Chapter 1 or 2).
  List<Widget> _withLoader(bool isDark, List<Widget> rows) {
    if (!showBook || rows.length < 2) return rows;
    final chip = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.champagneBorder,
            ),
          ),
          child: const BookLoader(),
        ),
      ),
    );
    return [...rows.take(2), chip, ...rows.skip(2)];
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

/// Rows fade in top to bottom (about 70 ms apart, at most five steps).
class _StaggerIn extends StatefulWidget {
  const _StaggerIn({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<_StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<_StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted || _timer != null) return;
    if (AppMotion.reduced(context)) {
      _c.value = 1;
    } else {
      final step = widget.index > 5 ? 5 : widget.index;
      _timer = Timer(Duration(milliseconds: step * 70), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _c, child: widget.child);
}

/// Placeholder shaped like the law information card.
class LawCardSkeleton extends StatelessWidget {
  const LawCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bar = (isDark ? AppColors.darkBorder : AppColors.champagneBorder)
        .withValues(alpha: 0.55);
    Widget b(double w, double h) => Container(
      width: w,
      height: h,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bar,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return _Pulse(
      child: Container(
        height: 470,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceVariant,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            b(120, 40),
            b(double.infinity, 22),
            b(220, 14),
            const SizedBox(height: 24),
            Row(children: [b(70, 36), const SizedBox(width: 60), b(70, 36)]),
            const SizedBox(height: 22),
            b(90, 12),
            b(200, 16),
            const SizedBox(height: 16),
            b(90, 12),
            b(120, 16),
          ],
        ),
      ),
    );
  }
}

/// Placeholder shaped like the search field.
class SearchFieldSkeleton extends StatelessWidget {
  const SearchFieldSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _Pulse(
      child: Container(
        height: 44,
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceVariant,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}

/// Placeholder shaped like the Bookmarks list: law groups with a heading
/// line and saved-section rows. The book loader sits after the first group.
class BookmarkGroupsSkeleton extends StatelessWidget {
  const BookmarkGroupsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bar = (isDark ? AppColors.darkBorder : AppColors.champagneBorder)
        .withValues(alpha: 0.55);
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    Widget b(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: bar,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    Widget row() => Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: line),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.center, child: b(30, 22)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                b(double.infinity, 12),
                const SizedBox(height: 8),
                b(110, 10),
              ],
            ),
          ),
          const SizedBox(width: 12),
          b(14, 18),
        ],
      ),
    );
    Widget group(int i, int rows) => _StaggerIn(
      index: i,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.legalNavy,
                    width: 2,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [b(64, 20), b(120, 12)],
              ),
            ),
            for (var r = 0; r < rows; r++) row(),
          ],
        ),
      ),
    );
    final chip = Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.champagneBorder,
            ),
          ),
          child: const BookLoader(),
        ),
      ),
    );
    return _Pulse(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [group(0, 2), chip, group(1, 2), group(2, 1)]),
      ),
    );
  }
}
