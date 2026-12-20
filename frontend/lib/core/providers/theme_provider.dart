import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets/theme_fade.dart';
import '../storage/storage_keys.dart';
import 'core_providers.dart';

/// Riverpod 3 notifier managing the application's [ThemeMode] preference.
///
/// Backed by [localStorageServiceProvider] using [StorageKeys.themeMode].
class ThemeNotifier extends Notifier<ThemeMode> {
  bool _isInitialized = false;
  bool _userExplicitlyModified = false;
  String? _errorMessage;

  bool get isInitialized => _isInitialized;
  String? get errorMessage => _errorMessage;

  bool get isDarkMode => state == ThemeMode.dark;
  bool get isLightMode => state == ThemeMode.light;
  bool get isSystemMode => state == ThemeMode.system;

  @override
  ThemeMode build() => ThemeMode.system;

  /// Restores the saved theme preference asynchronously without overwriting
  /// an explicit selection made before restoration completes.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final raw = await ref
          .read(localStorageServiceProvider)
          .getString(StorageKeys.themeMode);
      if (!ref.mounted) return;
      if (!_userExplicitlyModified && raw != null) {
        final parsed = parseThemeMode(raw);
        if (state != parsed) {
          state = parsed;
        }
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load theme preference: $e';
    } finally {
      _isInitialized = true;
    }
  }

  /// Updates the active theme mode immediately and persists it to storage.
  Future<void> setThemeMode(ThemeMode mode) async {
    _userExplicitlyModified = true;
    if (state == mode) return;

    await ThemeFade.prepare();
    if (!ref.mounted) return;
    state = mode;

    try {
      await ref
          .read(localStorageServiceProvider)
          .setString(StorageKeys.themeMode, themeModeToString(mode));
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to persist theme preference: $e';
    }
  }

  static ThemeMode parseThemeMode(String value) {
    switch (value.trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String themeModeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}

/// Global provider for the application's [ThemeMode].
final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);
