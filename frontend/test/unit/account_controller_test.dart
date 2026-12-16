import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/auth_validation.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthService implements GoogleAuthService {
  String nextToken;
  bool shouldCancel = false;
  GoogleSignInAuthException? nextError;
  int authCalls = 0;
  int signOutCalls = 0;
  bool lastForceSelection = false;

  _FakeGoogleAuthService({this.nextToken = 'header.payload.validgoogle'});

  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async {
    authCalls += 1;
    lastForceSelection = forceAccountSelection;
    if (shouldCancel) {
      throw const GoogleSignInCancelledException();
    }
    if (nextError != null) {
      throw nextError!;
    }
    return nextToken;
  }

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
  }
}

Map<String, dynamic> _userJson({
  String nmId = 'NM000300',
  String name = 'Asha Rao',
  String email = 'asha@example.com',
  String lang = 'en',
  String status = 'active',
}) => <String, dynamic>{
  'public_user_id': nmId,
  'display_name': name,
  'email': email,
  'email_verified': true,
  'preferred_language': lang,
  'account_status': status,
  'is_testing_account': true,
  'role': 'user',
  'created_at': '2026-12-12T10:00:00Z',
  'last_login_at': '2026-12-12T10:05:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testConfig = AppConfig.development(
    overrideBaseUrl: 'https://staging-api.nyayamitra.example',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('AccountController & Token Security Unit Tests', () {
    test(
      'AppConfig includes Web OAuth Server Client ID without client secrets',
      () {
        expect(
          AppConfig.googleServerClientId,
          '912467874318-pjs6rohq6c3t08u8hajke4a9v3lgj42g.apps.googleusercontent.com',
        );
      },
    );

    test(
      'Guest startup is immediate without backend and keeps Telugu & offline laws open',
      () async {
        final secureStore = InMemorySecureKeyValueStore();
        final tokenStorage = TokenStorage(store: secureStore);
        final offlineRepo =
            AccountRepository(); // null client when no API_BASE_URL
        final googleAuth = _FakeGoogleAuthService();

        final controller = AccountController(
          repository: offlineRepo,
          googleAuthService: googleAuth,
          tokenStorage: tokenStorage,
        );
        await controller.initialize();

        expect(controller.isInitialized, isTrue);
        expect(controller.state, AccountAuthState.guest);
        expect(controller.isGuest, isTrue);
        expect(controller.profile, isNull);
        expect(googleAuth.authCalls, 0);

        // Telugu remains accessible to guests offline without sign-in
        final legalRepo = SectionRepository(
          offlineDataSource: OfflineLegalDataSource(),
        );
        final te103 = await legalRepo.getSectionByLanguage(103, 'te');
        expect(te103.language, 'te');
        expect(te103.heading.trim(), isNotEmpty);
        expect(te103.text.trim(), isNotEmpty);

        // Attempting sign-in without a configured backend fails cleanly without fake login
        final signInOk = await controller.signInWithGoogle();
        expect(signInOk, isFalse);
        expect(controller.state, AccountAuthState.guest);
        expect(controller.errorMessage, isNotNull);
      },
    );

    test(
      'Google Sign-In persists tokens only in TokenStorage and handles cancellation/invalid tokens/suspension',
      () async {
        final secureStore = InMemorySecureKeyValueStore();
        final tokenStorage = TokenStorage(store: secureStore);
        final googleAuth = _FakeGoogleAuthService();

        final requests = <String>[];
        final mockClient = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}');
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};
          if (req.url.path == '/api/v1/auth/google') {
            final tok = body['id_token'];
            if (tok == 'bad.token.sig') {
              return http.Response(
                jsonEncode({'detail': 'Google ID token verification failed.'}),
                401,
              );
            }
            if (tok == 'susp.token.sig') {
              return http.Response(
                jsonEncode({'detail': 'This account has been suspended.'}),
                403,
              );
            }
            return http.Response(
              jsonEncode({
                'access_token': 'acc-token-1',
                'refresh_token': 'ref-token-1',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-uuid-1',
                'is_new_account': true,
                'user': _userJson(),
              }),
              200,
            );
          }
          return http.Response('{"detail":"Not found"}', 404);
        });

        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: googleAuth,
          tokenStorage: tokenStorage,
        );
        await controller.initialize();

        // 1. Cancellation keeps Guest cleanly with no error banner
        googleAuth.shouldCancel = true;
        expect(await controller.signInWithGoogle(), isFalse);
        expect(controller.state, AccountAuthState.guest);
        expect(controller.errorMessage, isNull);
        expect(secureStore.debugSnapshot, isEmpty);

        // 2. Invalid backend token rejected safely
        googleAuth.shouldCancel = false;
        googleAuth.nextToken = 'bad.token.sig';
        expect(await controller.signInWithGoogle(), isFalse);
        expect(controller.state, AccountAuthState.guest);
        expect(controller.errorMessage, contains('verification failed'));
        expect(secureStore.debugSnapshot, isEmpty);

        // 3. Suspended account blocked safely
        googleAuth.nextToken = 'susp.token.sig';
        expect(await controller.signInWithGoogle(), isFalse);
        expect(controller.state, AccountAuthState.guest);
        expect(controller.errorMessage, contains('suspended'));

        // 4. Valid Google Sign-In creates/restores registered session
        googleAuth.nextToken = 'valid.google.idtoken';
        expect(await controller.signInWithGoogle(), isTrue);
        expect(controller.state, AccountAuthState.registered);
        expect(controller.isRegistered, isTrue);
        expect(controller.profile?.publicUserId, 'NM000300');

        // Tokens live ONLY in secure storage, NEVER SharedPreferences
        expect(secureStore.debugSnapshot, {
          TokenStorage.accessTokenKey: 'acc-token-1',
          TokenStorage.refreshTokenKey: 'ref-token-1',
          TokenStorage.sessionIdKey: 'sess-uuid-1',
        });
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getKeys(), isEmpty);
        expect(
          requests.any((r) => r.contains('bookmark') || r.contains('history')),
          isFalse,
        );
      },
    );

    test(
      'Session restore and single-flight refresh handle rotation, concurrent 401s, reuse rejection, and offline fallback',
      () async {
        final secureStore = InMemorySecureKeyValueStore();
        final tokenStorage = TokenStorage(store: secureStore);
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'expired-acc-1',
            refreshToken: 'ref-1',
            sessionId: 'sess-1',
          ),
        );

        var refreshCalls = 0;
        var profileCalls = 0;
        var simulateReuseRevoked = false;
        var simulateOffline = false;

        final mockClient = MockClient((req) async {
          if (simulateOffline) {
            throw const SocketException('Network down');
          }
          if (req.url.path == '/api/v1/users/me') {
            profileCalls += 1;
            final authHeader = req.headers['Authorization'];
            if (authHeader == 'Bearer fresh-acc-2') {
              return http.Response(
                jsonEncode(_userJson(name: 'Restored User')),
                200,
              );
            }
            return http.Response('{"detail": "Expired token"}', 401);
          }
          if (req.url.path == '/api/v1/auth/refresh') {
            refreshCalls += 1;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            if (simulateReuseRevoked) {
              return http.Response(
                jsonEncode({'detail': 'Refresh token reuse detected.'}),
                401,
              );
            }
            return http.Response(
              jsonEncode({
                'access_token': 'fresh-acc-2',
                'refresh_token': 'ref-2',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-2',
                'is_new_account': false,
                'user': _userJson(name: 'Restored User'),
              }),
              200,
            );
          }
          return http.Response('{"detail":"Unexpected"}', 404);
        });

        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _FakeGoogleAuthService(),
          tokenStorage: tokenStorage,
        );

        await controller.initialize();
        expect(controller.state, AccountAuthState.registered);
        expect(controller.profile?.displayName, 'Restored User');
        expect(refreshCalls, 1);
        expect(
          secureStore.debugSnapshot[TokenStorage.refreshTokenKey],
          'ref-2',
        );

        // Concurrent 401 triggers ONLY ONE refresh call (single-flight protection)
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'stale-acc-temp',
            refreshToken: 'ref-2',
            sessionId: 'sess-2',
          ),
        );
        refreshCalls = 0;
        profileCalls = 0;
        final results = await Future.wait([
          controller.refreshProfile(),
          controller.refreshProfile(),
        ]);
        expect(results, [true, true]);
        expect(refreshCalls, 1);
        expect(profileCalls, 4);

        // Simulated revoked/reused refresh clears tokens and sets sessionExpired
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'stale-acc-again',
            refreshToken: 'reused-ref',
            sessionId: 'sess-2',
          ),
        );
        simulateReuseRevoked = true;
        expect(await controller.refreshProfile(), isFalse);
        expect(controller.state, AccountAuthState.sessionExpired);
        expect(secureStore.debugSnapshot, isEmpty);

        // Offline cold restore preserves stored tokens without blocking guest usage
        simulateOffline = true;
        await tokenStorage.saveTokens(
          const StoredAuthTokens(
            accessToken: 'acc-offline',
            refreshToken: 'ref-offline',
            sessionId: 'sess-offline',
          ),
        );
        final offlineCtrl = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _FakeGoogleAuthService(),
          tokenStorage: tokenStorage,
        );
        await offlineCtrl.initialize();
        expect(offlineCtrl.state, AccountAuthState.guest);
        expect(offlineCtrl.hasUnverifiedStoredSession, isTrue);
        expect(
          secureStore.debugSnapshot[TokenStorage.refreshTokenKey],
          'ref-offline',
        );
      },
    );

    test(
      'Profile edit, session revocation, logout, logout-all, account switch, and deletion preserve local bookmarks and history',
      () async {
        final storageService = LocalStorageService();
        final bookmarks = BookmarkController(storageService: storageService);
        final history = HistoryController(storageService: storageService);
        await bookmarks.initialize();
        await history.initialize();

        // Save device-local bookmark & history BEFORE sign-in as Guest
        await bookmarks.addBookmark(
          BookmarkedSection(
            sectionNumber: 103,
            headingEn: 'Punishment for murder.',
            headingTe: 'హత్యకు శిక్ష.',
            actCode: 'bns',
            bookmarkedAt: DateTime(2026, 12, 1),
          ),
        );
        await history.recordVisit(
          HistoryItem(
            sectionNumber: 35,
            chapterNumber: 5,
            headingEn: 'When police may arrest without warrant.',
            headingTe: null,
            actCode: 'bnss',
            lastViewedAt: DateTime(2026, 12, 2),
          ),
        );

        final secureStore = InMemorySecureKeyValueStore();
        final tokenStorage = TokenStorage(store: secureStore);
        final googleAuth = _FakeGoogleAuthService(nextToken: 'tok.accA.sig');
        String? syncedLang;

        final apiRequests = <String>[];
        var activeDisplayName = 'Asha Rao';
        var activeLang = 'en';
        final serverSessions = <Map<String, dynamic>>[
          {
            'session_id': 'sess-A',
            'device_info': 'Pixel 8 Android',
            'created_at': '2026-12-12T08:00:00Z',
            'last_used_at': '2026-12-12T09:00:00Z',
            'expires_at': '2027-01-11T08:00:00Z',
            'is_current': true,
          },
          {
            'session_id': 'sess-B',
            'device_info': 'Chrome Desktop',
            'created_at': '2026-12-11T08:00:00Z',
            'last_used_at': '2026-12-11T09:00:00Z',
            'expires_at': '2027-01-10T08:00:00Z',
            'is_current': false,
          },
        ];

        final mockClient = MockClient((req) async {
          apiRequests.add('${req.method} ${req.url.path}');
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};

          if (req.url.path == '/api/v1/auth/google') {
            final isB = body['id_token'] == 'tok.accB.sig';
            return http.Response(
              jsonEncode({
                'access_token': isB ? 'acc-B' : 'acc-A',
                'refresh_token': isB ? 'ref-B' : 'ref-A',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': isB ? 'sess-B2' : 'sess-A',
                'is_new_account': false,
                'user': _userJson(
                  nmId: isB ? 'NM000301' : 'NM000300',
                  name: isB ? 'Vikram Dev' : activeDisplayName,
                  email: isB ? 'vikram@example.com' : 'asha@example.com',
                  lang: activeLang,
                ),
              }),
              200,
            );
          }
          if (req.method == 'PATCH' && req.url.path == '/api/v1/users/me') {
            expect(body.containsKey('email'), isFalse);
            activeDisplayName =
                body['display_name']?.toString() ?? activeDisplayName;
            activeLang = body['preferred_language']?.toString() ?? activeLang;
            return http.Response(
              jsonEncode(_userJson(name: activeDisplayName, lang: activeLang)),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path == '/api/v1/users/me/sessions') {
            return http.Response(jsonEncode({'sessions': serverSessions}), 200);
          }
          if (req.method == 'DELETE' &&
              req.url.path == '/api/v1/users/me/sessions/sess-B') {
            serverSessions.removeWhere((s) => s['session_id'] == 'sess-B');
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Session revoked.'}),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/logout') {
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Signed out.'}),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/logout-all') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'All revoked.',
                'revoked_sessions': 2,
              }),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path == '/api/v1/users/me') {
            expect(body['confirmation'], 'DELETE MY ACCOUNT');
            expect(body['google_id_token'], 'tok.reauth.sig');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Deleted',
                'retired_public_user_id': 'NM000301',
                'deleted_at': '2026-12-12T12:00:00Z',
              }),
              200,
            );
          }
          return http.Response('{"detail": "Unexpected endpoint"}', 404);
        });

        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: googleAuth,
          tokenStorage: tokenStorage,
          onLanguageSynced: (l) => syncedLang = l,
        );
        await controller.initialize();

        // Sign in as account A (NM000300)
        expect(await controller.signInWithGoogle(), isTrue);
        expect(controller.profile?.publicUserId, 'NM000300');
        expect(bookmarks.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(history.count, 1);

        // Edit display name & preferred language (email stays read-only)
        expect(
          await controller.updateProfile(
            displayName: 'Asha Updated',
            preferredLanguage: 'te',
          ),
          isTrue,
        );
        expect(controller.profile?.displayName, 'Asha Updated');
        expect(controller.profile?.email, 'asha@example.com');
        expect(syncedLang, 'te');

        // Load sessions & revoke secondary session
        expect(await controller.loadActiveSessions(), isTrue);
        expect(controller.sessions.length, 2);
        expect(await controller.revokeSession('sess-B'), isTrue);
        expect(controller.sessions.length, 1);

        // Logout-all returns to Guest & preserves local bookmarks/history
        expect(await controller.logoutAllDevices(), isTrue);
        expect(controller.state, AccountAuthState.guest);
        expect(secureStore.debugSnapshot, isEmpty);
        expect(bookmarks.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(history.count, 1);

        // Sign back in then switch account (cancelling switch preserves current account)
        expect(await controller.signInWithGoogle(), isTrue);
        googleAuth.shouldCancel = true;
        expect(await controller.switchAccount(), isFalse);
        expect(controller.isRegistered, isTrue);
        expect(controller.profile?.publicUserId, 'NM000300');

        // Successful account switch -> NM000301, old session logged out, local data intact
        googleAuth.shouldCancel = false;
        googleAuth.nextToken = 'tok.accB.sig';
        expect(await controller.switchAccount(), isTrue);
        expect(googleAuth.lastForceSelection, isTrue);
        expect(controller.profile?.publicUserId, 'NM000301');
        expect(bookmarks.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(history.count, 1);

        // Logout preserves local bookmarks & history
        await controller.logout();
        expect(controller.state, AccountAuthState.guest);
        expect(bookmarks.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(history.count, 1);

        // Re-login & delete account -> wrong confirmation blocked locally; valid confirmation succeeds
        expect(await controller.signInWithGoogle(), isTrue);
        expect(await controller.deleteAccount(confirmation: 'NOPE'), isNull);
        expect(controller.isRegistered, isTrue);

        googleAuth.nextToken = 'tok.reauth.sig';
        final deleted = await controller.deleteAccount(
          confirmation: 'DELETE MY ACCOUNT',
          reason: 'Done testing',
        );
        expect(deleted?.retiredPublicUserId, 'NM000301');
        expect(controller.state, AccountAuthState.guest);
        expect(secureStore.debugSnapshot, isEmpty);

        // Local bookmarks & history still intact and ZERO bookmark/history sync calls ever occurred
        expect(bookmarks.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(history.count, 1);
        expect(
          apiRequests.where(
            (r) => r.contains('bookmark') || r.contains('history'),
          ),
          isEmpty,
        );
      },
    );

    test(
      'Web GIS token flows sign in, switch account, and delete account without calling mobile authenticate',
      () async {
        var activeUser = _userJson(nmId: 'NM000310', name: 'Web User');
        var activeSessionId = 'sess-web-1';
        final logoutHeaders = <String?>[];
        var deleteIdTokenSeen = '';

        final client = MockClient((req) async {
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};
          if (req.url.path == '/api/v1/auth/google') {
            final token = body['id_token'] as String? ?? '';
            if (token == 'web.token.b') {
              activeUser = _userJson(
                nmId: 'NM000311',
                name: 'Web User B',
                email: 'b@example.com',
              );
              activeSessionId = 'sess-web-2';
            }
            return http.Response(
              jsonEncode({
                'access_token': 'acc-$activeSessionId',
                'refresh_token': 'ref-$activeSessionId',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': activeSessionId,
                'is_new_account': false,
                'user': activeUser,
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/logout') {
            logoutHeaders.add(req.headers['authorization']);
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Logged out'}),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path == '/api/v1/users/me') {
            deleteIdTokenSeen = body['google_id_token'] as String? ?? '';
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Deleted',
                'retired_public_user_id': 'NM000311',
                'deleted_at': '2026-12-12T12:10:00Z',
              }),
              200,
            );
          }
          return http.Response('{"detail": "Unexpected route"}', 404);
        });

        final secureStore = InMemorySecureKeyValueStore();
        final tokenStorage = TokenStorage(store: secureStore);
        final googleAuth = _FakeGoogleAuthService();
        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: client, config: testConfig),
          ),
          googleAuthService: googleAuth,
          tokenStorage: tokenStorage,
        );
        await controller.initialize();

        expect(await controller.signInWithWebIdToken('web.token.a'), isTrue);
        expect(controller.profile?.publicUserId, 'NM000310');
        expect(googleAuth.authCalls, 0);

        expect(
          await controller.switchAccountWithWebIdToken('web.token.b'),
          isTrue,
        );
        expect(controller.profile?.publicUserId, 'NM000311');
        expect(logoutHeaders, ['Bearer acc-sess-web-1']);
        expect(googleAuth.authCalls, 0);

        final deleted = await controller.deleteAccountWithWebIdToken(
          idToken: 'web.token.delete',
          confirmation: 'DELETE MY ACCOUNT',
        );
        expect(deleted?.retiredPublicUserId, 'NM000311');
        expect(deleteIdTokenSeen, 'web.token.delete');
        expect(controller.state, AccountAuthState.guest);
        expect(secureStore.debugSnapshot, isEmpty);
        expect(googleAuth.authCalls, 0);
      },
    );

    test(
      'AuthValidation enforces 12+ char passphrases, emails, and 6-digit OTP normalization',
      () {
        expect(AuthValidation.validateNewPassword('short123'), isNotNull);
        expect(
          AuthValidation.validateNewPassword('simple lowercase passphrase'),
          isNull,
        );
        expect(AuthValidation.validateEmail('not-an-email'), isNotNull);
        expect(AuthValidation.validateEmail('  Reader@Example.COM '), isNull);

        expect(AuthValidation.normalizeOtp(' 123 456 '), '123456');
        expect(AuthValidation.normalizeOtp('123-456'), '123456');
        expect(AuthValidation.isValidOtpFormat('123456'), isTrue);
        expect(AuthValidation.isValidOtpFormat('123-456'), isTrue);
        expect(AuthValidation.isValidOtpFormat('12345'), isFalse);
        expect(AuthValidation.isValidOtpFormat('12ab56'), isFalse);
        expect(AuthValidation.validateOtp(''), isNotNull);
        expect(AuthValidation.validateOtp('1234'), isNotNull);
        expect(AuthValidation.validateOtp('098 765'), isNull);
      },
    );

    test(
      'Email OTP registration, cooldown/expiry, reset-OTP -> reset-password, and password deletion preserve local data cleanly',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final storageService = LocalStorageService();
        final bookmarks = BookmarkController(storageService: storageService);
        final history = HistoryController(storageService: storageService);
        await Future.wait([bookmarks.initialize(), history.initialize()]);

        await bookmarks.addBookmark(
          BookmarkedSection(
            sectionNumber: 1,
            headingEn: 'Short title.',
            headingTe: null,
            actCode: 'bns',
            bookmarkedAt: DateTime(2026, 12, 1),
          ),
        );
        await history.recordVisit(
          HistoryItem(
            sectionNumber: 1,
            chapterNumber: 1,
            headingEn: 'Short title.',
            headingTe: null,
            actCode: 'bns',
            lastViewedAt: DateTime(2026, 12, 1),
          ),
        );

        var now = DateTime.utc(2026, 12, 15, 9, 0, 0);
        var verified = false;
        var resendCalls = 0;
        var forgotCalls = 0;
        final requests = <String>[];
        final client = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}');
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};

          if (req.url.path == '/api/v1/auth/register') {
            return http.Response(
              jsonEncode({'status': 'accepted', 'message': 'Sent OTP.'}),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/resend-verification') {
            resendCalls += 1;
            return http.Response(
              jsonEncode({'status': 'accepted', 'message': 'Resent OTP.'}),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/verify-email') {
            expect(body['email'], 'reader@example.com');
            if (body['otp'] != '123456') {
              return http.Response(
                jsonEncode({'detail': 'Invalid or expired verification code.'}),
                400,
              );
            }
            verified = true;
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Verified.'}),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/login') {
            if (!verified) {
              return http.Response(
                jsonEncode({
                  'detail':
                      'Please verify your email address before signing in.',
                }),
                403,
              );
            }
            return http.Response(
              jsonEncode({
                'access_token': 'email-acc-1',
                'refresh_token': 'email-ref-1',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-em-1',
                'is_new_account': false,
                'user': {
                  ..._userJson(
                    nmId: 'NM000320',
                    name: 'Email Reader',
                    email: 'reader@example.com',
                  ),
                  'has_password': true,
                  'has_google': false,
                },
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/forgot-password') {
            forgotCalls += 1;
            return http.Response(
              jsonEncode({'status': 'accepted', 'message': 'Reset OTP sent.'}),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/verify-reset-otp') {
            expect(body['email'], 'reader@example.com');
            if (body['otp'] != '654321') {
              return http.Response(
                jsonEncode({'detail': 'Too many failed attempts.'}),
                400,
              );
            }
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Reset OTP confirmed.',
                'reset_token': 'reset-session-tok-abcdef123456',
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/reset-password') {
            expect(body['reset_token'], 'reset-session-tok-abcdef123456');
            expect(body['new_password'], 'reset new passphrase 123');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Password has been reset.',
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/change-password') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Password changed.',
                'revoked_sessions': 1,
              }),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path == '/api/v1/users/me') {
            expect(body['password'], 'changed new passphrase 2');
            expect(body['confirmation'], 'DELETE MY ACCOUNT');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Deleted.',
                'retired_public_user_id': 'NM000320',
                'deleted_at': '2026-12-12T12:20:00Z',
              }),
              200,
            );
          }
          return http.Response('{"detail": "Unexpected"}', 404);
        });

        final secureStore = InMemorySecureKeyValueStore();
        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: client, config: testConfig),
          ),
          googleAuthService: _FakeGoogleAuthService(),
          tokenStorage: TokenStorage(store: secureStore),
          nowProvider: () => now,
        );
        await controller.initialize();

        expect(
          await controller.registerWithEmail(
            displayName: 'Email Reader',
            email: 'Reader@Example.com',
            password: 'initial passphrase 1234',
          ),
          isTrue,
        );
        expect(controller.isGuest, isTrue);
        expect(controller.isResendOnCooldown, isTrue);
        expect(
          controller.otpRemainingSecondsFor(
            OtpPurpose.emailVerification,
            'reader@example.com',
          ),
          300,
        );

        // Cooldown prevents immediate resend call
        expect(
          await controller.resendVerificationEmail(email: 'reader@example.com'),
          isFalse,
        );
        expect(resendCalls, 0);

        // After 61 seconds, resend works and resets 5-minute validity window
        now = now.add(const Duration(seconds: 61));
        expect(
          await controller.resendVerificationEmail(email: 'reader@example.com'),
          isTrue,
        );
        expect(resendCalls, 1);
        expect(
          controller.otpRemainingSecondsFor(
            OtpPurpose.emailVerification,
            'reader@example.com',
          ),
          300,
        );

        // Unverified login blocked with flag set
        expect(
          await controller.loginWithEmail(
            email: 'reader@example.com',
            password: 'initial passphrase 1234',
          ),
          isFalse,
        );
        expect(controller.lastLoginRequiresVerification, isTrue);

        // Rejects malformed OTP locally, propagates server wrong OTP cleanly
        expect(
          await controller.verifyEmailOtp(
            email: 'reader@example.com',
            otp: '12',
          ),
          isFalse,
        );
        expect(
          await controller.verifyEmailOtp(
            email: 'reader@example.com',
            otp: '000000',
          ),
          isFalse,
        );

        // Verify valid 6-digit OTP (including pasted whitespace/hyphen normalization) then login
        expect(
          await controller.verifyEmailOtp(
            email: 'reader@example.com',
            otp: '123 456',
          ),
          isTrue,
        );
        expect(
          await controller.loginWithEmail(
            email: 'reader@example.com',
            password: 'initial passphrase 1234',
          ),
          isTrue,
        );
        expect(controller.isRegistered, isTrue);
        expect(controller.profile?.hasPassword, isTrue);
        expect(
          secureStore.debugSnapshot[TokenStorage.accessTokenKey],
          'email-acc-1',
        );
        expect(prefs.getString(TokenStorage.accessTokenKey), isNull);

        expect(
          await controller.changePassword(
            currentPassword: 'initial passphrase 1234',
            newPassword: 'changed new passphrase 2',
          ),
          isTrue,
        );

        // Password reset OTP flow: request -> cooldown -> verify-reset-otp -> reset-password (clears local session!)
        expect(
          await controller.requestPasswordReset(email: 'reader@example.com'),
          isTrue,
        );
        expect(forgotCalls, 1);
        expect(
          await controller.requestPasswordReset(email: 'reader@example.com'),
          isFalse,
        );
        expect(forgotCalls, 1);
        expect(
          await controller.verifyResetOtp(
            email: 'reader@example.com',
            otp: '111111',
          ),
          isNull,
        );
        final resetToken = await controller.verifyResetOtp(
          email: 'reader@example.com',
          otp: '654-321',
        );
        expect(resetToken, 'reset-session-tok-abcdef123456');
        expect(
          await controller.resetPassword(
            resetToken: resetToken!,
            newPassword: 'reset new passphrase 123',
            email: 'reader@example.com',
          ),
          isTrue,
        );
        expect(controller.state, AccountAuthState.guest);
        expect(secureStore.debugSnapshot, isEmpty);

        // Re-login and delete account with password
        expect(
          await controller.loginWithEmail(
            email: 'reader@example.com',
            password: 'initial passphrase 1234',
          ),
          isTrue,
        );
        final del = await controller.deleteAccountWithPassword(
          password: 'changed new passphrase 2',
          confirmation: 'DELETE MY ACCOUNT',
        );
        expect(del?.retiredPublicUserId, 'NM000320');
        expect(controller.state, AccountAuthState.guest);
        expect(secureStore.debugSnapshot, isEmpty);
        expect(bookmarks.isBookmarkedForAct(1, 'bns'), isTrue);
        expect(history.count, 1);
      },
    );
  });
}
