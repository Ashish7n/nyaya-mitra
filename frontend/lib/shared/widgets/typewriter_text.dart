import 'dart:async';
import 'package:flutter/material.dart';
import 'tab_active.dart';
import '../../core/theme/app_motion.dart';

/// Reveals text letter by letter, once per session per [id]. The full text
/// is laid out from the start (hidden letters are transparent), so nothing
/// shifts. Instant under reduced motion or on repeat views.
class TypewriterText extends StatefulWidget {
  const TypewriterText(
    this.text, {
    super.key,
    required this.id,
    required this.style,
    this.delay = Duration.zero,
    this.perChar = const Duration(milliseconds: 32),
    this.maxLines,
  });

  final String text;
  final String id;
  final TextStyle style;
  final Duration delay;
  final Duration perChar;
  final int? maxLines;

  static final Set<String> played = <String>{};

  @override
  State<TypewriterText> createState() => _TypewriterTextState();
}

class _TypewriterTextState extends State<TypewriterText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    if (!TabActive.of(context)) return;
    _started = true;
    if (TypewriterText.played.contains(widget.id) ||
        AppMotion.reduced(context) ||
        widget.text.isEmpty) {
      _c.value = 1;
      return;
    }
    TypewriterText.played.add(widget.id);
    final ms = (widget.perChar.inMilliseconds * widget.text.length).clamp(
      200,
      1100,
    );
    _c.duration = Duration(milliseconds: ms);
    _timer = Timer(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final n = (widget.text.length * _c.value).floor();
            return Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: widget.text.substring(0, n)),
                  TextSpan(
                    text: widget.text.substring(n),
                    style: const TextStyle(color: Colors.transparent),
                  ),
                ],
              ),
              style: widget.style,
              maxLines: widget.maxLines,
            );
          },
        ),
      ),
    );
  }
}
