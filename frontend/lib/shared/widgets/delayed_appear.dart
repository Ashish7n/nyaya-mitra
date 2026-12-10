import 'dart:async';
import 'package:flutter/material.dart';

/// Shows [child] only if it is still on screen after [delay], then fades it
/// in. Fast loads never flash a skeleton or loader.
class DelayedAppear extends StatefulWidget {
  const DelayedAppear({super.key, required this.delay, required this.child});
  final Duration delay;
  final Widget child;

  @override
  State<DelayedAppear> createState() => _DelayedAppearState();
}

class _DelayedAppearState extends State<DelayedAppear> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _show = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) {
      return ExcludeSemantics(
        child: IgnorePointer(
          child: TickerMode(
            enabled: false,
            child: Opacity(opacity: 0, child: widget.child),
          ),
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: widget.child,
    );
  }
}
