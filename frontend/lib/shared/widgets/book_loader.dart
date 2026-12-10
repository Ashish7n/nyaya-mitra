import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';

/// Lightweight 2D page-turning book. Static when motion is reduced.
class BookLoader extends StatefulWidget {
  const BookLoader({super.key});

  @override
  State<BookLoader> createState() => _BookLoaderState();
}

class _BookLoaderState extends State<BookLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _turn.stop();
      _turn.value = 0;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: RepaintBoundary(
        child: CustomPaint(size: const Size(56, 36), painter: _Book(_turn)),
      ),
    );
  }
}

class _Book extends CustomPainter {
  _Book(this.turn) : super(repaint: turn);
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = AppColors.antiqueGold;
    final mid = size.width / 2;
    final h = size.height;
    Path page(double edge) => Path()
      ..moveTo(mid, 5)
      ..quadraticBezierTo((mid + edge) / 2, 0, edge, 3)
      ..lineTo(edge, h - 5)
      ..quadraticBezierTo((mid + edge) / 2, h - 8, mid, h - 1);
    canvas.drawLine(
      Offset(mid, 4),
      Offset(mid, h - 1),
      line..strokeWidth = 2.2,
    );
    line.strokeWidth = 1.6;
    canvas.drawPath(page(1), line);
    canvas.drawPath(page(size.width - 1), line);
    final t = Curves.easeInOut.transform(turn.value);
    canvas.drawPath(page(mid + (mid - 4) * math.cos(math.pi * t)), line);
  }

  @override
  bool shouldRepaint(_Book old) => false;
}
