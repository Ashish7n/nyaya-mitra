import '../../../core/security/token_storage.dart';

/// Capitalises the first letter of every word ("ashish kumar" -> "Ashish Kumar").
String titleCaseName(String input) => input
    .trim()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// Public Nyaya Mitra account profile returned by `/api/v1/users/me` and `/api/v1/auth/*`.
class AccountProfile {
  final String publicUserId;
  final String displayName;
  final String email;
  final bool emailVerified;
  final DateTime? emailVerifiedAt;
  final String preferredLanguage;
  final String accountStatus;
  final bool isTestingAccount;
  final String role;
  final bool hasPassword;
  final bool hasGoogle;
  final DateTime createdAt;
  final DateTime? lastLoginAt;

  const AccountProfile({
    required this.publicUserId,
    required this.displayName,
    required this.email,
    required this.emailVerified,
    this.emailVerifiedAt,
    required this.preferredLanguage,
    required this.accountStatus,
    required this.isTestingAccount,
    required this.role,
    this.hasPassword = false,
    this.hasGoogle = false,
    required this.createdAt,
    this.lastLoginAt,
  });

  bool get isActive => accountStatus.trim().toLowerCase() == 'active';
  bool get isSuspended => accountStatus.trim().toLowerCase() == 'suspended';

  factory AccountProfile.fromJson(Map<String, dynamic> json) {
    return AccountProfile(
      publicUserId: json['public_user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      emailVerified: json['email_verified'] == true,
      emailVerifiedAt: json['email_verified_at'] != null
          ? DateTime.tryParse(json['email_verified_at'].toString())
          : null,
      preferredLanguage: (json['preferred_language']?.toString() ?? 'en')
          .trim()
          .toLowerCase(),
      accountStatus: (json['account_status']?.toString() ?? 'active')
          .trim()
          .toLowerCase(),
      isTestingAccount: json['is_testing_account'] == true,
      role: (json['role']?.toString() ?? 'user').trim().toLowerCase(),
      hasPassword: json['has_password'] == true,
      hasGoogle: json['has_google'] == true,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastLoginAt: json['last_login_at'] != null
          ? DateTime.tryParse(json['last_login_at'].toString())
          : null,
    );
  }
}

/// Standard status/message response returned by registration, verification, and password endpoints.
class AccountMessageResult {
  final String status;
  final String message;
  final int? revokedSessions;

  const AccountMessageResult({
    required this.status,
    required this.message,
    this.revokedSessions,
  });

  factory AccountMessageResult.fromJson(Map<String, dynamic> json) {
    return AccountMessageResult(
      status: json['status']?.toString() ?? 'success',
      message: json['message']?.toString() ?? '',
      revokedSessions: (json['revoked_sessions'] as num?)?.toInt(),
    );
  }
}

/// Response returned by `POST /api/v1/auth/verify-reset-otp`.
class VerifyResetOtpResult {
  final String status;
  final String message;
  final String resetToken;

  const VerifyResetOtpResult({
    required this.status,
    required this.message,
    required this.resetToken,
  });

  factory VerifyResetOtpResult.fromJson(Map<String, dynamic> json) {
    final token = (json['reset_token']?.toString() ?? '').trim();
    if (token.isEmpty) {
      throw const FormatException(
        'Verify reset OTP response missing reset_token',
      );
    }
    return VerifyResetOtpResult(
      status: json['status']?.toString() ?? 'success',
      message: json['message']?.toString() ?? '',
      resetToken: token,
    );
  }
}

/// Response from `/api/v1/auth/google`, `/api/v1/auth/login`, and `/api/v1/auth/refresh`.
class AuthSessionResult {
  final StoredAuthTokens tokens;
  final String tokenType;
  final int expiresIn;
  final bool isNewAccount;
  final AccountProfile user;

  const AuthSessionResult({
    required this.tokens,
    required this.tokenType,
    required this.expiresIn,
    required this.isNewAccount,
    required this.user,
  });

  factory AuthSessionResult.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] as Map<String, dynamic>?;
    if (userMap == null) {
      throw const FormatException('Auth response missing user object');
    }
    final tokens = StoredAuthTokens(
      accessToken: json['access_token']?.toString() ?? '',
      refreshToken: json['refresh_token']?.toString() ?? '',
      sessionId: json['session_id']?.toString() ?? '',
    );
    if (!tokens.isValid) {
      throw const FormatException('Auth response missing session tokens');
    }

    return AuthSessionResult(
      tokens: tokens,
      tokenType: json['token_type']?.toString() ?? 'bearer',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 900,
      isNewAccount: json['is_new_account'] == true,
      user: AccountProfile.fromJson(userMap),
    );
  }
}

/// Active device/session item returned by `/api/v1/users/me/sessions`.
class ActiveUserSession {
  final String sessionId;
  final String? deviceInfo;
  final DateTime createdAt;
  final DateTime lastUsedAt;
  final DateTime expiresAt;
  final bool isCurrent;

  const ActiveUserSession({
    required this.sessionId,
    this.deviceInfo,
    required this.createdAt,
    required this.lastUsedAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  factory ActiveUserSession.fromJson(Map<String, dynamic> json) {
    return ActiveUserSession(
      sessionId: json['session_id']?.toString() ?? '',
      deviceInfo: json['device_info']?.toString(),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastUsedAt:
          DateTime.tryParse(json['last_used_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      expiresAt:
          DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      isCurrent: json['is_current'] == true,
    );
  }
}

/// Final response from `DELETE /api/v1/users/me`.
class AccountDeletionResult {
  final String status;
  final String message;
  final String retiredPublicUserId;
  final DateTime deletedAt;

  const AccountDeletionResult({
    required this.status,
    required this.message,
    required this.retiredPublicUserId,
    required this.deletedAt,
  });

  factory AccountDeletionResult.fromJson(Map<String, dynamic> json) {
    return AccountDeletionResult(
      status: json['status']?.toString() ?? 'success',
      message: json['message']?.toString() ?? 'Account deleted.',
      retiredPublicUserId: json['retired_public_user_id']?.toString() ?? '',
      deletedAt:
          DateTime.tryParse(json['deleted_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}
