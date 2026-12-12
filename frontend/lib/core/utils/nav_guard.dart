import 'package:flutter/material.dart';

/// Ignores a second navigation that arrives within a short window of the
/// previous one, so a double tap cannot push the same screen twice.
abstract final class NavGuard {
  static DateTime? _last;
  static const _window = Duration(milliseconds: 450);

  static bool get _allowed {
    final now = DateTime.now();
    if (_last != null && now.difference(_last!) < _window) return false;
    _last = now;
    return true;
  }

  static Future<T?> push<T>(BuildContext context, Route<T> route) {
    if (!_allowed) return Future<T?>.value(null);
    return Navigator.of(context).push(route);
  }
}
