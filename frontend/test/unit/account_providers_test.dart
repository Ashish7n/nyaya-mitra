import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/network/api_exceptions.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/providers/language_provider.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/models/account_models.dart';
import 'package:nyaya_mitra/features/account/providers/account_provider.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthService implements GoogleAuthService {
  int signOutCalls = 0;

  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async => 'fake-google-id-token';

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}

class _FakeAccountRepository extends AccountRepository {
  int refreshCalls = 0;
  bool failProfileWithNetwork = false;
  Completer<AuthSessionResult>? refreshCompleter;
  String? updatedLanguage;

  _FakeAccountRepository() : super.offline();

  @override
  bool get isBackendConfigured => true;

  AccountProfile _profile({String preferredLanguage = 'en'}) => AccountProfile(
    publicUserId: 'NM000101',
    displayName: 'Test User',
    email: 'test@example.com',
    emailVerified: true,
    preferredLanguage: preferredLanguage,
    accountStatus: 'active',
    isTestingAccount: false,
    role: 'user',
    hasGoogle: true,
    createdAt: DateTime(2026, 12, 1),
  );

  @override
  Future<AccountProfile> getMyProfile({required String accessToken}) async {
    if (failProfileWithNetwork) {
      throw const NetworkException('Render cold start timeout');
    }
    return _profile(preferredLanguage: updatedLanguage ?? 'en');
  }

  @override
  Future<AccountProfile> updateMyProfile({
    required String accessToken,
    String? displayName,
    String? preferredLanguage,
  }) async {
    updatedLanguage = preferredLanguage ?? updatedLanguage ?? 'en';
    return _profile(preferredLanguage: updatedLanguage!);
  }

