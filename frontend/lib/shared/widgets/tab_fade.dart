import 'package:flutter/material.dart';
import '../../core/theme/app_motion.dart';

/// Smooth slide-up + fade when the active tab changes without running a
/// full-screen `saveLayer` opacity pass on the IndexedStack subtree.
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
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );
  late final Animation<Offset> _slide = _curved.drive(
    Tween(begin: const Offset(0, 0.014), end: Offset.zero),
  );
  late final Animation<double> _scrim = _curved.drive(
    Tween(begin: 0.45, end: 0.0),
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
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        SlideTransition(
          position: _slide,
          child: RepaintBoundary(child: widget.child),
        ),
        IgnorePointer(
          child: FadeTransition(
            opacity: _scrim,
            child: ColoredBox(color: bg),
          ),
        ),
      ],
    );
  }
}
