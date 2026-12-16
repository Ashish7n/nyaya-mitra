import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// Empty state displayed on the Bookmarks screen when no sections are saved.
class BookmarksEmptyState extends StatelessWidget {
  const BookmarksEmptyState({
    super.key,
    required this.isDark,
    required this.onExplorePressed,
  });

  final bool isDark;
  final VoidCallback onExplorePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 20, 32, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(150, 100),
              painter: _OpenBookPainter(
                ink: ink,
                gold: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.antiqueGold,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'No bookmarks yet!',
              textAlign: TextAlign.center,
              style: AppTypography.legislationHeadline(
                context,
                color: ink,
              ).copyWith(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Save a section and it will appear here, grouped by law.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.7,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: Material(
                color: isDark
                    ? AppColors.antiqueGoldLight
                    : AppColors.antiqueGold,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  key: const Key('bookmarks_explore_laws_cta'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: onExplorePressed,
                  child: const Center(
                    child: Text(
                      'Explore Laws',
                      style: TextStyle(
                        fontFamily: AppTypography.displaySerifFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: AppColors.legalNavy,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpenBookPainter extends CustomPainter {
  const _OpenBookPainter({required this.ink, required this.gold});
  final Color ink;
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 150;
    final sy = size.height / 100;
    Path scale(Path p) => p.transform(
      (Matrix4.identity()..scaleByDouble(sx, sy, 1.0, 1.0)).storage,
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    final book = Path()
      ..moveTo(75, 22)
      ..cubicTo(60, 8, 35, 8, 12, 14)
      ..lineTo(12, 84)
      ..cubicTo(35, 78, 60, 78, 75, 92)
      ..cubicTo(90, 78, 115, 78, 138, 84)
      ..lineTo(138, 14)
      ..cubicTo(115, 8, 90, 8, 75, 22)
      ..lineTo(75, 92);
    canvas.drawPath(scale(book), line);
    final text = Path()
      ..moveTo(27, 32)
      ..cubicTo(40, 30, 52, 32, 62, 37)
      ..moveTo(27, 48)
      ..cubicTo(40, 46, 52, 48, 62, 53)
      ..moveTo(88, 37)
      ..cubicTo(98, 32, 110, 30, 123, 32)
      ..moveTo(88, 53)
      ..cubicTo(98, 48, 110, 46, 123, 48);
    canvas.drawPath(scale(text), line..color = gold);
  }

  @override
  bool shouldRepaint(_OpenBookPainter old) =>
      old.ink != ink || old.gold != gold;
}
