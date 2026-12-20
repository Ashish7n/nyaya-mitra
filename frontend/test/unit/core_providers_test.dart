import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthService implements GoogleAuthService {
  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async => 'fake-id-token';

  @override
  Future<void> signOut() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Core infrastructure providers (defaults)', () {
    test('preserves default hosted API URL and timeouts', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final appConfig = container.read(appConfigProvider);
      final accountConfig = container.read(accountAppConfigProvider);

      expect(appConfig.baseUrl, AppConfig.defaultApiBaseUrl);
      expect(appConfig.timeout, const Duration(seconds: 10));

      expect(accountConfig.baseUrl, AppConfig.defaultApiBaseUrl);
      expect(accountConfig.timeout, const Duration(seconds: 60));

      final apiClient = container.read(apiClientProvider);
      final accountApiClient = container.read(accountApiClientProvider);

      expect(apiClient.config.baseUrl, AppConfig.defaultApiBaseUrl);
      expect(apiClient.config.timeout, const Duration(seconds: 10));
      expect(accountApiClient.config.baseUrl, AppConfig.defaultApiBaseUrl);
      expect(accountApiClient.config.timeout, const Duration(seconds: 60));
      expect(identical(apiClient, accountApiClient), isFalse);
    });

    test('provides cached offline legal data source singleton', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final offline = container.read(offlineLegalDataSourceProvider);
      expect(identical(offline, OfflineLegalDataSource.instance), isTrue);
    });

    test('initializes storage, repositories, and Google auth service', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(localStorageServiceProvider),
        isA<LocalStorageService>(),
      );
      expect(container.read(tokenStorageProvider), isA<TokenStorage>());
      expect(
        container.read(sectionRepositoryProvider),
        isA<SectionRepository>(),
      );
      final accountRepo = container.read(accountRepositoryProvider);
      expect(accountRepo, isA<AccountRepository>());
      expect(accountRepo.isBackendConfigured, isTrue);
      expect(
        container.read(googleAuthServiceProvider),
        isA<PluginGoogleAuthService>(),
      );
    });
  });

  group('Core infrastructure providers (overrides)', () {
    test(
      'supports overriding configs, storage, offline source, and Google auth',
      () async {
        const overrideConfig = AppConfig(
          baseUrl: 'https://override.example.com',
          timeout: Duration(seconds: 15),
        );
        const overrideAccountConfig = AppConfig(
          baseUrl: 'https://auth-override.example.com',
          timeout: Duration(seconds: 45),
        );
        final fakeTokenStorage = TokenStorage(
          store: InMemorySecureKeyValueStore(),
        );
        final fakeLocalStorage = LocalStorageService();
        final fakeOffline = OfflineLegalDataSource();
        final fakeGoogleAuth = _FakeGoogleAuthService();

        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(overrideConfig),
            accountAppConfigProvider.overrideWithValue(overrideAccountConfig),
            tokenStorageProvider.overrideWithValue(fakeTokenStorage),
            localStorageServiceProvider.overrideWithValue(fakeLocalStorage),
            offlineLegalDataSourceProvider.overrideWithValue(fakeOffline),
            googleAuthServiceProvider.overrideWithValue(fakeGoogleAuth),
          ],
        );
        addTearDown(container.dispose);

        expect(
          container.read(apiClientProvider).config.baseUrl,
          'https://override.example.com',
        );
        expect(
          container.read(apiClientProvider).config.timeout,
          const Duration(seconds: 15),
        );
        expect(
          container.read(accountApiClientProvider).config.baseUrl,
          'https://auth-override.example.com',
        );
        expect(
          container.read(accountApiClientProvider).config.timeout,
          const Duration(seconds: 45),
        );
        expect(
          identical(container.read(tokenStorageProvider), fakeTokenStorage),
          isTrue,
        );
        expect(
          identical(
            container.read(localStorageServiceProvider),
            fakeLocalStorage,
          ),
          isTrue,
        );
        expect(
          identical(
            container.read(offlineLegalDataSourceProvider),
            fakeOffline,
          ),
          isTrue,
        );
        expect(
          identical(container.read(googleAuthServiceProvider), fakeGoogleAuth),
          isTrue,
        );

        // Verify overridden token storage behaves in-memory without platform channels.
        await container
            .read(tokenStorageProvider)
            .saveTokens(
              const StoredAuthTokens(
                accessToken: 'access-1',
                refreshToken: 'refresh-1',
                sessionId: 'session-1',
              ),
            );
        final loaded = await container.read(tokenStorageProvider).readTokens();
        expect(loaded?.sessionId, 'session-1');

        // Verify overridden apiClient can be injected directly.
        final customClient = ApiClient(config: overrideConfig);
        final container2 = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(customClient)],
        );
        addTearDown(container2.dispose);
        expect(
          identical(container2.read(apiClientProvider), customClient),
          isTrue,
        );
      },
    );
  });
}
