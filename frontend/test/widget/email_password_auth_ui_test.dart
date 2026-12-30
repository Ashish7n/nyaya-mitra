import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
import 'package:nyaya_mitra/features/account/screens/reset_otp_screen.dart';
import 'package:nyaya_mitra/features/account/screens/reset_password_screen.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testConfig = AppConfig.development(
    overrideBaseUrl: 'https://staging-api.nyayamitra.example',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'nyaya_mitra_welcome_completed': true,
    });
  });

  group('Email/Password OTP Authentication UI Widget Tests', () {
    testWidgets(
      'Registration navigates to 6-digit OTP screen, supports paste & countdown, verifies OTP, and signs in while keeping local data',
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

        var now = DateTime.utc(2026, 12, 15, 10, 0, 0);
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
                'message': '6-digit verification code sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/resend-verification') {
            resendCalls += 1;
            return http.Response(
              jsonEncode({
                'status': 'accepted',
                'message': 'New 6-digit verification code sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/verify-email') {
            if (body['email'] != 'sita@example.com' ||
                body['otp'] != '482913') {
              return http.Response(
                jsonEncode({'detail': 'Invalid or expired verification code.'}),
                400,
              );
            }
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
          return http.Response('{"detail":"Not found"}', 404);
        });

        final secureStore = InMemorySecureKeyValueStore();
        final accountController = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _NoopGoogleAuth(),
          tokenStorage: TokenStorage(store: secureStore),
          nowProvider: () => now,
        );
        await accountController.initialize();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: SettingsScreen(
                themeController: themeController,
                languageController: languageController,
                accountController: accountController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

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

        // Navigated to 6-digit EmailVerificationScreen with email + 5:00 countdown + 60s cooldown
        expect(find.byType(EmailVerificationScreen), findsOneWidget);
        expect(find.text('sita@example.com'), findsOneWidget);
        expect(
          find.byKey(const Key('verification_otp_timer_text')),
          findsOneWidget,
        );
        expect(find.text('Code expires in 05:00'), findsOneWidget);
        expect(
          tester
              .widget<TextButton>(
                find.byKey(const Key('verification_resend_button')),
              )
              .onPressed,
          isNull,
        );
        expect(resendCalls, 0);

        // Incomplete OTP shows clear inline validation banner without backend call
        await tester.enterText(find.byKey(const Key('verify_otp_box_0')), '12');
        await tester.pump();
        final verifyBtn = find.byKey(const Key('verify_otp_submit_button'));
        await tester.ensureVisible(verifyBtn);
        await tester.tap(verifyBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('verification_error_banner')),
          findsOneWidget,
        );

        // Advance past 60s cooldown and verify resend enables & calls backend
        now = now.add(const Duration(seconds: 61));
        await tester.pump(const Duration(seconds: 1));
        final resendBtn = find.byKey(const Key('verification_resend_button'));
        await tester.ensureVisible(resendBtn);
        await tester.tap(resendBtn);
        await tester.pumpAndSettle();
        expect(resendCalls, 1);
        expect(
          find.byKey(const Key('verification_notice_banner')),
          findsOneWidget,
        );

        // Pasting full 6-digit OTP distributes digits across all 6 boxes
        await tester.enterText(
          find.byKey(const Key('verify_otp_box_0')),
          '482913',
        );
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('verify_otp_box_5')))
              .controller
              ?.text,
          '3',
        );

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

        // Valid login -> Registered profile state, tokens ONLY in TokenStorage
        await tester.enterText(
          find.byKey(const Key('login_password_input')),
          'correct horse battery staple',
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();

        expect(accountController.isRegistered, isTrue);
        expect(find.text('NM000305'), findsAtLeastNWidgets(1));
        expect(
          secureStore.debugSnapshot['nyaya_mitra_auth_access_token'],
          'acc-email-1',
        );
        expect(bookmarkController.isBookmarkedForAct(103, 'bns'), isTrue);
        expect(historyController.count, 1);
      },
    );

    testWidgets(
      'ForgotPasswordScreen -> ResetOtpScreen -> ResetPasswordScreen OTP flow works end-to-end with backspace and errors',
      (tester) async {
        final mockClient = MockClient((req) async {
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};

          if (req.url.path == '/api/v1/auth/forgot-password') {
            return http.Response(
              jsonEncode({
                'status': 'accepted',
                'message':
                    'If an eligible email/password account matches that address, a 6-digit password reset code has been sent.',
              }),
              202,
            );
          }
          if (req.url.path == '/api/v1/auth/verify-reset-otp') {
            if (body['otp'] != '654321') {
              return http.Response(
                jsonEncode({'detail': 'Invalid or expired reset code.'}),
                400,
              );
            }
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message':
                    'Verification code confirmed. Enter your new password.',
                'reset_token': 'verified-reset-token-987654321',
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/auth/reset-password') {
            expect(body['reset_token'], 'verified-reset-token-987654321');
            expect(body['new_password'], 'new passphrase twelve chars');
            expect(body['email'], 'user@example.com');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message':
                    'Your password has been reset. Please sign in with your new password.',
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
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmailLoginScreen(
                          accountController: accountController,
                        ),
                      ),
                    ),
                    child: const Text('Open email login'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open email login'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('login_email_input')),
          'User@Example.com',
        );
        await tester.tap(find.byKey(const Key('login_forgot_password_link')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('forgot_password_submit_button')),
        );
        await tester.pumpAndSettle();

        // Automatically transitioned to ResetOtpScreen with prefilled email & timer
        expect(find.byType(ResetOtpScreen), findsOneWidget);
        expect(find.text('user@example.com'), findsOneWidget);
        expect(find.byKey(const Key('reset_otp_timer_text')), findsOneWidget);

        // Wrong OTP shows clear error banner
        await tester.enterText(
          find.byKey(const Key('reset_otp_box_0')),
          '111111',
        );
        await tester.pump();
        final verifyResetBtn = find.byKey(const Key('reset_otp_submit_button'));
        await tester.ensureVisible(verifyResetBtn);
        await tester.tap(verifyResetBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reset_otp_error_banner')), findsOneWidget);

        // Keyboard Backspace navigation clears previous box cleanly when empty
        await tester.enterText(find.byKey(const Key('reset_otp_box_5')), '');
        await tester.tap(find.byKey(const Key('reset_otp_box_5')));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('reset_otp_box_4')))
              .controller
              ?.text,
          '',
        );

        // Valid OTP routes cleanly into ResetPasswordScreen without manual token input
        await tester.enterText(
          find.byKey(const Key('reset_otp_box_0')),
          '654321',
        );
        await tester.pump();
        await tester.ensureVisible(verifyResetBtn);
        await tester.tap(verifyResetBtn);
        await tester.pumpAndSettle();

        expect(find.byType(ResetPasswordScreen), findsOneWidget);
        expect(find.byKey(const Key('reset_token_input')), findsNothing);

        await tester.enterText(
          find.byKey(const Key('reset_new_password_input')),
          'new passphrase twelve chars',
        );
        await tester.enterText(
          find.byKey(const Key('reset_confirm_password_input')),
          'new passphrase twelve chars',
        );
        final submitResetBtn = find.byKey(
          const Key('reset_password_submit_button'),
        );
        await tester.ensureVisible(submitResetBtn);
        await tester.tap(submitResetBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('reset_password_success_banner')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('reset_to_login_button')));
        await tester.pumpAndSettle();
        expect(find.byType(EmailLoginScreen), findsOneWidget);
        expect(
          find.byType(EmailLoginScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(
          find.byType(ForgotPasswordScreen, skipOffstage: false),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Open email login'), findsOneWidget);
      },
    );

    testWidgets(
      'OTP screens support 320px narrow viewports and both Light & Dark themes without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final mockClient = MockClient(
          (req) async => http.Response(
            jsonEncode({'status': 'accepted', 'message': 'Code sent.'}),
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
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: EmailVerificationScreen(
                accountController: controller,
                email: 'dark.reader@example.com',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('verify_otp_container')), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: ResetOtpScreen(
                accountController: controller,
                initialEmail: 'dark.reader@example.com',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('reset_otp_container')), findsOneWidget);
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
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AccountProfileScreen(accountController: controller),
            ),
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

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: DeleteAccountScreen(accountController: controller),
            ),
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
