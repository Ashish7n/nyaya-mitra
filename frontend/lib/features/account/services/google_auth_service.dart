import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_config.dart';

/// Thrown when the user explicitly cancels Google Sign-In.
class GoogleSignInCancelledException implements Exception {
  const GoogleSignInCancelledException();
}

/// Thrown when Google Sign-In fails due to configuration, SDK, or missing ID token.
class GoogleSignInAuthException implements Exception {
  final String message;

  const GoogleSignInAuthException(this.message);

  @override
  String toString() => message;
}

/// Platform adapter seam for obtaining Google OAuth ID tokens.
abstract class GoogleAuthService {
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  });
  Future<void> signOut();
}

/// Real `google_sign_in` (v7 Credential Manager / GIS Web) implementation
/// configured with [AppConfig.googleServerClientId] so Android uses it as
/// `serverClientId` and Web uses it as GIS `clientId`, matching the FastAPI
/// Web OAuth Client ID audience.
class PluginGoogleAuthService implements GoogleAuthService {
  final String serverClientId;
  Future<void>? _initFuture;
  bool _initialized = false;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _webEventsSubscription;
  final StreamController<String> _webIdTokenController =
      StreamController<String>.broadcast();
  final StreamController<String> _webErrorController =
      StreamController<String>.broadcast();

  PluginGoogleAuthService({String? serverClientId})
    : serverClientId = (serverClientId ?? AppConfig.googleServerClientId)
          .trim();

  /// Stream of verified Google ID tokens emitted by Web GIS button sign-ins.
  Stream<String> get webIdTokenEvents => _webIdTokenController.stream;

  /// Stream of human-readable Web GIS authentication errors.
  Stream<String> get webErrorEvents => _webErrorController.stream;

  /// Ensures platform initialization has completed (safe to call repeatedly).
  Future<void> ensureInitialized() => _ensureInitialized();

  Future<void> _ensureInitialized() {
    if (_initialized) return Future<void>.value();
    if (_initFuture != null) return _initFuture!;

    if (serverClientId.isEmpty) {
      return Future<void>.error(
        const GoogleSignInAuthException(
          'Google Sign-In client ID is not configured.',
        ),
      );
    }

    // google_sign_in_web asserts serverClientId == null and requires clientId.
    final pending =
        (kIsWeb
                ? GoogleSignIn.instance.initialize(clientId: serverClientId)
                : GoogleSignIn.instance.initialize(
                    serverClientId: serverClientId,
                  ))
            .then((_) {
              _initialized = true;
              if (kIsWeb) {
                _subscribeWebAuthEvents();
              }
            })
            .catchError((Object error) {
              _initFuture = null;
              throw error;
            });
    _initFuture = pending;
    return pending;
  }

  void _subscribeWebAuthEvents() {
    if (_webEventsSubscription != null) return;
    _webEventsSubscription = GoogleSignIn.instance.authenticationEvents.listen(
      (event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          final idToken = event.user.authentication.idToken?.trim() ?? '';
          if (idToken.isEmpty) {
            _webErrorController.add(
              'Google did not issue an identity token. Check OAuth Web Client ID configuration.',
            );
            return;
          }
          _webIdTokenController.add(idToken);
        }
      },
      onError: (Object error) {
        if (_isCancellationError(error)) return;
        _webErrorController.add(_toAuthException(error).message);
      },
    );
  }

  static bool _isCancellationError(Object error) {
    return error is GoogleSignInCancelledException ||
        (error is GoogleSignInException &&
            (error.code == GoogleSignInExceptionCode.canceled ||
                error.code == GoogleSignInExceptionCode.interrupted));
  }

  static GoogleSignInAuthException _toAuthException(Object error) {
    if (error is GoogleSignInAuthException) return error;
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
          return const GoogleSignInAuthException('Sign-in was cancelled.');
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          return GoogleSignInAuthException(
            'Google Sign-In configuration error${kDebugMode && error.description != null ? ': ${error.description}' : '.'}',
          );
        case GoogleSignInExceptionCode.uiUnavailable:
          return const GoogleSignInAuthException(
            'Google Sign-In UI could not be displayed right now.',
          );
        case GoogleSignInExceptionCode.userMismatch:
        case GoogleSignInExceptionCode.unknownError:
          return GoogleSignInAuthException(
            error.description?.trim().isNotEmpty == true
                ? error.description!.trim()
                : 'Google Sign-In failed. Please try again.',
          );
      }
    }
    return GoogleSignInAuthException(
      kDebugMode
          ? 'Google Sign-In failed: $error'
          : 'Unable to complete Google Sign-In right now.',
    );
  }

  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async {
    try {
      await _ensureInitialized();

      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const GoogleSignInAuthException(
          kIsWeb
              ? 'Use the Google Sign-In button shown above to sign in on Web.'
              : 'Google Sign-In is not available on this device. '
                    'Use Login with Email instead.',
        );
      }

      if (forceAccountSelection) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
      }

      final started = Stopwatch()..start();
      final GoogleSignInAccount account;
      try {
        account = await GoogleSignIn.instance.authenticate();
      } on GoogleSignInException catch (e) {
        // A "cancel" within a fraction of a second means no sheet was shown
        // (no Google account on the device, or a setup problem), not a user
        // choice. Say so instead of failing silently.
        if (!kIsWeb &&
            e.code == GoogleSignInExceptionCode.canceled &&
            started.elapsedMilliseconds < 600) {
          throw const GoogleSignInAuthException(
            'Google sign-in could not open. Add a Google account to this '
            'device and try again, or use Login with Email.',
          );
        }
        rethrow;
      }
      final idToken = account.authentication.idToken?.trim() ?? '';
      if (idToken.isEmpty) {
        throw const GoogleSignInAuthException(
          'Google did not issue an identity token. Check OAuth Web Client ID configuration.',
        );
      }
      return idToken;
    } on GoogleSignInCancelledException {
      rethrow;
    } on GoogleSignInAuthException {
      rethrow;
    } catch (error) {
      if (_isCancellationError(error)) {
        throw const GoogleSignInCancelledException();
      }
      throw _toAuthException(error);
    }
  }

  @override
  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _webEventsSubscription?.cancel();
    _webEventsSubscription = null;
    await _webIdTokenController.close();
    await _webErrorController.close();
  }
}
