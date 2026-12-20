import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/storage_keys.dart';
import 'core_providers.dart';

/// Riverpod 3 notifier managing the default statutory reading language
/// (`'en'` or `'te'`).
///
/// Backed by [localStorageServiceProvider] using [StorageKeys.defaultLanguage].
class LanguageNotifier extends Notifier<String> {
  static const String english = 'en';
  static const String telugu = 'te';
  static const Set<String> supportedLanguages = {english, telugu};

  bool _isInitialized = false;
  bool _userExplicitlyModified = false;
  String? _errorMessage;

  bool get isInitialized => _isInitialized;
  String? get errorMessage => _errorMessage;

  bool get isEnglish => state == english;
  bool get isTelugu => state == telugu;

  @override
  String build() => english;

  /// Restores the saved default language asynchronously without overwriting
  /// an explicit selection made before restoration completes.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final raw = await ref
          .read(localStorageServiceProvider)
          .getString(StorageKeys.defaultLanguage);
      if (!ref.mounted) return;
      if (!_userExplicitlyModified && raw != null) {
        final parsed = parseLanguage(raw);
        if (state != parsed) {
          state = parsed;
        }
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load default language: $e';
    } finally {
      _isInitialized = true;
    }
  }

  /// Updates the default reading language immediately and persists it.
  /// Ignores unsupported language codes safely and avoids redundant writes.
  Future<void> setDefaultLanguage(String language) async {
    final normalized = language.trim().toLowerCase();
    if (!supportedLanguages.contains(normalized)) {
      return;
    }

    _userExplicitlyModified = true;
    if (state == normalized) return;

    state = normalized;

    try {
      await ref
          .read(localStorageServiceProvider)
          .setString(StorageKeys.defaultLanguage, normalized);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to persist default language: $e';
    }
  }

  static String parseLanguage(String value) {
    final normalized = value.trim().toLowerCase();
    if (supportedLanguages.contains(normalized)) {
      return normalized;
    }
    return english;
  }
}

/// Global provider for the default statutory reading language (`'en'` / `'te'`).
final languageProvider = NotifierProvider<LanguageNotifier, String>(
  LanguageNotifier.new,
);
