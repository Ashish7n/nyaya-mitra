import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/app.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/language/language_controller.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/services/account_repository.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:nyaya_mitra/shared/widgets/sliding_nav_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _WidgetFakeGoogleAuth implements GoogleAuthService {
  final String idToken = 'hdr.widgetuser.sig';

  @override
  Future<String> authenticateAndGetIdToken({
    bool forceAccountSelection = false,
  }) async {
    return idToken;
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

  group('Account UI & Navigation Integration Widget Tests', () {
    testWidgets(
      'preserves four-tab navigation, Settings Guest->Registered->Profile->Sessions->Deletion UI, and local data',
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
            sectionNumber: 1,
            headingEn: 'Short title, commencement and application.',
            headingTe: 'సంక్షిప్త శీర్షిక.',
            actCode: 'bns',
            bookmarkedAt: DateTime(2026, 12, 1),
          ),
        );
        await historyController.recordVisit(
          HistoryItem(
            sectionNumber: 1,
            chapterNumber: 1,
            headingEn: 'Short title.',
            headingTe: null,
            actCode: 'bns',
            lastViewedAt: DateTime(2026, 12, 1),
          ),
        );

        var currentDisplayName = 'Meera Sharma';
        var rejectProfileUpdate = true;
        var rejectSessionLoad = true;
        final sessions = [
          {
            'session_id': 'sess-current',
            'device_info': 'Pixel 8 Android',
            'created_at': '2026-12-12T08:00:00Z',
            'last_used_at': '2026-12-12T09:00:00Z',
            'expires_at': '2027-01-11T08:00:00Z',
            'is_current': true,
          },
          {
            'session_id': 'sess-other',
            'device_info': 'Chrome Windows',
            'created_at': '2026-12-11T08:00:00Z',
            'last_used_at': '2026-12-11T09:00:00Z',
            'expires_at': '2027-01-10T08:00:00Z',
            'is_current': false,
          },
        ];

        final mockClient = MockClient((req) async {
          final body = req.body.isNotEmpty
              ? jsonDecode(req.body) as Map<String, dynamic>
              : <String, dynamic>{};
          if (req.url.path == '/api/v1/auth/google') {
            return http.Response(
              jsonEncode({
                'access_token': 'acc-w-1',
                'refresh_token': 'ref-w-1',
                'token_type': 'bearer',
                'expires_in': 900,
                'session_id': 'sess-current',
                'is_new_account': true,
                'user': {
                  'public_user_id': 'NM000300',
                  'display_name': currentDisplayName,
                  'email': 'meera@example.com',
                  'email_verified': true,
                  'preferred_language': 'en',
                  'account_status': 'active',
                  'is_testing_account': false,
                  'role': 'user',
                  'created_at': '2026-12-12T08:00:00Z',
                },
              }),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path == '/api/v1/users/me') {
            return http.Response(
              jsonEncode({
                'public_user_id': 'NM000300',
                'display_name': currentDisplayName,
                'email': 'meera@example.com',
                'email_verified': true,
                'preferred_language': 'en',
                'account_status': 'active',
                'is_testing_account': false,
                'role': 'user',
                'created_at': '2026-12-12T08:00:00Z',
              }),
              200,
            );
          }
          if (req.method == 'PATCH' && req.url.path == '/api/v1/users/me') {
            if (rejectProfileUpdate) {
              rejectProfileUpdate = false;
              return http.Response(
                '{"detail":"Profile update was rejected."}',
                400,
              );
            }
            currentDisplayName =
                body['display_name']?.toString() ?? currentDisplayName;
            return http.Response(
              jsonEncode({
                'public_user_id': 'NM000300',
                'display_name': currentDisplayName,
                'email': 'meera@example.com',
                'email_verified': true,
                'preferred_language': body['preferred_language'] ?? 'en',
                'account_status': 'active',
                'is_testing_account': false,
                'role': 'user',
                'created_at': '2026-12-12T08:00:00Z',
              }),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path == '/api/v1/users/me/sessions') {
            if (rejectSessionLoad) {
              rejectSessionLoad = false;
              return http.Response(
                '{"detail":"Session list is unavailable."}',
                400,
              );
            }
            return http.Response(jsonEncode({'sessions': sessions}), 200);
          }
          if (req.method == 'DELETE' &&
              req.url.path == '/api/v1/users/me/sessions/sess-other') {
            sessions.removeWhere((s) => s['session_id'] == 'sess-other');
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Session revoked.'}),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path == '/api/v1/users/me') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Deleted',
                'retired_public_user_id': 'NM000300',
                'deleted_at': '2026-12-12T12:00:00Z',
              }),
              200,
            );
          }
          return http.Response('{"detail": "Not found"}', 404);
        });

        final accountController = AccountController(
          repository: AccountRepository(
            apiClient: ApiClient(client: mockClient, config: testConfig),
          ),
          googleAuthService: _WidgetFakeGoogleAuth(),
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
          onLanguageSynced: (lang) =>
              languageController.setDefaultLanguage(lang),
        );
        await accountController.initialize();

        await tester.pumpWidget(
          ProviderScope(
            child: NyayaMitraApp(
              themeController: themeController,
              languageController: languageController,
              accountController: accountController,
              sectionRepository: SectionRepository(
                offlineDataSource: OfflineLegalDataSource(),
              ),
              bookmarkController: bookmarkController,
              historyController: historyController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Four-tab navigation preserved
        final navBar = find.byType(SlidingNavBar);
        expect(navBar, findsOneWidget);
        expect(
          find.descendant(of: navBar, matching: find.text('Home')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text('Explore')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text('Bookmarks')),
          findsOneWidget,
        );
        final settingsNav = find.descendant(
          of: navBar,
          matching: find.text('Settings'),
        );
        expect(settingsNav, findsOneWidget);

        // Open Settings tab -> Guest state visible
        await tester.tap(settingsNav);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_account_status_label')),
          findsOneWidget,
        );
        expect(find.text('You are a guest'), findsOneWidget);

        // Account actions now live in the Profile screen.
        final openProfileTile = find.byKey(
          const Key('settings_account_profile_tile'),
        );
        await tester.ensureVisible(openProfileTile);
        await tester.tap(openProfileTile);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_google_signin_button')),
          findsOneWidget,
        );

        // Sign in with Google -> Registered state visible with NM000300 & read-only email
        final signInBtn = find.byKey(
          const Key('settings_google_signin_button'),
        );
        await tester.ensureVisible(signInBtn);
        await tester.tap(signInBtn);
        await tester.pumpAndSettle();

        // Back to Settings, where the Profile entry now shows the account.
        await tester.tap(find.byKey(const Key('profile_back_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_account_public_id')),
          findsOneWidget,
        );
        expect(find.text('NM000300'), findsOneWidget);
        expect(find.text('Meera Sharma'), findsOneWidget);
        expect(find.text('meera@example.com'), findsOneWidget);

        // Open Profile -> edit display name & verify read-only email
        final profileTile = find.byKey(
          const Key('settings_account_profile_tile'),
        );
        await tester.ensureVisible(profileTile);
        await tester.tap(profileTile);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_public_user_id')), findsOneWidget);
        expect(find.byKey(const Key('profile_email_readonly')), findsOneWidget);

        final editBtn = find.byKey(const Key('profile_edit_button'));
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('profile_display_name_input')),
          'Meera Dev',
        );
        final saveBtn = find.byKey(const Key('profile_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(find.text('Profile update was rejected.'), findsOneWidget);
        expect(accountController.profile?.displayName, 'Meera Sharma');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(accountController.profile?.displayName, 'Meera Dev');

        // Stay on Profile: Sessions and Delete are now part of it.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Open Active Sessions -> view & revoke non-current session
        final sessionsTile = find.byKey(
          const Key('settings_account_sessions_tile'),
        );
        await tester.ensureVisible(sessionsTile);
        await tester.tap(sessionsTile);
        await tester.pumpAndSettle();
        expect(find.text('Session list is unavailable.'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sessions_refresh_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('session_item_sess-current')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('session_item_sess-other')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('revoke_session_sess-other')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Revoke'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('session_item_sess-other')), findsNothing);

        await tester.pageBack();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Open Delete Account -> confirmation disabled until 'DELETE MY ACCOUNT' entered
        final deleteTile = find.byKey(
          const Key('settings_account_delete_tile'),
        );
        await tester.ensureVisible(deleteTile);
        await tester.tap(deleteTile);
        await tester.pumpAndSettle();
        final deleteBtnFinder = find.byKey(
          const Key('delete_account_submit_button'),
        );
        await tester.ensureVisible(deleteBtnFinder);
        expect(tester.widget<FilledButton>(deleteBtnFinder).onPressed, isNull);

        await tester.enterText(
          find.byKey(const Key('delete_account_confirmation_input')),
          'DELETE MY ACCOUNT',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(deleteBtnFinder);
        expect(
          tester.widget<FilledButton>(deleteBtnFinder).onPressed,
          isNotNull,
        );

        await tester.tap(deleteBtnFinder);
        await tester.pumpAndSettle();

        // Returned to Settings in Guest state while bookmarks & reading history survived
        expect(
          find.byKey(const Key('settings_account_status_label')),
          findsOneWidget,
        );
        expect(bookmarkController.isBookmarkedForAct(1, 'bns'), isTrue);
        expect(historyController.count, 1);
      },
    );

    testWidgets(
      'SettingsScreen standalone renders Guest account card without platform crashes',
      (tester) async {
        final tc = ThemeController();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(home: SettingsScreen(themeController: tc)),
          ),
        );
        await tester.pumpAndSettle();
        final standaloneProfileTile = find.byKey(
          const Key('settings_account_profile_tile'),
        );
        await tester.ensureVisible(standaloneProfileTile);
        await tester.tap(standaloneProfileTile);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_google_signin_button')),
          findsOneWidget,
        );
      },
    );
  });
}
