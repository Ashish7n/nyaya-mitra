import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_typography.dart';
import '../../features/account/controllers/account_controller.dart';
import '../../features/account/screens/welcome_screen.dart';

TextStyle logoTextStyle(double size, Color color) => TextStyle(
  fontFamily: AppTypography.displaySerifFamily,
  fontSize: size,
  fontWeight: FontWeight.w900,
  height: 1.2,
  color: color,
  // Never inherit Flutter's yellow fallback underline when there is no
  // Material ancestor (as in the launch overlay).
  decoration: TextDecoration.none,
);

final Map<String, TextPainter> _measureCache = {};
TextPainter _measure(String text, double size) => _measureCache.putIfAbsent(
  '$text@$size',
  () => TextPainter(
    text: TextSpan(text: text, style: logoTextStyle(size, Colors.black)),
    textDirection: TextDirection.ltr,
  )..layout(),
);

/// "Nyaya Mitra" set as two runs, "N" and "yaya Mitra", so the launch
/// animation and the Welcome title share exactly the same layout.
class LogoWordmark extends StatelessWidget {
  const LogoWordmark({
    super.key,
    this.fontSize = 38,
    this.color = AppColors.legalNavy,
  });

  final double fontSize;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Nyaya Mitra',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('N', style: logoTextStyle(fontSize, color)),
          Text(
            'yaya Mitra',
            softWrap: false,
            style: logoTextStyle(fontSize, color),
          ),
        ],
      ),
    ),
  );
}

/// The real Inter Black "N", written on by a round brush that follows the
/// pen path (up the left stem, down the diagonal, up the right stem).
/// [progress] runs from 0 to 1.
class BrushN extends StatelessWidget {
  const BrushN({
    super.key,
    required this.fontSize,
    required this.color,
    required this.progress,
  });

  final double fontSize;
  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final tp = _measure('N', fontSize);
    return CustomPaint(
      size: Size(tp.width, tp.height),
      painter: _BrushPainter(fontSize, color, progress),
    );
  }
}

class _BrushPainter extends CustomPainter {
  _BrushPainter(this.fontSize, this.color, this.progress);

  final double fontSize;
  final Color color;
  final double progress;

  // Laid-out glyph, cached: no text layout on any animation frame.
  static final Map<String, TextPainter> _glyphs = {};

  TextPainter _glyph() => _glyphs.putIfAbsent(
    '$fontSize|${color.toARGB32()}',
    () => TextPainter(
      text: TextSpan(text: 'N', style: logoTextStyle(fontSize, color)),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  /// One stadium (a segment with round ends) as a polygon. Every stadium is
  /// wound the same way, so adding them to one path gives their union.
  static void _capsule(Path path, Offset a, Offset b, double r) {
    final d = b - a;
    final ang = d.distance < 1e-6 ? 0.0 : math.atan2(d.dy, d.dx);
    const steps = 14;
    final pts = <Offset>[];
    for (var i = 0; i <= steps; i++) {
      final t = ang - math.pi / 2 + math.pi * i / steps;
      pts.add(b + Offset(math.cos(t), math.sin(t)) * r);
    }
    for (var i = 0; i <= steps; i++) {
      final t = ang + math.pi / 2 + math.pi * i / steps;
      pts.add(a + Offset(math.cos(t), math.sin(t)) * r);
    }
    path.addPolygon(pts, true);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tp = _glyph();
    if (progress >= 0.995) {
      tp.paint(canvas, Offset.zero);
      return;
    }
    if (progress <= 0) return;
    // Inter Black glyph units (2048 per em, y up). The brush runs up the left
    // stem, down the diagonal and up the right stem, overshooting the ends so
    // the letter is fully covered at the finish.
    final k = fontSize / 2048;
    final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    Offset p(double gx, double gy) => Offset(gx * k, base - gy * k);
    final pts = <Offset>[
      p(304, -250),
      p(304, 1740),
      p(900, 100),
      p(1272, 100),
      p(1272, 1740),
    ];
    var total = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      total += (pts[i + 1] - pts[i]).distance;
    }
    var left = total * progress;
    final region = Path()..fillType = PathFillType.nonZero;
    for (var i = 0; i < pts.length - 1 && left > 0; i++) {
      final a = pts[i], b = pts[i + 1];
      final len = (b - a).distance;
      final t = (left / len).clamp(0.0, 1.0);
      _capsule(region, a, a + (b - a) * t, 300 * k);
      left -= len;
    }
    // A plain clip: no offscreen layers or blend modes, so it stays smooth.
    canvas.save();
    canvas.clipPath(region);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrushPainter old) =>
      old.progress != progress || old.color != color;
}

// ---- Launch timeline (nominal milliseconds) --------------------------------
const double _kDrawEnd = 1900;
const double _kGlideStart = 2200;
const double _kGlideEnd = 3300;
const double _kRuleEnd = 3700;
const double _kDockStart = 3900;
const double _kDockEnd = 5100;
const double _kTotal = 6600;
const double _kFinalScale = 38 / 44;
const double _kLogoSize = 44;
const double _kTitleSize = 38;

double _seg(double ms, double a, double b, Curve c) =>
    c.transform(((ms - a) / (b - a)).clamp(0.0, 1.0));

/// The lockup at a point on the launch timeline. The layout is fixed from the
/// first frame, so nothing jumps: only the N slides, by a measured distance,
/// while "yaya Mitra" is wiped in with a soft edge.
class AnimatedLockup extends StatelessWidget {
  const AnimatedLockup({
    super.key,
    required this.ms,
    this.color = AppColors.legalNavy,
    this.ruleOpacity = 1,
  });

