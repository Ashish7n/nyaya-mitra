import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/theme/app_colors.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/core/theme/theme_controller.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/screens/account_profile_screen.dart';
import 'package:nyaya_mitra/features/account/screens/email_login_screen.dart';
import 'package:nyaya_mitra/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('auth screens adapt cleanly when the app theme is dark', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: EmailLoginScreen(accountController: AccountController()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, AppColors.darkBackground);
    expect(find.text('Nyaya Mitra'), findsWidgets);
  });

  testWidgets('guest Profile shows guest status and actions without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 960);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: AccountProfileScreen(accountController: AccountController()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(find.byKey(const Key('profile_back_button')), findsOneWidget);
    expect(find.text('Nyaya Mitra'), findsNothing);
    expect(find.byIcon(Icons.balance_rounded), findsNothing);
    expect(find.byKey(const Key('profile_guest_label')), findsOneWidget);
    expect(find.byKey(const Key('settings_register_button')), findsOneWidget);
    expect(
      find.byKey(const Key('settings_google_signin_button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('settings_account_sessions_tile')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings has one Profile entry and no scattered account actions',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: SettingsScreen(themeController: ThemeController()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_account_profile_tile')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_google_signin_button')),
        findsNothing,
      );
      expect(find.byKey(const Key('settings_register_button')), findsNothing);
      expect(
        find.byKey(const Key('settings_account_sessions_tile')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_account_delete_tile')),
        findsNothing,
      );
    },
  );
}
