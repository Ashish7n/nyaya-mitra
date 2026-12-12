/// Shared input validation and safe token extraction utilities for
/// Nyaya Mitra email/password authentication.
abstract final class AuthValidation {
  static const int minPasswordLength = 12;
  static const int maxPasswordLength = 256;
  static const int maxDisplayNameLength = 100;

  static final RegExp _emailRegex = RegExp(
    r"^[^\s@<>()\[\]\\,;:\x22]+@[^\s@<>()\[\]\\,;:\x22]+\.[^\s@<>()\[\]\\,;:\x22]{2,}$",
  );
  static final RegExp _tokenRegex = RegExp(r'^[A-Za-z0-9_-]{16,256}$');

  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  static String? validateDisplayName(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Please enter your display name.';
    }
    if (trimmed.length > maxDisplayNameLength) {
      return 'Display name must be $maxDisplayNameLength characters or fewer.';
    }
    return null;
  }

  static String? validateEmail(String? raw) {
    final normalized = normalizeEmail(raw ?? '');
    if (normalized.isEmpty) {
      return 'Please enter your email address.';
    }
    if (normalized.length > 254 || !_emailRegex.hasMatch(normalized)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  /// Enforces length >= 12 (supporting long passphrases without composition rules).
  static String? validateNewPassword(String? raw) {
    final value = raw ?? '';
    if (value.isEmpty) {
      return 'Please enter a password.';
    }
    if (value.trim().isEmpty) {
      return 'Password cannot consist only of spaces.';
    }
    if (value.length < minPasswordLength) {
      return 'Password must be at least $minPasswordLength characters long.';
    }
    if (value.length > maxPasswordLength) {
      return 'Password must be $maxPasswordLength characters or fewer.';
    }
    return null;
  }

  static String? validateLoginPassword(String? raw) {
    final value = raw ?? '';
    if (value.isEmpty) {
      return 'Please enter your password.';
    }
    if (value.length > maxPasswordLength) {
      return 'Password must be $maxPasswordLength characters or fewer.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? raw, String expected) {
    final value = raw ?? '';
    if (value.isEmpty) {
      return 'Please confirm your password.';
    }
    if (value != expected) {
      return 'Passwords do not match.';
    }
    return null;
  }

  static bool isValidOneTimeTokenFormat(String raw) =>
      _tokenRegex.hasMatch(raw.trim());

  /// Extracts a one-time token from either a raw token string or a Nyaya Mitra
  /// verification/reset URL. Returns null if malformed.
  static String? extractOneTimeToken(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    if (_tokenRegex.hasMatch(trimmed)) {
      return trimmed;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      final tokenParam = uri.queryParameters['token']?.trim() ?? '';
      if (_tokenRegex.hasMatch(tokenParam)) {
        return tokenParam;
      }
    }
    return null;
  }
}
