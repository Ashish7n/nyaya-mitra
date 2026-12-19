import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exceptions.dart';
import '../models/account_models.dart';

/// Repository communicating with Nyaya Mitra's `/api/v1` account and auth endpoints.
///
/// Strictly separate from legal-content browsing/offline data, which remains
/// publicly accessible to both guests and registered users.
class AccountRepository {
  final ApiClient? _apiClient;

  AccountRepository({ApiClient? apiClient})
    : _apiClient = apiClient ?? _createConfiguredClient();

  /// Creates an unconfigured repository for tests exercising offline-only behavior.
  AccountRepository.offline() : _apiClient = null;

  static ApiClient _createConfiguredClient() {
    final config = AppConfig.fromEnvironment(
      timeout: const Duration(seconds: 60),
    );
    return ApiClient(config: config);
  }

  bool get isBackendConfigured => _apiClient != null;

  ApiClient _requireClient() {
    final client = _apiClient;
    if (client == null) {
      throw const BadRequestException(
        'Account features require a configured Nyaya Mitra backend server.',
      );
    }
    return client;
  }

  Map<String, String> _bearerHeaders(String accessToken) => <String, String>{
    'Authorization': 'Bearer $accessToken',
  };

  Future<AuthSessionResult> signInWithGoogle({
    required String idToken,
    String? deviceInfo,
  }) {
    final client = _requireClient();
    return client.post<AuthSessionResult>(
      '/api/v1/auth/google',
      body: <String, dynamic>{
        'id_token': idToken,
        if (deviceInfo != null && deviceInfo.trim().isNotEmpty)
          'device_info': deviceInfo.trim(),
      },
      fromJson: (json) =>
          AuthSessionResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/register',
      body: <String, dynamic>{
        'display_name': displayName.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
      },
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> verifyEmail({
    required String email,
    required String otp,
  }) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/verify-email',
      body: <String, dynamic>{
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      },
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> resendVerification({required String email}) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/resend-verification',
      body: <String, dynamic>{'email': email.trim().toLowerCase()},
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AuthSessionResult> loginWithEmail({
    required String email,
    required String password,
    String? deviceInfo,
  }) {
    final client = _requireClient();
    return client.post<AuthSessionResult>(
      '/api/v1/auth/login',
      body: <String, dynamic>{
        'email': email.trim().toLowerCase(),
        'password': password,
        if (deviceInfo != null && deviceInfo.trim().isNotEmpty)
          'device_info': deviceInfo.trim(),
      },
      fromJson: (json) =>
          AuthSessionResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> forgotPassword({required String email}) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/forgot-password',
      body: <String, dynamic>{'email': email.trim().toLowerCase()},
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<VerifyResetOtpResult> verifyResetOtp({
    required String email,
    required String otp,
  }) {
    final client = _requireClient();
    return client.post<VerifyResetOtpResult>(
      '/api/v1/auth/verify-reset-otp',
      body: <String, dynamic>{
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      },
      fromJson: (json) =>
          VerifyResetOtpResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> resetPassword({
    required String resetToken,
    required String newPassword,
    String? email,
  }) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/reset-password',
      body: <String, dynamic>{
        'reset_token': resetToken.trim(),
        'new_password': newPassword,
        if (email != null && email.trim().isNotEmpty)
          'email': email.trim().toLowerCase(),
      },
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountMessageResult> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) {
    final client = _requireClient();
    return client.post<AccountMessageResult>(
      '/api/v1/auth/change-password',
      headers: _bearerHeaders(accessToken),
      body: <String, dynamic>{
        'current_password': currentPassword,
        'new_password': newPassword,
      },
      fromJson: (json) =>
          AccountMessageResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AuthSessionResult> refreshSession({
    required String refreshToken,
    String? deviceInfo,
  }) {
    final client = _requireClient();
    return client.post<AuthSessionResult>(
      '/api/v1/auth/refresh',
      body: <String, dynamic>{
        'refresh_token': refreshToken,
        if (deviceInfo != null && deviceInfo.trim().isNotEmpty)
          'device_info': deviceInfo.trim(),
      },
      fromJson: (json) =>
          AuthSessionResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<void> logout({required String accessToken}) {
    final client = _requireClient();
    return client.post<void>(
      '/api/v1/auth/logout',
      headers: _bearerHeaders(accessToken),
      fromJson: (_) {},
    );
  }

  Future<int> logoutAll({required String accessToken}) {
    final client = _requireClient();
    return client.post<int>(
      '/api/v1/auth/logout-all',
      headers: _bearerHeaders(accessToken),
      fromJson: (json) {
        final map = json as Map<String, dynamic>;
        return (map['revoked_sessions'] as num?)?.toInt() ?? 0;
      },
    );
  }

  Future<AccountProfile> getMyProfile({required String accessToken}) {
    final client = _requireClient();
    return client.get<AccountProfile>(
      '/api/v1/users/me',
      headers: _bearerHeaders(accessToken),
      fromJson: (json) => AccountProfile.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AccountProfile> updateMyProfile({
    required String accessToken,
    String? displayName,
    String? preferredLanguage,
  }) {
    final client = _requireClient();
    final body = <String, dynamic>{
      if (displayName != null) 'display_name': displayName.trim(),
      if (preferredLanguage != null)
        'preferred_language': preferredLanguage.trim().toLowerCase(),
    };
    return client.patch<AccountProfile>(
      '/api/v1/users/me',
      headers: _bearerHeaders(accessToken),
      body: body,
      fromJson: (json) => AccountProfile.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<List<ActiveUserSession>> getActiveSessions({
    required String accessToken,
  }) {
    final client = _requireClient();
    return client.get<List<ActiveUserSession>>(
      '/api/v1/users/me/sessions',
      headers: _bearerHeaders(accessToken),
      fromJson: (json) {
        final map = json as Map<String, dynamic>;
        final rawList = map['sessions'] as List? ?? const [];
        return rawList
            .map((e) => ActiveUserSession.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
      },
    );
  }

  Future<void> revokeSession({
    required String accessToken,
    required String sessionId,
  }) {
    final client = _requireClient();
    return client.delete<void>(
      '/api/v1/users/me/sessions/$sessionId',
      headers: _bearerHeaders(accessToken),
      fromJson: (_) {},
    );
  }

  Future<AccountDeletionResult> deleteAccount({
    required String accessToken,
    String? googleIdToken,
    String? password,
    required String confirmation,
    String? reason,
  }) {
    final client = _requireClient();
    return client.delete<AccountDeletionResult>(
      '/api/v1/users/me',
      headers: _bearerHeaders(accessToken),
      body: <String, dynamic>{
        if (googleIdToken != null && googleIdToken.trim().isNotEmpty)
          'google_id_token': googleIdToken,
        if (password != null && password.isNotEmpty) 'password': password,
        'confirmation': confirmation,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
      fromJson: (json) =>
          AccountDeletionResult.fromJson(json as Map<String, dynamic>),
    );
  }

  void dispose() {
    _apiClient?.dispose();
  }
}
