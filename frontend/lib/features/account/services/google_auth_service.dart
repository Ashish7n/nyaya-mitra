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

  static bool _looksLikeConfigurationOrProviderFailure(String? rawDescription) {
    final lower = (rawDescription ?? '').trim().toLowerCase();
    if (lower.isEmpty) return false;
    const markers = <String>[
      '28444',
      'developer console',
      'developer_error',
      'reauth',
      '[10]',
      '[16]',
      '[17]',
      'provider',
      'credential manager',
      'play services',
      'not set up',
      'not configured',
      'network',
      'timeout',
      'cannot find',
      'no credential',
    ];
    return markers.any(lower.contains);
  }

  static bool _isUserDismissedCancellation(GoogleSignInException error) {
    if (error.code != GoogleSignInExceptionCode.canceled &&
        error.code != GoogleSignInExceptionCode.interrupted) {
      return false;
    }
    return !_looksLikeConfigurationOrProviderFailure(error.description);
  }

  static bool _isCancellationError(Object error) {
    return error is GoogleSignInCancelledException ||
        (error is GoogleSignInException && _isUserDismissedCancellation(error));
  }

  @visibleForTesting
  static Object mapAuthenticateException(
    Object error, {
    bool isWeb = kIsWeb,
    int elapsedMs = 1000,
  }) {
    if (error is GoogleSignInCancelledException) return error;
    if (error is GoogleSignInAuthException) return error;
    if (error is GoogleSignInException) {
      final desc = error.description?.trim() ?? '';
      final lower = desc.toLowerCase();
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        if (!isWeb && _looksLikeConfigurationOrProviderFailure(desc)) {
          return GoogleSignInAuthException(
            'Google Sign-In could not verify this app ($desc). Check Google OAuth SHA-1 configuration or use Login with Email.',
          );
        }
        if (!isWeb && elapsedMs < 600) {
          final hint = desc.isNotEmpty ? ' ($desc)' : '';
          return GoogleSignInAuthException(
            'Google Sign-In could not open$hint. Ensure a Google account is signed in on this device and the app SHA-1 is registered, or use Login with Email.',
          );
        }
        return const GoogleSignInCancelledException();
      }
      if (lower.startsWith('no credential available')) {
        return const GoogleSignInAuthException(
          'Google Sign-In found no matching credential on this device. Add a Google account or verify the release SHA-1 in Google Cloud Console, or use Login with Email.',
        );
      }
    }
    return _toAuthException(error);
  }

  static GoogleSignInAuthException _toAuthException(Object error) {
    if (error is GoogleSignInAuthException) return error;
    if (error is GoogleSignInException) {
      final desc = error.description?.trim() ?? '';
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
          return const GoogleSignInAuthException('Sign-in was cancelled.');
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          return GoogleSignInAuthException(
            'Google Sign-In configuration error${desc.isNotEmpty ? ': $desc' : '.'}',
          );
        case GoogleSignInExceptionCode.uiUnavailable:
          return const GoogleSignInAuthException(
            'Google Sign-In UI could not be displayed right now.',
          );
        case GoogleSignInExceptionCode.userMismatch:
        case GoogleSignInExceptionCode.unknownError:
          if (desc.toLowerCase().startsWith('no credential available')) {
            return const GoogleSignInAuthException(
              'Google Sign-In found no matching credential on this device. Add a Google account or verify the release SHA-1 in Google Cloud Console, or use Login with Email.',
            );
          }
          return GoogleSignInAuthException(
            desc.isNotEmpty ? desc : 'Google Sign-In failed. Please try again.',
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
      } catch (error) {
        throw mapAuthenticateException(
          error,
          isWeb: kIsWeb,
          elapsedMs: started.elapsedMilliseconds,
        );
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
