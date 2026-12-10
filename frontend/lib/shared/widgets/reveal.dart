import 'dart:async';
import 'package:flutter/material.dart';
import 'tab_active.dart';
import '../../core/theme/app_motion.dart';

/// Fade plus a small upward move. Items start 60 ms apart (order * 60 ms),
/// so a screen reveals top to bottom in well under a second. Pass
/// `enabled: false` to show content immediately (revisits, reduced motion).
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.order = 0,
    this.enabled = true,
  });

  final Widget child;
  final int order;
  final bool enabled;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.content,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: AppMotion.enter,
  );
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted || _timer != null) return;
    if (!TabActive.of(context)) return;
    if (!widget.enabled || AppMotion.reduced(context)) {
      _c.value = 1;
    } else {
      _timer = Timer(Duration(milliseconds: widget.order * 60), () {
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
  Widget build(BuildContext context) => FadeTransition(
        opacity: _t,
        child: SlideTransition(
          position: _t.drive(
            Tween(begin: const Offset(0, 0.03), end: Offset.zero),
          ),
          child: widget.child,
        ),
      );
}

/// Remembers whether Home's entrance has played this session.
abstract final class HomeEntrance {
  static bool played = false;
}
