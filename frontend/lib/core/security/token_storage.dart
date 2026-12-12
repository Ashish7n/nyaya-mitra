import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Auth credentials persisted in platform secure storage (Keystore/Keychain).
///
/// Authentication tokens are strictly isolated from `SharedPreferences`.
class StoredAuthTokens {
  final String accessToken;
  final String refreshToken;
  final String sessionId;

  const StoredAuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
  });

  bool get isValid =>
      accessToken.trim().isNotEmpty &&
      refreshToken.trim().isNotEmpty &&
      sessionId.trim().isNotEmpty;
}

/// Abstract key-value seam enabling deterministic secure-storage tests.
abstract class SecureKeyValueStore {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String? value});
  Future<void> delete({required String key});
}

/// Production implementation backed by [FlutterSecureStorage].
class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  final FlutterSecureStorage _storage;

  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
          );

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String? value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

/// Non-persistent memory store strictly for unit and widget tests.
class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _entries = <String, String>{};

  Map<String, String> get debugSnapshot => Map.unmodifiable(_entries);

  @override
  Future<String?> read({required String key}) async => _entries[key];

  @override
  Future<void> write({required String key, required String? value}) async {
    if (value == null) {
      _entries.remove(key);
    } else {
      _entries[key] = value;
    }
  }

  @override
  Future<void> delete({required String key}) async {
    _entries.remove(key);
  }
}

/// Secure token store for Nyaya Mitra RS256 access tokens, rotating refresh
/// tokens, and active server session IDs.
class TokenStorage {
  static const String accessTokenKey = 'nyaya_mitra_auth_access_token';
  static const String refreshTokenKey = 'nyaya_mitra_auth_refresh_token';
  static const String sessionIdKey = 'nyaya_mitra_auth_session_id';

  final SecureKeyValueStore _store;

  TokenStorage({SecureKeyValueStore? store})
    : _store = store ?? FlutterSecureKeyValueStore();

  Future<void> saveTokens(StoredAuthTokens tokens) async {
    await Future.wait([
      _store.write(key: accessTokenKey, value: tokens.accessToken),
      _store.write(key: refreshTokenKey, value: tokens.refreshToken),
      _store.write(key: sessionIdKey, value: tokens.sessionId),
    ]);
  }

  Future<StoredAuthTokens?> readTokens() async {
    try {
      final results = await Future.wait([
        _store.read(key: accessTokenKey),
        _store.read(key: refreshTokenKey),
        _store.read(key: sessionIdKey),
      ]);
      final access = results[0]?.trim() ?? '';
      final refresh = results[1]?.trim() ?? '';
      final sessionId = results[2]?.trim() ?? '';
      if (access.isEmpty || refresh.isEmpty || sessionId.isEmpty) {
        return null;
      }
      return StoredAuthTokens(
        accessToken: access,
        refreshToken: refresh,
        sessionId: sessionId,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearTokens() async {
    await Future.wait([
      _store.delete(key: accessTokenKey),
      _store.delete(key: refreshTokenKey),
      _store.delete(key: sessionIdKey),
    ]);
  }
}
