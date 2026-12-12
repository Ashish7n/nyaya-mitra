import 'package:flutter/material.dart';
import '../../core/theme/app_motion.dart';

/// Subtle fade when the active tab changes. Wraps (does not replace) the
/// IndexedStack, so every tab keeps its state.
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.tab,
    value: 1,
  );
  late final Animation<double> _opacity = _c.drive(
    Tween(begin: 0.35, end: 1.0).chain(CurveTween(curve: AppMotion.enter)),
  );
  late final Animation<Offset> _slide = _c.drive(
    Tween(begin: const Offset(0, 0.015), end: Offset.zero)
        .chain(CurveTween(curve: AppMotion.enter)),
  );

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !AppMotion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}
