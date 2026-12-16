/// Shared input validation and OTP normalization utilities for
/// Nyaya Mitra email/password authentication.
abstract final class AuthValidation {
  static const int minPasswordLength = 12;
  static const int maxPasswordLength = 256;
  static const int maxDisplayNameLength = 100;
  static const int otpLength = 6;

  static final RegExp _emailRegex = RegExp(
    r"^[^\s@<>()\[\]\\,;:\x22]+@[^\s@<>()\[\]\\,;:\x22]+\.[^\s@<>()\[\]\\,;:\x22]{2,}$",
  );
  static final RegExp _otpRegex = RegExp(r'^\d{6}$');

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

  /// Normalizes a pasted or typed OTP string by removing spaces and hyphens.
  static String normalizeOtp(String raw) =>
      raw.replaceAll(RegExp(r'[\s-]+'), '').trim();

  static bool isValidOtpFormat(String raw) =>
      _otpRegex.hasMatch(normalizeOtp(raw));

  static String? validateOtp(String? raw) {
    final normalized = normalizeOtp(raw ?? '');
    if (normalized.isEmpty) {
      return 'Please enter the 6-digit verification code.';
    }
    if (!_otpRegex.hasMatch(normalized)) {
      return 'Please enter all $otpLength digits of your verification code.';
    }
    return null;
  }
}
