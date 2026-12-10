import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/theme/app_motion.dart';

/// Cross-fades between light and dark. Call [prepare] just before changing
/// the theme: it snapshots the current screen, the new theme is drawn
/// underneath at once, and the snapshot fades away.
class ThemeFade extends StatefulWidget {
  const ThemeFade({super.key, required this.child});
  final Widget child;

  static _ThemeFadeState? _state;
  static Future<void> prepare() async => _state?._snap();

  @override
  State<ThemeFade> createState() => _ThemeFadeState();
}

class _ThemeFadeState extends State<ThemeFade>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundary = GlobalKey();
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  ui.Image? _image;
  double _ratio = 1;
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    ThemeFade._state = this;
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() {
          _image?.dispose();
          _image = null;
          _armed = false;
        });
      }
    });
  }

  Future<void> _snap() async {
    if (AppMotion.reduced(context) || _image != null) return;
    final ro = _boundary.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return;
    try {
      _ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
      final img = await ro.toImage(pixelRatio: _ratio);
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() {
        _image = img;
        _armed = true;
      });
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Theme.of(context) makes this run when the theme changes.
    Theme.of(context);
    if (_armed && _image != null && !_c.isAnimating) {
      _armed = false;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    if (ThemeFade._state == this) ThemeFade._state = null;
    _image?.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _boundary, child: widget.child),
        if (_image != null)
          IgnorePointer(
            child: FadeTransition(
              opacity: ReverseAnimation(
                CurvedAnimation(parent: _c, curve: Curves.easeInOut),
              ),
              child: RawImage(image: _image, fit: BoxFit.fill, scale: _ratio),
            ),
          ),
      ],
    );
  }
}