  final double ms;
  final Color color;
  final double ruleOpacity;

  @override
  Widget build(BuildContext context) {
    const f = _kLogoSize;
    final nw = _measure('N', f).width;
    final tw = _measure('yaya Mitra', f).width;
    final draw = _seg(ms, 0, _kDrawEnd, Curves.easeInOutSine);
    final glide = _seg(ms, _kGlideStart, _kGlideEnd, Curves.easeInOutCubic);
    final rule = _seg(ms, _kGlideEnd + 100, _kRuleEnd, Curves.easeOutCubic);
    return SizedBox(
      width: nw + tw,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: _measure('yaya Mitra', f).height,
            child: Transform.translate(
              offset: Offset((1 - glide) * tw / 2, 0),
              child: Row(
                children: [
                  BrushN(fontSize: f, color: color, progress: draw),
                  _SoftWipe(
                    reveal: glide,
                    width: tw,
                    child: Text(
                      'yaya Mitra',
                      semanticsLabel: 'Nyaya Mitra',
                      softWrap: false,
                      style: logoTextStyle(f, color),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The same short gold rule as on the Welcome screen (40 x 3, 12
          // below the title at final size), so it lands exactly where
          // Welcome's own rule sits.
          const SizedBox(height: 12 / _kFinalScale),
          Opacity(
            opacity: ruleOpacity.clamp(0.0, 1.0),
            child: Center(
              child: Container(
                width: 40 / _kFinalScale * rule,
                height: 3 / _kFinalScale,
                color: AppColors.antiqueGold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftWipe extends StatelessWidget {
  const _SoftWipe({
    required this.reveal,
    required this.width,
    required this.child,
  });

  final double reveal;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reveal >= 1) return SizedBox(width: width, child: child);
    if (reveal <= 0) return SizedBox(width: width);
    const soft = 0.18;
    final a = reveal * (1 + soft) - soft;
    return SizedBox(
      width: width,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          colors: const [Colors.white, Colors.white, Colors.transparent],
          stops: [0, a.clamp(0.0, 1.0), (a + soft).clamp(0.0, 1.0)],
        ).createShader(rect),
        child: child,
      ),
    );
  }
}

/// What the Welcome screen needs from the launch sequence.
class WelcomeHandoff {
  const WelcomeHandoff({required this.reveal, required this.clock});

  /// 0 to 1 while the rest of the Welcome screen fades in.
  final Animation<double> reveal;

  /// The whole launch timeline, 0 to 1.
  final Animation<double> clock;
}

/// The Welcome title during the launch sequence. The animated logo lives
/// inside the title slot itself and is moved with a transform, so there is no
/// separate overlay to swap in: it cannot jump when it settles, and its gold
/// rule is exactly the Welcome screen's own rule.
class HandoffTitle extends StatefulWidget {
  const HandoffTitle({super.key, required this.handoff});

  final WelcomeHandoff handoff;

  /// Size of the title slot at its final size.
  static Size slotSize() {
    final w =
        _measure('N', _kLogoSize).width +
        _measure('yaya Mitra', _kLogoSize).width;
    return Size(w * _kFinalScale, _measure('yaya Mitra', _kTitleSize).height);
  }

  @override
  State<HandoffTitle> createState() => _HandoffTitleState();
}

class _HandoffTitleState extends State<HandoffTitle> {
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    // The slot's position is known after the first layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _measured = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final slot = HandoffTitle.slotSize();
    final w = slot.width / _kFinalScale;
    return SizedBox(
      width: slot.width,
      height: slot.height,
      child: AnimatedBuilder(
        animation: widget.handoff.clock,
        builder: (context, _) {
          final ms = widget.handoff.clock.value * _kTotal;
          final dock = _seg(ms, _kDockStart, _kDockEnd, Curves.easeInOutCubic);
          var origin = Offset.zero;
          final ro = context.findRenderObject();
          if (ro is RenderBox && ro.hasSize && ro.attached) {
            origin = ro.localToGlobal(Offset.zero);
          }
          // Start centred on the screen, end exactly in the slot.
          final dx = ((screen.width - w) / 2 - origin.dx) * (1 - dock);
          final dy =
              (screen.height / 2 -
                  _measure('yaya Mitra', _kLogoSize).height / 2 -
                  origin.dy) *
              (1 - dock);
          final scale = 1 + (_kFinalScale - 1) * dock;
          return Opacity(
            opacity: _measured ? 1 : 0,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.translate(
                offset: Offset(dx, dy),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.topLeft,
                  child: AnimatedLockup(ms: ms),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The launch sequence, shown on every cold start:
/// the N is written, slides left as the name is revealed, a short gold rule
/// is drawn, then either the logo glides into the Welcome title and the rest
/// of Welcome fades in slowly, or (signed in) the app fades in.
class LaunchSequence extends StatefulWidget {
  const LaunchSequence({
    super.key,
    required this.accountController,
    required this.onGuest,
    required this.welcomeNeeded,
    required this.onFinished,
    this.speed = const Duration(milliseconds: 3900),
  });

  final AccountController accountController;
  final VoidCallback onGuest;

  /// null until the startup gate has decided.
  final bool? welcomeNeeded;

  /// Called when the app should replace the sequence.
  final VoidCallback onFinished;

  /// Time from start to the moment the logo would leave for the app.
  /// 3900 ms is the designed pace; tests use a shorter value.
  final Duration speed;

  @override
  State<LaunchSequence> createState() => _LaunchSequenceState();
}

class _LaunchSequenceState extends State<LaunchSequence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: (widget.speed.inMilliseconds * _kTotal / _kDockStart)
          .round(),
    ),
  );
  late final Animation<double> _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(_kDockEnd / _kTotal, 1),
  );
  bool _interactive = false;
  bool _reduced = false;
  bool _finishedCalled = false;
  bool _started = false;
  Timer? _reducedTimer;

  double get _ms => _c.value * _kTotal;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced = AppMotion.reduced(context);
    if (_reduced) {
      _c.value = _kRuleEnd / _kTotal;
      _reducedTimer = Timer(const Duration(seconds: 1), () {
        if (!mounted) return;
        _c.value = 1;
        setState(() => _interactive = true);
        _maybeFinish();
      });
    } else {
      unawaited(_c.forward());
    }
  }

  @override
  void didUpdateWidget(LaunchSequence old) {
    super.didUpdateWidget(old);
    if (old.welcomeNeeded == null && widget.welcomeNeeded != null) {
      if (!_reduced && !_c.isAnimating && _c.value < 1) {
        unawaited(_c.forward());
      }
    }
    _maybeFinish();
  }

  void _onTick() {
    final ms = _ms;
    if (!_reduced && ms >= _kDockStart && widget.welcomeNeeded == null) {
      _c.stop(); // wait for the decision; resumed in didUpdateWidget
      return;
    }
    if (!_interactive && ms >= _kDockEnd && widget.welcomeNeeded == true) {
      setState(() => _interactive = true);
    }
    _maybeFinish();
  }

  void _maybeFinish() {
    if (_finishedCalled) return;
    final atDock = _ms >= _kDockStart || (_reduced && _c.value >= 1);
    if (widget.welcomeNeeded == false && atDock) {
      _finishedCalled = true;
      scheduleMicrotask(() {
        if (mounted) widget.onFinished();
      });
    }
  }

  void _skip() {
    if (_reduced || _c.value >= _kDockEnd / _kTotal) return;
    unawaited(
      _c.animateTo(
        1,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _reducedTimer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.welcomeNeeded == true) {
      return Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: !_interactive && !_reduced,
              child: WelcomeScreen(
                accountController: widget.accountController,
                onGuest: widget.onGuest,
                handoff: WelcomeHandoff(reveal: _reveal, clock: _c),
              ),
            ),
            // Tap to fast-forward while the logo is still being written.
            if (!_interactive && !_reduced)
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('launch_intro'),
                  behavior: HitTestBehavior.translucent,
                  onTap: _skip,
                ),
              ),
          ],
        ),
      );
    }
    // Not decided yet, or heading into the app: the logo alone on ivory.
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        key: const Key('launch_intro'),
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: ColoredBox(
          color: AppColors.lightBackground,
          child: Center(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Transform.translate(
                  // Keep the row centred; the rule hangs below it.
                  offset: const Offset(0, (15 / _kFinalScale) / 2),
                  child: AnimatedLockup(ms: _ms),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
