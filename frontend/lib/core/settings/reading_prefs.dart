import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reading text size for statutory text: Small, Medium (default), Large.
abstract final class ReadingPrefs {
  static const _key = 'reading_text_size';
  static const levels = {'Small': 0.9, 'Medium': 1.0, 'Large': 1.15};
  static final ValueNotifier<double> scale = ValueNotifier<double>(1.0);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      scale.value = p.getDouble(_key) ?? 1.0;
    } catch (_) {}
  }

  static Future<void> set(double v) async {
    scale.value = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setDouble(_key, v);
    } catch (_) {}
  }
}
