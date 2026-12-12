import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'auth_validation.dart';

enum AuthLinkActionType { verifyEmail, resetPassword }

/// Parsed email verification or password-reset action from an incoming deep
/// link or initial web URL. Never carries access/refresh tokens or redirects.
class AuthLinkAction {
  final AuthLinkActionType type;
  final String token;

  const AuthLinkAction({required this.type, required this.token});

  String get dedupKey => '${type.name}:$token';
}

/// Controlled link parser & platform listener (Web `Uri.base` + Android
/// `nyayamitra://auth` MethodChannel). Rejects arbitrary redirect parameters.
class AuthLinkService {
  static const MethodChannel _channel = MethodChannel(
    'in.nyayamitra.app/deep_links',
  );

  /// Parses an incoming URI strictly if it matches controlled verification or
  /// password-reset link formats. Returns null for unrelated or malformed URIs.
  static AuthLinkAction? parseActionUri(Uri? uri) {
    if (uri == null) return null;

    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    if (scheme == 'nyayamitra') {
      if (host != 'auth') return null;
    } else if (scheme == 'http' || scheme == 'https') {
      final normalizedPath = uri.path.isEmpty ? '/' : uri.path;
      const allowedPaths = <String>{'/', '/api/v1/auth/action'};
      if (!allowedPaths.contains(normalizedPath)) {
        return null;
      }
    } else {
      return null;
    }

    final actionParam = (uri.queryParameters['action'] ?? '')
        .trim()
        .toLowerCase();
    final tokenParam = (uri.queryParameters['token'] ?? '').trim();

    if (!AuthValidation.isValidOneTimeTokenFormat(tokenParam)) {
      return null;
    }

    switch (actionParam) {
      case 'verify-email':
        return AuthLinkAction(
          type: AuthLinkActionType.verifyEmail,
          token: tokenParam,
        );
      case 'reset-password':
        return AuthLinkAction(
          type: AuthLinkActionType.resetPassword,
          token: tokenParam,
        );
      default:
        return null;
    }
  }

  static AuthLinkAction? parseRawLink(String? rawUrl) {
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return parseActionUri(Uri.tryParse(trimmed));
  }

  /// Checks initial Web URL or Android cold-start Intent URI safely.
  Future<AuthLinkAction?> getInitialAction() async {
    if (kIsWeb) {
      return parseActionUri(Uri.base);
    }
    try {
      final raw = await _channel.invokeMethod<String>('getInitialLink');
      return parseRawLink(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Subscribes to warm-start Android Intent links; no-op stream on Web/tests.
  Stream<AuthLinkAction> watchIncomingActions() {
    if (kIsWeb) {
      return const Stream<AuthLinkAction>.empty();
    }

    final controller = StreamController<AuthLinkAction>.broadcast();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onNewLink' && call.arguments is String) {
        final parsed = parseRawLink(call.arguments as String);
        if (parsed != null && !controller.isClosed) {
          controller.add(parsed);
        }
      }
    });
    controller.onCancel = () {
      _channel.setMethodCallHandler(null);
    };
    return controller.stream;
  }
}
