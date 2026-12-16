import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/storage_keys.dart';

/// Remembers that the user has already passed the Welcome screen, either by
/// choosing guest access or by signing in. Stored on this device only.
abstract final class WelcomePrefs {
  static Future<bool> isCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(StorageKeys.welcomeCompleted) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(StorageKeys.welcomeCompleted, true);
    } catch (_) {
      // Not being able to remember the choice only means Welcome shows again.
    }
  }

  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(StorageKeys.welcomeCompleted, false);
    } catch (_) {
      // Ignore preference write failure.
    }
  }
}
