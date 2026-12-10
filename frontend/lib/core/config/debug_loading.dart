import 'package:flutter/foundation.dart';

/// Development-only: `--dart-define=SLOW_LOADING=1` holds loading states for
/// 1.5 s so skeletons and the book loader can be inspected. Never active in
/// release builds.
abstract final class DebugLoading {
  static const bool enabled =
      !bool.fromEnvironment('dart.vm.product') &&
      int.fromEnvironment('SLOW_LOADING') == 1;

  static Future<void> hold() => enabled && !kReleaseMode
      ? Future<void>.delayed(const Duration(milliseconds: 1500))
      : Future<void>.value();
}
