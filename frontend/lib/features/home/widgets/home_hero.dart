import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/typewriter_text.dart';

/// Approved Home hero: taller than wide, flat navy, restrained line art.
class HomeHero extends StatelessWidget {
  const HomeHero({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const font = AppTypography.displaySerifFamily;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    return AspectRatio(
      aspectRatio: 342 / 400,
      child: Container(
        key: const Key('home_hero'),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.legalNavy,
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: MediaQuery.maybeDisableAnimationsOf(context) == true
                        ? 1
                        : 0,
                    end: 1,
                  ),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, child) =>
                      Opacity(opacity: v, child: child),
                  child: CustomPaint(painter: _HeroLineArt(gold)),
                ),
              ),
            ),
            Positioned(
              left: 28,
              bottom: 24,
              child: Text(
                '2023  \u00b7  ENGLISH  \u00b7  \u0c24\u0c46\u0c32\u0c41\u0c17\u0c41 (BNS)',
                style: TextStyle(
                  fontFamily: font,
                  fontFamilyFallback: AppTypography.fontFallbacks,
                  fontSize: 10,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w700,
                  color: gold.withValues(alpha: 0.85),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 36, 28, 28),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TypewriterText(
                      'NYAYA\nMITRA',
                      id: 'home_hero_title',
                      style: TextStyle(
                        fontFamily: font,
                        fontSize: 44,
                        height: 1.05,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ivory,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(width: 40, height: 3, color: gold),
                    const SizedBox(height: 16),
                    const SizedBox(
                      width: 230,
                      child: TypewriterText(
                        'Understanding the Law. Simplifying Justice.',
                        id: 'home_hero_tagline',
                        delay: Duration(milliseconds: 420),
                        style: TextStyle(
                          fontFamily: font,
                          fontSize: 16,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFDCE2EC),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      children: [
                        for (final t in const ['BNS', 'BNSS', 'BSA'])
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: gold),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(
                                fontFamily: font,
                                fontSize: 11,
                                letterSpacing: 1,
                                fontWeight: FontWeight.w700,
                                color: gold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroLineArt extends CustomPainter {
  _HeroLineArt(this.gold);
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = gold.withValues(alpha: 0.42);
    // Frame
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(10, 10, size.width - 20, size.height - 20),
        const Radius.circular(8),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = gold.withValues(alpha: 0.28),
    );
    // Courthouse: 342 x 210 design box anchored to the bottom.
    final k = size.width / 342;
    canvas.save();
    canvas.translate(0, size.height - 210 * k);
    canvas.scale(k);
    final d = Path()
      ..moveTo(171, 20)
      ..lineTo(171, 34)
      ..moveTo(137, 70)
      ..cubicTo(137, 50, 150, 34, 171, 34)
      ..cubicTo(192, 34, 205, 50, 205, 70)
      ..close()
      ..moveTo(120, 70)
      ..lineTo(222, 70)
      ..moveTo(110, 84)
      ..lineTo(232, 84)
      ..moveTo(95, 84)
      ..lineTo(247, 84)
      ..moveTo(85, 176)
      ..lineTo(257, 176)
      ..moveTo(75, 186)
      ..lineTo(267, 186)
      ..moveTo(65, 196)
      ..lineTo(277, 196)
      ..moveTo(0, 204)
      ..lineTo(342, 204);
    for (final x in const <double>[105, 135, 165, 177, 207, 237]) {
      d
        ..moveTo(x, 84)
        ..lineTo(x, 176);
    }
    // Corner chhatris
    d
      ..moveTo(28, 110)
      ..cubicTo(28, 100, 36, 94, 45, 94)
      ..cubicTo(54, 94, 62, 100, 62, 110)
      ..moveTo(314, 110)
      ..cubicTo(314, 100, 306, 94, 297, 94)
      ..cubicTo(288, 94, 280, 100, 280, 110)
      ..moveTo(45, 110)
      ..lineTo(45, 196)
      ..moveTo(297, 110)
      ..lineTo(297, 196);
    canvas.drawPath(d, p);
    canvas.restore();
    // Scales of justice, top right
    canvas.save();
    canvas.translate(size.width - 112, 34);
    canvas.drawPath(
      Path()
        ..moveTo(45, 8)
        ..lineTo(45, 84)
        ..moveTo(30, 84)
        ..lineTo(60, 84)
        ..moveTo(12, 22)
        ..lineTo(78, 22)
        ..moveTo(12, 22)
        ..lineTo(3, 52)
        ..lineTo(21, 52)
        ..close()
        ..moveTo(78, 22)
        ..lineTo(69, 52)
        ..lineTo(87, 52)
        ..close(),
      p..color = gold.withValues(alpha: 0.7),
    );
    canvas.restore();
    // Fine details: concentric arcs behind the scales, corner brackets and a
    // short row of dots.
    final fine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = gold.withValues(alpha: 0.28);
    final c = Offset(size.width - 112 + 45, 34 + 48);
    canvas.drawCircle(c, 62, fine);
    canvas.drawCircle(c, 50, fine);
    final bracket = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = gold.withValues(alpha: 0.7);
    const m = 22.0, l = 14.0;
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(m, m + l)
        ..lineTo(m, m)
        ..lineTo(m + l, m)
        ..moveTo(w - m - l, m)
        ..lineTo(w - m, m)
        ..lineTo(w - m, m + l)
        ..moveTo(m, h - m - l)
        ..lineTo(m, h - m)
        ..lineTo(m + l, h - m)
        ..moveTo(w - m - l, h - m)
        ..lineTo(w - m, h - m)
        ..lineTo(w - m, h - m - l),
      bracket,
    );
    final dot = Paint()..color = gold.withValues(alpha: 0.5);
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(Offset(40 + i * 12.0, h - 52), 1.5, dot);
    }
  }

  @override
  bool shouldRepaint(_HeroLineArt old) => old.gold != gold;
}
