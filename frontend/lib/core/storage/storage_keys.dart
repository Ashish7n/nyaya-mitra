/// Centralized storage key constants for device local persistence.
///
/// Centralizing all keys ensures consistent naming across storage services
/// and controllers, eliminates literal string typos, and avoids key collisions.
abstract final class StorageKeys {
  /// Set once the user has passed the Welcome screen (guest or signed in).
  static const String welcomeCompleted = 'nyaya_mitra_welcome_completed';

  /// Key for locally saved BNS section bookmarks JSON payload.
  static const String bookmarks = 'nyaya_mitra_bookmarks';

  /// Key for recently viewed BNS sections history JSON payload.
  static const String recentHistory = 'nyaya_mitra_recent_history';

  /// Key for persisted theme mode preference ('system', 'light', 'dark').
  static const String themeMode = 'nyaya_mitra_theme_mode';

  /// Key for default preferred statutory reading language ('en', 'te').
  static const String defaultLanguage = 'nyaya_mitra_default_language';

  /// Unmodifiable set of all defined storage keys for auditing and testing.
  static const Set<String> allKeys = {
    bookmarks,
    recentHistory,
    themeMode,
    defaultLanguage,
  };
}
