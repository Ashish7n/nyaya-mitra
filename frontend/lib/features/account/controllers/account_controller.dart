import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_exceptions.dart';
import '../../../core/security/token_storage.dart';
import '../models/account_models.dart';
import '../services/account_repository.dart';
import '../services/auth_validation.dart';
import '../services/google_auth_service.dart';
import '../services/welcome_prefs.dart';

/// Supported transactional OTP purposes matching backend `email_otp_challenges`.
abstract final class OtpPurpose {
  static const String emailVerification = 'email_verification';
  static const String passwordReset = 'password_reset';
}

/// Account lifecycle states matching Nyaya Mitra's guest-first architecture.
enum AccountAuthState {
  guest,
  signingIn,
  registered,
  sessionExpired,
  signingOut,
}

/// Coordinates Guest mode, Google Sign-In, single-flight token refresh,
/// session management, profile updates, and account deletion.
///
/// Never manages, syncs, uploads, or clears device-local bookmarks or
/// reading history across sign-in, logout, account switching, or deletion.
class AccountController extends ChangeNotifier {
  static const Duration otpValidityDuration = Duration(minutes: 5);
  static const Duration otpResendCooldownDuration = Duration(seconds: 60);

  final AccountRepository _repository;
  final bool _ownsRepository;
  final GoogleAuthService _googleAuthService;
  final bool _ownsGoogleAuthService;
  final TokenStorage _tokenStorage;
  final String? Function()? _deviceInfoProvider;
  final void Function(String preferredLanguage)? _onLanguageSynced;
  final DateTime Function() _nowProvider;

  AccountAuthState _state = AccountAuthState.guest;
  AccountProfile? _profile;
  List<ActiveUserSession> _sessions = const <ActiveUserSession>[];
  String? _currentSessionId;

  bool _isInitialized = false;
  bool _isMutating = false;
  bool _hasUnverifiedStoredSession = false;
  bool _lastLoginRequiresVerification = false;
  int _welcomeGateRevision = 0;
  DateTime? _resendCooldownUntil;
  final Map<String, DateTime> _otpCooldownsByKey = <String, DateTime>{};
  final Map<String, DateTime> _otpExpiryByKey = <String, DateTime>{};
  String? _errorMessage;
  String? _statusNotice;

  Future<StoredAuthTokens?>? _refreshInFlight;
  Future<bool>? _signInInFlight;

  AccountController({
    AccountRepository? repository,
    GoogleAuthService? googleAuthService,
    TokenStorage? tokenStorage,
    String? Function()? deviceInfoProvider,
    void Function(String preferredLanguage)? onLanguageSynced,
    DateTime Function()? nowProvider,
  }) : _repository = repository ?? AccountRepository(),
       _ownsRepository = repository == null,
       _googleAuthService = googleAuthService ?? PluginGoogleAuthService(),
       _ownsGoogleAuthService = googleAuthService == null,
       _tokenStorage = tokenStorage ?? TokenStorage(),
       _deviceInfoProvider = deviceInfoProvider,
       _onLanguageSynced = onLanguageSynced,
       _nowProvider = nowProvider ?? DateTime.now;

  AccountAuthState get state => _state;
  AccountProfile? get profile => _profile;
  List<ActiveUserSession> get sessions => List.unmodifiable(_sessions);
  String? get currentSessionId => _currentSessionId;
  bool get isInitialized => _isInitialized;
  bool get isRegistered =>
      _state == AccountAuthState.registered && _profile != null;
  bool get isGuest => _state == AccountAuthState.guest;
  bool get isBusy =>
      _state == AccountAuthState.signingIn ||
      _state == AccountAuthState.signingOut ||
      _isMutating;
  bool get hasUnverifiedStoredSession => _hasUnverifiedStoredSession;
  bool get lastLoginRequiresVerification => _lastLoginRequiresVerification;
  int get welcomeGateRevision => _welcomeGateRevision;

  String _otpKey(String purpose, String email) =>
      '$purpose:${AuthValidation.normalizeEmail(email)}';

