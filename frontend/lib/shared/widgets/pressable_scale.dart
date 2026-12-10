import 'package:flutter/material.dart';
import '../../core/theme/app_motion.dart';

/// Press feedback for cards, rows and buttons: scale to 0.985 and a slight
/// tone change, released smoothly. Scale is skipped under reduced motion.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.builder,
    this.onTap,
    this.scale = 0.985,
  });

  final Widget Function(BuildContext context, bool pressed) builder;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down && !reduced ? widget.scale : 1,
        duration: AppMotion.press,
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.92 : 1,
          duration: AppMotion.press,
          child: widget.builder(context, _down),
        ),
      ),
    );
  }
}
