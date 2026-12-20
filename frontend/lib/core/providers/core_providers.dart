import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/account/services/account_repository.dart';
import '../../features/account/services/google_auth_service.dart';
import '../../features/sections/services/offline_legal_data_source.dart';
import '../../features/sections/services/section_repository.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../security/token_storage.dart';
import '../storage/local_storage_service.dart';

/// Default timeout preserved for account/auth requests (Render free-tier cold starts).
const Duration kAccountApiTimeout = Duration(seconds: 60);

/// Default environment-aware API configuration (falls back to
/// [AppConfig.defaultApiBaseUrl] unless `--dart-define=API_BASE_URL` is set).
final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

/// API configuration for account/auth calls, preserving the 60-second timeout.
final accountAppConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(timeout: kAccountApiTimeout),
);

/// Shared [ApiClient] for general statutory/legal-content requests.
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(config: ref.watch(appConfigProvider));
  ref.onDispose(client.dispose);
  return client;
});

/// Dedicated [ApiClient] for account/auth requests with the 60-second timeout.
final accountApiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(config: ref.watch(accountAppConfigProvider));
  ref.onDispose(client.dispose);
  return client;
});

/// Device-local key-value persistence backed by `SharedPreferences`.
final localStorageServiceProvider = Provider<LocalStorageService>(
  (ref) => LocalStorageService(),
);

/// Platform secure storage for auth tokens (Keystore/Keychain).
/// Strictly isolated from `SharedPreferences`.
final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

/// Cached offline reader for the bundled `legal_data.json.gz` dataset.
/// Reuses [OfflineLegalDataSource.instance] so the gzip payload is decoded once.
final offlineLegalDataSourceProvider = Provider<OfflineLegalDataSource>(
  (ref) => OfflineLegalDataSource.instance,
);

/// Repository for BNS, BNSS, and BSA statutory content with offline fallback.
final sectionRepositoryProvider = Provider<SectionRepository>((ref) {
  return SectionRepository(
    apiClient: ref.watch(apiClientProvider),
    offlineDataSource: ref.watch(offlineLegalDataSourceProvider),
    enableOfflineFallback: true,
  );
});

/// Repository for `/api/v1` account and authentication endpoints.
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(apiClient: ref.watch(accountApiClientProvider));
});

/// Platform adapter for obtaining Google OAuth ID tokens.
final googleAuthServiceProvider = Provider<GoogleAuthService>((ref) {
  final service = PluginGoogleAuthService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