  int resendCooldownSecondsFor(String purpose, String email) {
    final normalized = AuthValidation.normalizeEmail(email);
    if (normalized.isEmpty) return resendCooldownSeconds;
    return _secondsUntil(_otpCooldownsByKey[_otpKey(purpose, normalized)]);
  }

  int otpRemainingSecondsFor(String purpose, String email) {
    final normalized = AuthValidation.normalizeEmail(email);
    if (normalized.isEmpty) return 0;
    return _secondsUntil(_otpExpiryByKey[_otpKey(purpose, normalized)]);
  }

  bool hasTrackedOtpWindow(String purpose, String email) =>
      _otpExpiryByKey.containsKey(_otpKey(purpose, email));

  int get resendCooldownSeconds => _secondsUntil(_resendCooldownUntil);

  int _secondsUntil(DateTime? deadline) {
    if (deadline == null) return 0;
    final remaining = deadline.difference(_nowProvider()).inSeconds;
    return remaining > 0 ? remaining : 0;
  }

  bool get isResendOnCooldown => resendCooldownSeconds > 0;
  bool isResendOnCooldownFor(String purpose, String email) =>
      resendCooldownSecondsFor(purpose, email) > 0;

  void _recordOtpIssued(String purpose, String email) {
    final now = _nowProvider();
    final key = _otpKey(purpose, email);
    final cooldownUntil = now.add(otpResendCooldownDuration);
    _otpCooldownsByKey[key] = cooldownUntil;
    _otpExpiryByKey[key] = now.add(otpValidityDuration);
    if (purpose == OtpPurpose.emailVerification) {
      _resendCooldownUntil = cooldownUntil;
    }
  }

  void _clearOtpState(String purpose, String email) {
    final key = _otpKey(purpose, email);
    _otpCooldownsByKey.remove(key);
    _otpExpiryByKey.remove(key);
    if (purpose == OtpPurpose.emailVerification) {
      _resendCooldownUntil = null;
    }
  }

  bool get isBackendConfigured => _repository.isBackendConfigured;
  bool get usesWebSignInButton =>
      kIsWeb && _googleAuthService is PluginGoogleAuthService;
  String? get errorMessage => _errorMessage;
  String? get statusNotice => _statusNotice;

  Stream<String> get webIdTokenEvents {
    final auth = _googleAuthService;
    if (auth is PluginGoogleAuthService) return auth.webIdTokenEvents;
    return const Stream<String>.empty();
  }

  Stream<String> get webErrorEvents {
    final auth = _googleAuthService;
    if (auth is PluginGoogleAuthService) return auth.webErrorEvents;
    return const Stream<String>.empty();
  }

  Future<void> ensureWebGoogleInitialized() async {
    final auth = _googleAuthService;
    if (auth is PluginGoogleAuthService) {
      await auth.ensureInitialized();
    }
  }

  void reportWebSignInError(String message) {
    _statusNotice = null;
    _errorMessage = message;
    notifyListeners();
  }

