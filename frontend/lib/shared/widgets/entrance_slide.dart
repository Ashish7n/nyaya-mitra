import 'package:flutter/material.dart';
import 'tab_active.dart';
import '../../core/theme/app_motion.dart';

/// Fade plus upward slide. The first time an [id] appears it rises further
/// and slower; later times it is a small, quick slide. Replays when [id]
/// changes (for example when the selected law changes).
class EntranceSlide extends StatefulWidget {
  const EntranceSlide({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  static final Set<String> seen = <String>{};

  @override
  State<EntranceSlide> createState() => _EntranceSlideState();
}

class _EntranceSlideState extends State<EntranceSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  double _offset = 0.04;
  bool _started = false;

  void _play() {
    final first = !EntranceSlide.seen.contains(widget.id);
    EntranceSlide.seen.add(widget.id);
    _offset = first ? 0.14 : 0.035;
    _c.duration = Duration(milliseconds: first ? 520 : 240);
    _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    if (!TabActive.of(context)) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      EntranceSlide.seen.add(widget.id);
      _c.value = 1;
    } else {
      _play();
    }
  }

  @override
  void didUpdateWidget(EntranceSlide old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id && !AppMotion.reduced(context)) _play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(parent: _c, curve: AppMotion.enter);
    return FadeTransition(
      opacity: t,
      child: SlideTransition(
        position: t.drive(Tween(begin: Offset(0, _offset), end: Offset.zero)),
        child: widget.child,
      ),
    );
  }
}
