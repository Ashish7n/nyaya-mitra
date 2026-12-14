import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/app.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/language/language_controller.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/screens/account_profile_screen.dart';
import 'package:nyaya_mitra/features/account/screens/change_password_screen.dart';
import 'package:nyaya_mitra/features/account/screens/delete_account_screen.dart';
import 'package:nyaya_mitra/features/account/screens/email_login_screen.dart';
import 'package:nyaya_mitra/features/account/screens/email_verification_screen.dart';
import 'package:nyaya_mitra/features/account/screens/forgot_password_screen.dart';
import 'package:nyaya_mitra/features/account/screens/register_screen.dart';
import 'package:nyaya_mitra/features/account/screens/reset_password_screen.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/auth_link_service.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopGoogleAuth implements GoogleAuthService {
  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async {
    throw const GoogleSignInCancelledException();
  }

  @override
  Future<void> signOut() async {}
}

class _FakeAuthLinkService extends AuthLinkService {
  final AuthLinkAction? initial;
  final StreamController<AuthLinkAction> _stream =
      StreamController<AuthLinkAction>.broadcast();

  _FakeAuthLinkService({this.initial});

  @override
  Future<AuthLinkAction?> getInitialAction() async => initial;

  @override
  Stream<AuthLinkAction> watchIncomingActions() => _stream.stream;

  void emit(AuthLinkAction action) => _stream.add(action);

