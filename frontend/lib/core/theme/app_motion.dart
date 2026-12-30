import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Shared durations, curves and transitions.
abstract final class AppMotion {
  static const press = Duration(milliseconds: 120);
  static const icon = Duration(milliseconds: 180);
  static const tab = Duration(milliseconds: 250);
  static const expand = Duration(milliseconds: 300);
  static const content = Duration(milliseconds: 250);

  static const enter = Curves.easeOutCubic;
  static const move = Curves.easeInOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static const pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: FadeSlideTransitionsBuilder(),
      TargetPlatform.windows: FadeSlideTransitionsBuilder(),
      TargetPlatform.linux: FadeSlideTransitionsBuilder(),
      TargetPlatform.fuchsia: FadeSlideTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    },
  );
}

class FadeSlideTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlideTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeInOutCubic));
    final fade = animation.drive(
      CurveTween(curve: const Interval(0, 0.75, curve: Curves.easeOut)),
    );
    final outgoing = secondaryAnimation.drive(
      CurveTween(curve: Curves.easeInOut),
    );
    return FadeTransition(
      opacity: outgoing.drive(Tween(begin: 1.0, end: 0.88)),
      child: SlideTransition(
        position: outgoing.drive(
          Tween(begin: Offset.zero, end: const Offset(-0.025, 0)),
        ),
        child: FadeTransition(
          opacity: fade,
          child: SlideTransition(
            position: curved.drive(
              Tween(begin: const Offset(0.04, 0), end: Offset.zero),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Page route with a slightly longer, calmer transition than the default.
class SmoothPageRoute<T> extends MaterialPageRoute<T> {
  SmoothPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 360);
}