  /// Registers a new email/password account and starts the 5-minute OTP window
  /// without altering Guest mode or device-local bookmarks & reading history.
  Future<bool> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) async {
    _errorMessage = null;
    _statusNotice = null;
    _lastLoginRequiresVerification = false;

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Account registration requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    final normalizedEmail = AuthValidation.normalizeEmail(email);
    _setMutating(true);
    try {
      final res = await _repository.registerWithEmail(
        displayName: displayName,
        email: normalizedEmail,
        password: password,
      );
      _recordOtpIssued(OtpPurpose.emailVerification, normalizedEmail);
      _statusNotice = res.message;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to create account right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Validates a 6-digit email verification OTP against the backend.
  Future<bool> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    _errorMessage = null;
    _statusNotice = null;

    final normalizedEmail = AuthValidation.normalizeEmail(email);
    final emailErr = AuthValidation.validateEmail(normalizedEmail);
    if (emailErr != null) {
      _errorMessage = emailErr;
      notifyListeners();
      return false;
    }
    final normalizedOtp = AuthValidation.normalizeOtp(otp);
    final otpErr = AuthValidation.validateOtp(normalizedOtp);
    if (otpErr != null) {
      _errorMessage = otpErr;
      notifyListeners();
      return false;
    }

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Email verification requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    _setMutating(true);
    try {
      final res = await _repository.verifyEmail(
        email: normalizedEmail,
        otp: normalizedOtp,
      );
      _clearOtpState(OtpPurpose.emailVerification, normalizedEmail);
      _lastLoginRequiresVerification = false;
      _statusNotice = res.message;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to verify email right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Resends a 6-digit verification OTP if the 60-second cooldown has elapsed.
  Future<bool> resendVerificationEmail({required String email}) async {
    _errorMessage = null;
    _statusNotice = null;

    final normalizedEmail = AuthValidation.normalizeEmail(email);
    final emailErr = AuthValidation.validateEmail(normalizedEmail);
    if (emailErr != null) {
      _errorMessage = emailErr;
      notifyListeners();
      return false;
    }

    final cooldown = resendCooldownSecondsFor(
      OtpPurpose.emailVerification,
      normalizedEmail,
    );
    if (cooldown > 0) {
      _errorMessage =
          'Please wait ${cooldown}s before requesting another verification code.';
      notifyListeners();
      return false;
    }

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Resending verification requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    _setMutating(true);
    try {
      final res = await _repository.resendVerification(email: normalizedEmail);
      _recordOtpIssued(OtpPurpose.emailVerification, normalizedEmail);
      _statusNotice = res.message;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage =
          'Unable to resend verification code right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Signs in using email and password, persisting RS256/refresh tokens strictly
  /// in [TokenStorage] and keeping local bookmarks/reading history untouched.
  Future<bool> loginWithEmail({
    required String email,
    required String password,
  }) async {
    if (_signInInFlight != null) return _signInInFlight!;
    final future = _performEmailLogin(email: email, password: password)
        .whenComplete(() {
          _signInInFlight = null;
        });
    _signInInFlight = future;
    return future;
  }

  Future<bool> _performEmailLogin({
    required String email,
    required String password,
  }) async {
    final previousState = _state;
    final previousProfile = _profile;

    _errorMessage = null;
    _statusNotice = null;
    _lastLoginRequiresVerification = false;

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Sign-in is unavailable offline because no backend server is configured.';
      notifyListeners();
      return false;
    }

    _state = AccountAuthState.signingIn;
    notifyListeners();

    try {
      final result = await _repository.loginWithEmail(
        email: email,
        password: password,
        deviceInfo: _resolveDeviceInfo(),
      );

      await _tokenStorage.saveTokens(result.tokens);
      _profile = result.user;
      _currentSessionId = result.tokens.sessionId;
      _sessions = const <ActiveUserSession>[];
      _hasUnverifiedStoredSession = false;
      _lastLoginRequiresVerification = false;
      _state = AccountAuthState.registered;
      _errorMessage = null;
      _statusNotice =
          'Signed in as ${titleCaseName(result.user.displayName)} (${result.user.publicUserId}).';
      notifyListeners();
      return true;
    } on ForbiddenException catch (e) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _lastLoginRequiresVerification = e.message.toLowerCase().contains(
        'verify your email',
      );
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on ApiException catch (e) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _errorMessage = 'Unable to sign in right now. Please try again.';
      notifyListeners();
      return false;
    }
  }

  /// Requests a 6-digit password reset OTP (always returns generic backend message).
  Future<bool> requestPasswordReset({required String email}) async {
    _errorMessage = null;
    _statusNotice = null;

    final normalizedEmail = AuthValidation.normalizeEmail(email);
    final emailErr = AuthValidation.validateEmail(normalizedEmail);
    if (emailErr != null) {
      _errorMessage = emailErr;
      notifyListeners();
      return false;
    }

    final cooldown = resendCooldownSecondsFor(
      OtpPurpose.passwordReset,
      normalizedEmail,
    );
    if (cooldown > 0) {
      _errorMessage =
          'Please wait ${cooldown}s before requesting another reset code.';
      notifyListeners();
      return false;
    }

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Password reset requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    _setMutating(true);
    try {
      final res = await _repository.forgotPassword(email: normalizedEmail);
      _recordOtpIssued(OtpPurpose.passwordReset, normalizedEmail);
      _statusNotice = res.message;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage =
          'Unable to send password reset code right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Verifies a 6-digit password reset OTP and returns the single-use reset token.
  Future<String?> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    _errorMessage = null;
    _statusNotice = null;

    final normalizedEmail = AuthValidation.normalizeEmail(email);
    final emailErr = AuthValidation.validateEmail(normalizedEmail);
    if (emailErr != null) {
      _errorMessage = emailErr;
      notifyListeners();
      return null;
    }
    final normalizedOtp = AuthValidation.normalizeOtp(otp);
    final otpErr = AuthValidation.validateOtp(normalizedOtp);
    if (otpErr != null) {
      _errorMessage = otpErr;
      notifyListeners();
      return null;
    }

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Password reset requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return null;
    }

    _setMutating(true);
    try {
      final res = await _repository.verifyResetOtp(
        email: normalizedEmail,
        otp: normalizedOtp,
      );
      _clearOtpState(OtpPurpose.passwordReset, normalizedEmail);
      _statusNotice = res.message;
      return res.resetToken;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (_) {
      _errorMessage =
          'Unable to verify reset code right now. Please try again.';
      return null;
    } finally {
      _setMutating(false);
    }
  }

  /// Resets password using the verified short-lived reset token (revokes sessions server-side).
  Future<bool> resetPassword({
    required String resetToken,
    required String newPassword,
    String? email,
  }) async {
    _errorMessage = null;
    _statusNotice = null;

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Password reset requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    _setMutating(true);
    try {
      final res = await _repository.resetPassword(
        resetToken: resetToken,
        newPassword: newPassword,
        email: email,
      );
      if (isRegistered) {
        await _clearSessionState(
          nextState: AccountAuthState.guest,
          notice: res.message,
        );
      } else {
        _statusNotice = res.message;
      }
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to reset password right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Changes the authenticated account's local password, revoking other device sessions.
  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _errorMessage = null;
    _statusNotice = null;

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Password change requires a configured Nyaya Mitra backend server.';
      notifyListeners();
      return false;
    }

    _setMutating(true);
    try {
      final res = await _executeAuthenticated(
        (accessToken) => _repository.changePassword(
          accessToken: accessToken,
          currentPassword: currentPassword,
          newPassword: newPassword,
        ),
      );
      _sessions = const <ActiveUserSession>[];
      _statusNotice = res.message;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to change password right now. Please try again.';
      return false;
    } finally {
      _setMutating(false);
    }
  }

  String? _resolveDeviceInfo() {
    final custom = _deviceInfoProvider?.call()?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    if (kIsWeb) return 'Nyaya Mitra Web';
    return 'Nyaya Mitra ${defaultTargetPlatform.name}';
  }

  void clearMessages() {
    if (_errorMessage == null && _statusNotice == null) return;
    _errorMessage = null;
    _statusNotice = null;
    notifyListeners();
  }

  /// Restores any stored session against the backend without blocking Guest usage.
  Future<void> initialize() async {
    if (_isInitialized) return;

    // Warm up Google Sign-In now so the first tap on the button is instant.
    final google = _googleAuthService;
    if (google is PluginGoogleAuthService) {
      unawaited(google.ensureInitialized().catchError((_) {}));
    }

    try {
      final stored = await _tokenStorage.readTokens();
      if (stored == null) {
        _state = AccountAuthState.guest;
        _profile = null;
        _currentSessionId = null;
        _hasUnverifiedStoredSession = false;
        return;
      }

      if (!_repository.isBackendConfigured) {
        _state = AccountAuthState.guest;
        _hasUnverifiedStoredSession = true;
        _statusNotice =
            'Saved sign-in cannot be verified without a configured backend. '
            'Continuing in guest mode.';
        return;
      }

      _currentSessionId = stored.sessionId;
      final restoredProfile = await _executeAuthenticated(
        (accessToken) => _repository.getMyProfile(accessToken: accessToken),
      );
      _profile = restoredProfile;
      _state = AccountAuthState.registered;
      _hasUnverifiedStoredSession = false;
      _errorMessage = null;
      _statusNotice = null;
    } on UnauthorizedException {
      await _clearSessionState(
        nextState: AccountAuthState.sessionExpired,
        notice: 'Your previous session expired. Please sign in again.',
      );
    } on ForbiddenException catch (e) {
      await _clearSessionState(
        nextState: AccountAuthState.sessionExpired,
        error: e.message,
      );
    } on ApiException catch (e) {
      // Backend unreachable / timeout: do not destroy stored 30-day tokens and do not block guest mode.
      _state = AccountAuthState.guest;
      _profile = null;
      _hasUnverifiedStoredSession = true;
      _statusNotice = e is NetworkException || e is ApiTimeoutException
          ? 'Offline: saved sign-in could not be verified yet. Guest mode remains active.'
          : e.message;
    } catch (_) {
      _state = AccountAuthState.guest;
      _profile = null;
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Runs a Google Sign-In flow (protected against concurrent taps).
  Future<bool> signInWithGoogle() {
    if (_signInInFlight != null) return _signInInFlight!;
    final future =
        _performGoogleSignIn(
          switchAccount: false,
          obtainToken: () => _googleAuthService.authenticateAndGetIdToken(
            forceAccountSelection: false,
          ),
        ).whenComplete(() {
          _signInInFlight = null;
        });
    _signInInFlight = future;
    return future;
  }

  /// Completes sign-in from a Google ID token issued by the Web GIS button.
  Future<bool> signInWithWebIdToken(String idToken) {
    if (_signInInFlight != null) return _signInInFlight!;
    final future =
        _performGoogleSignIn(
          switchAccount: false,
          obtainToken: () async => idToken,
        ).whenComplete(() {
          _signInInFlight = null;
        });
    _signInInFlight = future;
    return future;
  }

  /// Prompts the Google account picker to switch to another registered account.
  ///
  /// Preserves all local bookmarks and reading history without transfer prompts.
  /// If cancelled, leaves the currently active registered session intact.
  Future<bool> switchAccount() {
    if (_signInInFlight != null) return _signInInFlight!;
    final future =
        _performGoogleSignIn(
          switchAccount: true,
          obtainToken: () => _googleAuthService.authenticateAndGetIdToken(
            forceAccountSelection: true,
          ),
        ).whenComplete(() {
          _signInInFlight = null;
        });
    _signInInFlight = future;
    return future;
  }

  /// Completes account switching from a Google ID token issued by the Web GIS button.
  Future<bool> switchAccountWithWebIdToken(String idToken) {
    if (_signInInFlight != null) return _signInInFlight!;
    final future =
        _performGoogleSignIn(
          switchAccount: true,
          obtainToken: () async => idToken,
        ).whenComplete(() {
          _signInInFlight = null;
        });
    _signInInFlight = future;
    return future;
  }

  Future<bool> _performGoogleSignIn({
    required bool switchAccount,
    required Future<String> Function() obtainToken,
  }) async {
    final previousState = _state;
    final previousProfile = _profile;

    _errorMessage = null;
    _statusNotice = null;

    if (!_repository.isBackendConfigured) {
      _errorMessage =
          'Sign-in is unavailable offline because no backend server is configured.';
      notifyListeners();
      return false;
    }

    // Show "Signing in..." immediately, before any storage or SDK work.
    _state = AccountAuthState.signingIn;
    notifyListeners();
    final previousTokens = await _tokenStorage.readTokens();

    try {
      final idToken = await obtainToken();
      final result = await _repository.signInWithGoogle(
        idToken: idToken,
        deviceInfo: _resolveDeviceInfo(),
      );

      await _tokenStorage.saveTokens(result.tokens);

      if (switchAccount &&
          previousTokens != null &&
          previousTokens.sessionId != result.tokens.sessionId) {
        try {
          await _repository.logout(accessToken: previousTokens.accessToken);
        } catch (_) {
          // Best-effort revocation of previous account session.
        }
      }

      _profile = result.user;
      _currentSessionId = result.tokens.sessionId;
      _sessions = const <ActiveUserSession>[];
      _hasUnverifiedStoredSession = false;
      _state = AccountAuthState.registered;
      _errorMessage = null;
      _statusNotice = result.isNewAccount
          ? 'Welcome to Nyaya Mitra (${result.user.publicUserId}).'
          : 'Signed in as ${titleCaseName(result.user.displayName)} (${result.user.publicUserId}).';
      notifyListeners();
      return true;
    } on GoogleSignInCancelledException {
      if (switchAccount && previousProfile != null) {
        _state = previousState;
        _profile = previousProfile;
      } else {
        _state = previousTokens == null
            ? AccountAuthState.guest
            : previousState;
      }
      _errorMessage = null;
      notifyListeners();
      return false;
    } on GoogleSignInAuthException catch (e) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on ApiException catch (e) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _restoreStateAfterSignInFailure(previousState, previousProfile);
      _errorMessage = 'Unable to sign in right now. Please try again.';
      notifyListeners();
      return false;
    }
  }

  void _restoreStateAfterSignInFailure(
    AccountAuthState previousState,
    AccountProfile? previousProfile,
  ) {
    if (previousProfile != null &&
        previousState == AccountAuthState.registered) {
      _state = AccountAuthState.registered;
      _profile = previousProfile;
    } else if (previousState == AccountAuthState.sessionExpired) {
      _state = AccountAuthState.sessionExpired;
      _profile = null;
    } else {
      _state = AccountAuthState.guest;
      _profile = null;
    }
  }

  /// Admin calls reuse the current Google or email session and refresh flow.
  /// A role denial does not mean the account itself has been suspended.
  Future<T> executeAdminRequest<T>(Future<T> Function(String) request) =>
      _executeAuthenticated(request, clearOnForbidden: false);

  /// Executes an authenticated backend call with single-flight 401 refresh retry.
  Future<T> _executeAuthenticated<T>(
    Future<T> Function(String accessToken) request, {
    bool clearOnForbidden = true,
  }) async {
    final stored = await _tokenStorage.readTokens();
    if (stored == null) {
      throw const UnauthorizedException('Authentication session unavailable.');
    }

    try {
      return await request(stored.accessToken);
    } on UnauthorizedException {
      final refreshed = await refreshSessionSingleFlight();
      if (refreshed == null) {
        rethrow;
      }
      try {
        return await request(refreshed.accessToken);
      } on UnauthorizedException {
        await _clearSessionState(
          nextState: AccountAuthState.sessionExpired,
          notice: 'Session is invalid or revoked. Please sign in again.',
        );
        rethrow;
      } on ForbiddenException catch (e) {
        if (!clearOnForbidden) rethrow;
        await _clearSessionState(
          nextState: AccountAuthState.sessionExpired,
          error: e.message,
        );
        rethrow;
      }
    } on ForbiddenException catch (e) {
      if (!clearOnForbidden) rethrow;
      await _clearSessionState(
        nextState: AccountAuthState.sessionExpired,
        error: e.message,
      );
      rethrow;
    }
  }

  /// Ensures concurrent 401 callers share one `POST /api/v1/auth/refresh` call
  /// so rotating refresh tokens are never sent twice and falsely flagged as reuse.
  Future<StoredAuthTokens?> refreshSessionSingleFlight() {
    if (_refreshInFlight != null) return _refreshInFlight!;
    final future = _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    _refreshInFlight = future;
    return future;
  }

  Future<StoredAuthTokens?> _performRefresh() async {
    final stored = await _tokenStorage.readTokens();
    if (stored == null || !_repository.isBackendConfigured) {
      return null;
    }

    try {
      final refreshed = await _repository.refreshSession(
        refreshToken: stored.refreshToken,
        deviceInfo: _resolveDeviceInfo(),
      );
      await _tokenStorage.saveTokens(refreshed.tokens);
      _profile = refreshed.user;
      _currentSessionId = refreshed.tokens.sessionId;
      _hasUnverifiedStoredSession = false;
      _state = AccountAuthState.registered;
      notifyListeners();
      return refreshed.tokens;
    } on UnauthorizedException {
      await _clearSessionState(
        nextState: AccountAuthState.sessionExpired,
        notice: 'Your session was revoked or expired. Please sign in again.',
      );
      return null;
    } on ForbiddenException catch (e) {
      await _clearSessionState(
        nextState: AccountAuthState.sessionExpired,
        error: e.message,
      );
      return null;
    }
  }

  /// Reloads the registered user's authoritative profile from FastAPI.
  Future<bool> refreshProfile() async {
    if (!_repository.isBackendConfigured) return false;
    _setMutating(true);
    _errorMessage = null;
    try {
      final fresh = await _executeAuthenticated(
        (accessToken) => _repository.getMyProfile(accessToken: accessToken),
      );
      _profile = fresh;
      _state = AccountAuthState.registered;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Updates mutable profile fields (`display_name`, `preferred_language`).
  /// Email remains read-only on the client and backend.
  Future<bool> updateProfile({
    String? displayName,
    String? preferredLanguage,
  }) async {
    _setMutating(true);
    _errorMessage = null;
    _statusNotice = null;
    try {
      final updated = await _executeAuthenticated(
        (accessToken) => _repository.updateMyProfile(
          accessToken: accessToken,
          displayName: displayName,
          preferredLanguage: preferredLanguage,
        ),
      );
      _profile = updated;
      if (preferredLanguage != null) {
        _onLanguageSynced?.call(updated.preferredLanguage);
      }
      _statusNotice = 'Profile updated.';
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Fetches active server sessions for the current account.
  Future<bool> loadActiveSessions() async {
    _setMutating(true);
    _errorMessage = null;
    try {
      final list = await _executeAuthenticated(
        (accessToken) =>
            _repository.getActiveSessions(accessToken: accessToken),
      );
      _sessions = List<ActiveUserSession>.unmodifiable(list);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Revokes a specific session. Revoking the current session signs out locally too.
  Future<bool> revokeSession(String sessionId) async {
    if (_currentSessionId != null && sessionId == _currentSessionId) {
      await logout();
      return true;
    }

    _setMutating(true);
    _errorMessage = null;
    _statusNotice = null;
    try {
      await _executeAuthenticated(
        (accessToken) => _repository.revokeSession(
          accessToken: accessToken,
          sessionId: sessionId,
        ),
      );
      _sessions = List<ActiveUserSession>.unmodifiable(
        _sessions.where((s) => s.sessionId != sessionId),
      );
      _statusNotice = 'Session revoked.';
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _setMutating(false);
    }
  }

  /// Signs out of the current session, clears secure tokens, and returns to Guest mode
  /// without disturbing local bookmarks or reading history.
  Future<void> logout() async {
    if (_state == AccountAuthState.signingOut) return;
    _state = AccountAuthState.signingOut;
    _errorMessage = null;
    _statusNotice = null;
    notifyListeners();

    final stored = await _tokenStorage.readTokens();
    if (stored != null && _repository.isBackendConfigured) {
      try {
        await _executeAuthenticated(
          (accessToken) => _repository.logout(accessToken: accessToken),
        );
      } catch (_) {
        // Always allow local sign-out even if server or token is already unavailable.
      }
    }

    await _googleAuthService.signOut();
    await WelcomePrefs.reset();
    _welcomeGateRevision++;
    await _clearSessionState(
      nextState: AccountAuthState.guest,
      notice: 'Signed out. Local bookmarks and history remain on this device.',
    );
  }

  /// Exits Guest mode and returns the app to the Welcome screen without
  /// modifying device-local bookmarks or reading history.
  Future<void> exitGuestMode() async {
    _errorMessage = null;
    _statusNotice = null;
    await WelcomePrefs.reset();
    _welcomeGateRevision++;
    notifyListeners();
  }

  /// Revokes all active sessions for the account and returns to Guest mode.
  Future<bool> logoutAllDevices() async {
    if (_state == AccountAuthState.signingOut) return false;
    _state = AccountAuthState.signingOut;
    _errorMessage = null;
    _statusNotice = null;
    notifyListeners();

    try {
      final revokedCount = await _executeAuthenticated(
        (accessToken) => _repository.logoutAll(accessToken: accessToken),
      );
      await _googleAuthService.signOut();
      await WelcomePrefs.reset();
      _welcomeGateRevision++;
      await _clearSessionState(
        nextState: AccountAuthState.guest,
        notice:
            'Signed out of all devices ($revokedCount active ${revokedCount == 1 ? 'session' : 'sessions'}).',
      );
      return true;
    } on ApiException catch (e) {
      _state = _profile != null
          ? AccountAuthState.registered
          : AccountAuthState.guest;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  /// Completes account deletion after fresh Google reauthentication and explicit confirmation.
  ///
  /// Clears secure tokens and returns to Guest mode while keeping local bookmarks
  /// and reading history intact.
  Future<AccountDeletionResult?> deleteAccount({
    required String confirmation,
    String? reason,
  }) => _performDeleteAccount(
    confirmation: confirmation,
    reason: reason,
    obtainToken: () => _googleAuthService.authenticateAndGetIdToken(
      forceAccountSelection: true,
    ),
  );

  /// Completes account deletion on Web using a fresh Google GIS button ID token.
  Future<AccountDeletionResult?> deleteAccountWithWebIdToken({
    required String idToken,
    required String confirmation,
    String? reason,
  }) => _performDeleteAccount(
    confirmation: confirmation,
    reason: reason,
    obtainToken: () async => idToken,
  );

  /// Completes account deletion for email/password accounts after verifying current password.
  Future<AccountDeletionResult?> deleteAccountWithPassword({
    required String password,
    required String confirmation,
    String? reason,
  }) async {
    if (confirmation.trim() != 'DELETE MY ACCOUNT') {
      _errorMessage =
          "Please enter 'DELETE MY ACCOUNT' exactly to confirm permanent deletion.";
      notifyListeners();
      return null;
    }
    if (password.isEmpty) {
      _errorMessage = 'Please enter your current password to confirm deletion.';
      notifyListeners();
      return null;
    }

    _setMutating(true);
    _errorMessage = null;
    _statusNotice = null;
    try {
      final result = await _executeAuthenticated(
        (accessToken) => _repository.deleteAccount(
          accessToken: accessToken,
          password: password,
          confirmation: confirmation.trim(),
          reason: reason,
        ),
      );

      await _clearSessionState(
        nextState: AccountAuthState.guest,
        notice:
            'Account ${result.retiredPublicUserId} deleted. Your local bookmarks and reading history remain on this device.',
      );
      return result;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } finally {
      _setMutating(false);
    }
  }

  Future<AccountDeletionResult?> _performDeleteAccount({
    required String confirmation,
    String? reason,
    required Future<String> Function() obtainToken,
  }) async {
    if (confirmation.trim() != 'DELETE MY ACCOUNT') {
      _errorMessage =
          "Please enter 'DELETE MY ACCOUNT' exactly to confirm permanent deletion.";
      notifyListeners();
      return null;
    }

    _setMutating(true);
    _errorMessage = null;
    _statusNotice = null;
    try {
      final freshGoogleToken = await obtainToken();

      final result = await _executeAuthenticated(
        (accessToken) => _repository.deleteAccount(
          accessToken: accessToken,
          googleIdToken: freshGoogleToken,
          confirmation: confirmation.trim(),
          reason: reason,
        ),
      );

      await _googleAuthService.signOut();
      await _clearSessionState(
        nextState: AccountAuthState.guest,
        notice:
            'Account ${result.retiredPublicUserId} deleted. Your local bookmarks and reading history remain on this device.',
      );
      return result;
    } on GoogleSignInCancelledException {
      _errorMessage = 'Google verification is required to delete your account.';
      return null;
    } on GoogleSignInAuthException catch (e) {
      _errorMessage = e.message;
      return null;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } finally {
      _setMutating(false);
    }
  }

  void _setMutating(bool value) {
    _isMutating = value;
    notifyListeners();
  }

  Future<void> _clearSessionState({
    required AccountAuthState nextState,
    String? error,
    String? notice,
  }) async {
    await _tokenStorage.clearTokens();
    _profile = null;
    _sessions = const <ActiveUserSession>[];
    _currentSessionId = null;
    _hasUnverifiedStoredSession = false;
    _state = nextState;
    _errorMessage = error;
    _statusNotice = notice;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_ownsRepository) {
      _repository.dispose();
    }
    if (_ownsGoogleAuthService &&
        _googleAuthService is PluginGoogleAuthService) {
      unawaited(_googleAuthService.dispose());
    }
    super.dispose();
  }
}