  Future<void> close() => _stream.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testConfig = AppConfig.development(
    overrideBaseUrl: 'https://staging-api.nyayamitra.example',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{'nyaya_mitra_welcome_completed': true});
  });

  group('Email/Password Authentication UI Widget Tests', () {
    testWidgets(
      'Registration validates inputs, toggles password visibility, navigates to Verification, resends with cooldown, and signs in while keeping local data',
      (tester) async {
        final themeController = ThemeController();
        final languageController = LanguageController();
        final bookmarkController = BookmarkController();
        final historyController = HistoryController();
        await Future.wait([
          themeController.initialize(),
          languageController.initialize(),
          bookmarkController.initialize(),
          historyController.initialize(),
        ]);

        await bookmarkController.addBookmark(
          BookmarkedSection(
            sectionNumber: 103,
            headingEn: 'Punishment for murder.',
            headingTe: null,
            actCode: 'bns',
            bookmarkedAt: DateTime(2026, 12, 1),
          ),
        );
        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 103,
            chapterNumber: 6,
            headingEn: 'Punishment for murder.',
            headingTe: null,
            actCode: 'bns',
            lastViewedAt: DateTime(2026, 12, 1),
          ),
        );

        var resendCalls = 0;
        var verified = false;

        final mockClient = MockClient((req) async {
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};
          if (req.url.path == '/api/v1/auth/register') {
            return http.Response(
              jsonEncode({
                'status': 'accepted',
                'message': 'Verification link sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/resend-verification') {
            resendCalls += 1;
            return http.Response(
              jsonEncode({
                'status': 'accepted',
                'message': 'New verification link sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/verify-email') {
            verified = true;
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Email verified.'}),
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
            if (body['password'] != 'correct horse battery staple') {
              return http.Response(
                jsonEncode({'detail': 'Invalid email or password.'}),
                401,
              );
            }
            return http.Response(
              jsonEncode({
                'access_token': 'acc-email-1',
                'refresh_token': 'ref-email-1',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-email-1',
                'is_new_account': false,
                'user': {
                  'public_user_id': 'NM000305',
                  'display_name': 'Sita Devi',
                  'email': 'sita@example.com',
                  'email_verified': true,
                  'preferred_language': 'en',
                  'account_status': 'active',
                  'is_testing_account': true,
                  'role': 'user',
                  'has_password': true,
                  'has_google': false,
                  'created_at': '2026-12-12T10:00:00Z',
                },
              }),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path == '/api/v1/users/me') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Deleted',
                'retired_public_user_id': 'NM000305',
                'deleted_at': '2026-12-12T12:00:00Z',
              }),
              200,
            );
          }
          return http.Response('{"detail":"Not found"}', 404);
        });

        final secureStore = InMemorySecureKeyValueStore();
        final accountController = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _NoopGoogleAuth(),
          tokenStorage: TokenStorage(store: secureStore),
        );
        await accountController.initialize();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: SettingsScreen(
              themeController: themeController,
              languageController: languageController,
              accountController: accountController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open Profile (guest), then tap Create account -> RegisterScreen
        final guestProfileTile = find.byKey(
          const Key('settings_account_profile_tile'),
        );
        await tester.ensureVisible(guestProfileTile);
        await tester.tap(guestProfileTile);
        await tester.pumpAndSettle();
        final regNavBtn = find.byKey(const Key('settings_register_button'));
        await tester.ensureVisible(regNavBtn);
        await tester.tap(regNavBtn);
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);

        // Toggle password visibility & check invalid form catches short password
        await tester.enterText(
          find.byKey(const Key('register_display_name_input')),
          'Sita Devi',
        );
        await tester.enterText(
          find.byKey(const Key('register_email_input')),
          'sita@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('register_password_input')),
          'short',
        );
        await tester.tap(
          find.byKey(const Key('register_password_visibility_toggle')),
        );
        await tester.pump();
        final pwField = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(const Key('register_password_input')),
            matching: find.byType(EditableText),
          ),
        );
        expect(pwField.obscureText, isFalse);

        final submitRegBtn = find.byKey(const Key('register_submit_button'));
        await tester.ensureVisible(submitRegBtn);
        await tester.tap(submitRegBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('Password must be at least 12 characters long.'),
          findsOneWidget,
        );

        // Enter >=12 lowercase passphrase without special symbols (must pass!)
        await tester.enterText(
          find.byKey(const Key('register_password_input')),
          'correct horse battery staple',
        );
        await tester.enterText(
          find.byKey(const Key('register_confirm_password_input')),
          'correct horse battery staple',
        );
        await tester.ensureVisible(submitRegBtn);
        await tester.tap(submitRegBtn);
        await tester.pumpAndSettle();

        // Navigated to EmailVerificationScreen showing registered email & cooldown
        expect(find.byType(EmailVerificationScreen), findsOneWidget);
        expect(find.text('sita@example.com'), findsOneWidget);
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(const Key('verification_resend_button')),
              )
              .onPressed,
          isNull, // 60s cooldown active immediately after registration
        );
        expect(resendCalls, 0);

        // Verify via token field -> Back to Sign In
        await tester.enterText(
          find.byKey(const Key('verify_token_input')),
          'verify-token-abcdef123456',
        );
        final verifyBtn = find.byKey(const Key('verify_token_submit_button'));
        await tester.ensureVisible(verifyBtn);
        await tester.tap(verifyBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('verification_success_banner')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('verification_back_to_login_button')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(EmailLoginScreen), findsOneWidget);

        // Login failure displays generic server error without leaking tokens
        await tester.enterText(
          find.byKey(const Key('login_email_input')),
          'sita@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_input')),
          'wrong passphrase',
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Invalid email or password.'), findsOneWidget);
        expect(accountController.isGuest, isTrue);

        // Valid login -> Registered Settings card, tokens ONLY in TokenStorage
        await tester.enterText(
          find.byKey(const Key('login_password_input')),
          'correct horse battery staple',
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();

        expect(accountController.isRegistered, isTrue);
        expect(find.text('NM000305'), findsOneWidget);
        expect(
          secureStore.debugSnapshot['nyaya_mitra_auth_access_token'],
          'acc-email-1',
        );
        expect(bookmarkController.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(historyController.count, 1);
      },
    );

    testWidgets(
      'Deep link verify-email and forgot/reset password screens work and handle expired tokens safely',
      (tester) async {
        final linkService = _FakeAuthLinkService(
          initial: const AuthLinkAction(
            type: AuthLinkActionType.verifyEmail,
            token: 'expired-verify-token-012345',
          ),
        );
        addTearDown(linkService.close);

        final themeController = ThemeController();
        final languageController = LanguageController();
        final bookmarkController = BookmarkController();
        final historyController = HistoryController();
        await Future.wait([
          themeController.initialize(),
          languageController.initialize(),
          bookmarkController.initialize(),
          historyController.initialize(),
        ]);

        var resetSucceeded = false;
        final mockClient = MockClient((req) async {
          if (req.url.path == '/api/v1/auth/verify-email') {
            return http.Response(
              jsonEncode({
                'detail':
                    'Verification link is invalid, expired, or has already been used.',
              }),
              400,
            );
          }
          if (req.url.path == '/api/v1/auth/forgot-password') {
            return http.Response(
              jsonEncode({
                'status': 'accepted',
                'message':
                    'If an eligible account matches that address, a reset link has been sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/reset-password') {
            resetSucceeded = true;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Password has been reset.',
              }),
              200,
            );
          }
          return http.Response('{"detail":"Not found"}', 404);
        });

        final accountController = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _NoopGoogleAuth(),
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
        );
        await accountController.initialize();

        await tester.pumpWidget(
          NyayaMitraApp(
            themeController: themeController,
            languageController: languageController,
            accountController: accountController,
            sectionRepository: SectionRepository(
              offlineDataSource: OfflineLegalDataSource(),
            ),
            bookmarkController: bookmarkController,
            historyController: historyController,
            authLinkService: linkService,
          ),
        );
        await tester.pumpAndSettle();

        // Auto-opened EmailVerificationScreen shows expired/already-used UI clearly
        expect(find.byType(EmailVerificationScreen), findsOneWidget);
        expect(
          find.byKey(const Key('verification_error_banner')),
          findsOneWidget,
        );

        // Emit reset-password deep link -> opens ResetPasswordScreen prefilled with token
        linkService.emit(
          const AuthLinkAction(
            type: AuthLinkActionType.resetPassword,
            token: 'valid-reset-token-12345678',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ResetPasswordScreen), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('reset_new_password_input')),
          'new passphrase twelve chars',
        );
        await tester.enterText(
          find.byKey(const Key('reset_confirm_password_input')),
          'new passphrase twelve chars',
        );
        await tester.tap(find.byKey(const Key('reset_password_submit_button')));
        await tester.pumpAndSettle();

        expect(resetSucceeded, isTrue);
        expect(
          find.byKey(const Key('reset_password_success_banner')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('reset_to_login_button')), findsOneWidget);
      },
    );

    testWidgets(
      'ForgotPasswordScreen and 320px narrow viewports render without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final mockClient = MockClient(
          (req) async => http.Response(
            jsonEncode({
              'status': 'accepted',
              'message':
                  'If an eligible email/password account matches that address, a password reset link has been sent.',
            }),
            202,
          ),
        );
        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _NoopGoogleAuth(),
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: ForgotPasswordScreen(accountController: controller),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('forgot_password_email_input')),
          'user@example.com',
        );
        await tester.tap(
          find.byKey(const Key('forgot_password_submit_button')),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('forgot_password_success_banner')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Registered email/password user can change password on Profile and delete account with password reauthentication',
      (tester) async {
        var changePasswordCalled = false;
        var deletedWithPassword = false;
        final mockClient = MockClient((req) async {
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};
          if (req.url.path == '/api/v1/auth/login') {
            return http.Response(
              jsonEncode({
                'access_token': 'acc-pw-1',
                'refresh_token': 'ref-pw-1',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-pw-1',
                'is_new_account': false,
                'user': {
                  'public_user_id': 'NM000333',
                  'display_name': 'Kiran Rao',
                  'email': 'kiran@example.com',
                  'email_verified': true,
                  'preferred_language': 'en',
                  'account_status': 'active',
                  'is_testing_account': true,
                  'role': 'user',
                  'has_password': true,
                  'has_google': false,
                  'created_at': '2026-12-12T10:00:00Z',
                },
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/users/me' && req.method == 'GET') {
            return http.Response(
              jsonEncode({
                'public_user_id': 'NM000333',
                'display_name': 'Kiran Rao',
                'email': 'kiran@example.com',
                'email_verified': true,
                'preferred_language': 'en',
                'account_status': 'active',
                'is_testing_account': true,
                'role': 'user',
                'has_password': true,
                'has_google': false,
                'created_at': '2026-12-12T10:00:00Z',
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/change-password') {
            changePasswordCalled = true;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Password changed successfully.',
                'revoked_sessions': 0,
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/users/me' && req.method == 'DELETE') {
            if (body['password'] == 'new password 2222') {
              deletedWithPassword = true;
              return http.Response(
                jsonEncode({
                  'status': 'success',
                  'message': 'Deleted.',
                  'retired_public_user_id': 'NM000333',
                  'deleted_at': '2026-12-12T12:30:00Z',
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode({'detail': 'Current password verification failed.'}),
              401,
            );
          }
          return http.Response('{"detail":"Not found"}', 404);
        });

        final controller = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _NoopGoogleAuth(),
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
        );
        await controller.initialize();
        expect(
          await controller.loginWithEmail(
            email: 'kiran@example.com',
            password: 'old password 1111',
          ),
          isTrue,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AccountProfileScreen(accountController: controller),
          ),
        );
        await tester.pumpAndSettle();

        final chgBtn = find.byKey(const Key('profile_change_password_button'));
        await tester.ensureVisible(chgBtn);
        await tester.tap(chgBtn);
        await tester.pumpAndSettle();
        expect(find.byType(ChangePasswordScreen), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('change_current_password_input')),
          'old password 1111',
        );
        await tester.enterText(
          find.byKey(const Key('change_new_password_input')),
          'new password 2222',
        );
        await tester.enterText(
          find.byKey(const Key('change_confirm_password_input')),
          'new password 2222',
        );
        await tester.tap(
          find.byKey(const Key('change_password_submit_button')),
        );
        await tester.pumpAndSettle();
        expect(changePasswordCalled, isTrue);

        // Now verify password-based DeleteAccountScreen
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: DeleteAccountScreen(accountController: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('delete_account_password_input')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('delete_account_confirmation_input')),
          'DELETE MY ACCOUNT',
        );
        await tester.enterText(
          find.byKey(const Key('delete_account_password_input')),
          'new password 2222',
        );
        await tester.pumpAndSettle();
        final delBtn = find.byKey(const Key('delete_account_submit_button'));
        await tester.ensureVisible(delBtn);
        await tester.tap(delBtn);
        await tester.pumpAndSettle();

        expect(deletedWithPassword, isTrue);
        expect(controller.state, AccountAuthState.guest);
      },
    );
  });
}