  @override
  Future<AccountMessageResult> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) async {
    return const AccountMessageResult(
      message: 'Verification code sent.',
      status: 'pending_verification',
    );
  }

  @override
  Future<AuthSessionResult> refreshSession({
    required String refreshToken,
    String? deviceInfo,
  }) async {
    refreshCalls++;
    if (refreshCompleter != null) {
      return refreshCompleter!.future;
    }
    return AuthSessionResult(
      tokens: const StoredAuthTokens(
        accessToken: 'rotated-access',
        refreshToken: 'rotated-refresh',
        sessionId: 'sess-2',
      ),
      tokenType: 'bearer',
      expiresIn: 900,
      user: _profile(),
      isNewAccount: false,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('accountControllerProvider DI & timeout', () {
    test('preserves 60-second timeout for account API configuration', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(accountAppConfigProvider).timeout,
        const Duration(seconds: 60),
      );
      expect(
        container.read(accountApiClientProvider).config.timeout,
        const Duration(seconds: 60),
      );
      expect(
        container.read(accountControllerProvider),
        isA<AccountController>(),
      );
    });

    test(
      'injects overridden repository, token storage, and google auth service',
      () async {
        final repo = _FakeAccountRepository();
        final tokenStorage = TokenStorage(store: InMemorySecureKeyValueStore());
        final googleAuth = _FakeGoogleAuthService();

        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'access-1',
            refreshToken: 'refresh-1',
            sessionId: 'sess-1',
          ),
        );

        final container = ProviderContainer(
          overrides: [
            accountRepositoryProvider.overrideWithValue(repo),
            tokenStorageProvider.overrideWithValue(tokenStorage),
            googleAuthServiceProvider.overrideWithValue(googleAuth),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(accountControllerProvider);
        await controller.initialize();
        expect(controller.isRegistered, isTrue);
        expect(controller.profile?.publicUserId, 'NM000101');

        await controller.logout();
        expect(googleAuth.signOutCalls, 1);
        expect(await tokenStorage.readTokens(), isNull);
      },
    );
  });

  group('accountControllerProvider behavior', () {
    test(
      'syncs preferred language to languageProvider on updateProfile',
      () async {
        final repo = _FakeAccountRepository();
        final tokenStorage = TokenStorage(store: InMemorySecureKeyValueStore());
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'access-1',
            refreshToken: 'refresh-1',
            sessionId: 'sess-1',
          ),
        );

        final container = ProviderContainer(
          overrides: [
            accountRepositoryProvider.overrideWithValue(repo),
            tokenStorageProvider.overrideWithValue(tokenStorage),
            googleAuthServiceProvider.overrideWithValue(
              _FakeGoogleAuthService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(accountControllerProvider);
        await controller.initialize();
        expect(container.read(languageProvider), LanguageNotifier.english);

        final ok = await controller.updateProfile(preferredLanguage: 'te');
        expect(ok, isTrue);
        expect(container.read(languageProvider), LanguageNotifier.telugu);
      },
    );

    test('retains stored tokens and stays Guest on network failure', () async {
      final repo = _FakeAccountRepository()..failProfileWithNetwork = true;
      final tokenStorage = TokenStorage(store: InMemorySecureKeyValueStore());
      await tokenStorage.saveTokens(
        const StoredAuthTokens(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          sessionId: 'sess-1',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          accountRepositoryProvider.overrideWithValue(repo),
          tokenStorageProvider.overrideWithValue(tokenStorage),
          googleAuthServiceProvider.overrideWithValue(_FakeGoogleAuthService()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(accountControllerProvider);
      await controller.initialize();

      expect(controller.isGuest, isTrue);
      expect(controller.hasUnverifiedStoredSession, isTrue);
      // Tokens must remain untouched for later retry when Render wakes up.
      expect((await tokenStorage.readTokens())?.sessionId, 'sess-1');
    });

    test('tracks OTP resend cooldown and expiry window via provider', () async {
      final repo = _FakeAccountRepository();
      final container = ProviderContainer(
        overrides: [
          accountRepositoryProvider.overrideWithValue(repo),
          tokenStorageProvider.overrideWithValue(
            TokenStorage(store: InMemorySecureKeyValueStore()),
          ),
          googleAuthServiceProvider.overrideWithValue(_FakeGoogleAuthService()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(accountControllerProvider);
      final ok = await controller.registerWithEmail(
        displayName: 'Test User',
        email: 'otp@example.com',
        password: 'StrongPassword#123',
      );
      expect(ok, isTrue);
      expect(
        controller.isResendOnCooldownFor(
          OtpPurpose.emailVerification,
          'otp@example.com',
        ),
        isTrue,
      );
      expect(
        controller.otpRemainingSecondsFor(
          OtpPurpose.emailVerification,
          'otp@example.com',
        ),
        greaterThan(200),
      );

      // Resending while on cooldown is blocked locally.
      final resent = await controller.resendVerificationEmail(
        email: 'otp@example.com',
      );
      expect(resent, isFalse);
      expect(controller.errorMessage, contains('Please wait'));
    });

    test(
      'shares one single-flight refresh operation for concurrent callers',
      () async {
        final completer = Completer<AuthSessionResult>();
        final repo = _FakeAccountRepository()..refreshCompleter = completer;
        final tokenStorage = TokenStorage(store: InMemorySecureKeyValueStore());
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'expired-access',
            refreshToken: 'refresh-1',
            sessionId: 'sess-1',
          ),
        );

        final container = ProviderContainer(
          overrides: [
            accountRepositoryProvider.overrideWithValue(repo),
            tokenStorageProvider.overrideWithValue(tokenStorage),
            googleAuthServiceProvider.overrideWithValue(
              _FakeGoogleAuthService(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(accountControllerProvider);
        final f1 = controller.refreshSessionSingleFlight();
        final f2 = controller.refreshSessionSingleFlight();
        final f3 = controller.refreshSessionSingleFlight();

        completer.complete(
          AuthSessionResult(
            tokens: const StoredAuthTokens(
              accessToken: 'rotated-access',
              refreshToken: 'rotated-refresh',
              sessionId: 'sess-2',
            ),
            tokenType: 'bearer',
            expiresIn: 900,
            user: AccountProfile(
              publicUserId: 'NM000101',
              displayName: 'Test User',
              email: 'test@example.com',
              emailVerified: true,
              preferredLanguage: 'en',
              accountStatus: 'active',
              isTestingAccount: false,
              role: 'user',
              hasGoogle: true,
              createdAt: DateTime(2026, 12, 1),
            ),
            isNewAccount: false,
          ),
        );

        final results = await Future.wait([f1, f2, f3]);
        expect(repo.refreshCalls, 1);
        expect(results.every((r) => r?.sessionId == 'sess-2'), isTrue);
        expect((await tokenStorage.readTokens())?.sessionId, 'sess-2');
      },
    );
  });
}
