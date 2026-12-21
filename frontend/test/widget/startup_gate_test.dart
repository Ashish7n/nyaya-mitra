import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/security/token_storage.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/providers/account_provider.dart';
import 'package:nyaya_mitra/features/account/screens/startup_gate.dart';
import 'package:nyaya_mitra/features/account/screens/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StartupGate.shouldShowWelcome', () {
    bool show(
      AccountAuthState s, {
      bool done = false,
      bool unverified = false,
    }) => StartupGate.shouldShowWelcome(
      state: s,
      completed: done,
      hasUnverifiedStoredSession: unverified,
    );

    test('registered session goes straight into the app', () {
      expect(show(AccountAuthState.registered), isFalse);
      expect(show(AccountAuthState.registered, done: false), isFalse);
    });

    test('first launch as guest shows Welcome', () {
      expect(show(AccountAuthState.guest), isTrue);
    });

    test('guest who already chose guest access enters the app', () {
      expect(show(AccountAuthState.guest, done: true), isFalse);
    });

    test('offline with a saved sign-in does not force Welcome', () {
      expect(show(AccountAuthState.guest, unverified: true), isFalse);
    });

    test('failed session refresh shows Welcome even if Welcome was passed', () {
      expect(show(AccountAuthState.sessionExpired, done: true), isTrue);
    });
  });

  group('WelcomeScreen', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    testWidgets('shows the four actions and calls onGuest', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);

      var guest = 0;
      final controller = AccountController();
      await tester.pumpWidget(
        MaterialApp(
          home: WelcomeScreen(
            accountController: controller,
            onGuest: () => guest++,
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(find.text('Nyaya Mitra'), findsOneWidget);
      expect(
        find.byKey(const Key('welcome_email_login_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('welcome_create_account_button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('welcome_guest_button')), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.tap(find.byKey(const Key('welcome_guest_button')));
      expect(guest, 1);
    });

    testWidgets('does not overflow on a small phone', (tester) async {
      tester.view.physicalSize = const Size(640, 960);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: WelcomeScreen(
            accountController: AccountController(),
            onGuest: () {},
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'exitGuestMode and logout return StartupGate to WelcomeScreen',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'nyaya_mitra_welcome_completed': true,
        });
        final controller = AccountController(
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
        );
        await controller.initialize();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: StartupGate(
                accountController: controller,
                child: const Scaffold(body: Text('Main App')),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Main App'), findsOneWidget);

        await controller.exitGuestMode();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('startup_welcome')), findsOneWidget);

        await tester.tap(find.byKey(const Key('welcome_guest_button')));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Main App'), findsOneWidget);

        await controller.logout();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('startup_welcome')), findsOneWidget);
      },
    );

    testWidgets('returning guest sees the launch intro, then the app', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'nyaya_mitra_welcome_completed': true,
      });
      final controller = AccountController(
        tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
      );
      await controller.initialize();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StartupGate(
              accountController: controller,
              introDuration: const Duration(seconds: 2),
              child: const Scaffold(body: Text('Main App')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('startup_intro')), findsOneWidget);
      expect(find.byKey(const Key('launch_intro')), findsOneWidget);
      expect(find.text('Main App'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Main App'), findsOneWidget);
    });

    testWidgets(
      'falls back to accountControllerProvider for intro and logout when accountController is null',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'nyaya_mitra_welcome_completed': true,
        });
        final controller = AccountController(
          tokenStorage: TokenStorage(store: InMemorySecureKeyValueStore()),
        );
        await controller.initialize();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountControllerProvider.overrideWith((ref) => controller),
            ],
            child: const MaterialApp(
              home: StartupGate(
                accountController: null,
                introDuration: Duration(seconds: 2),
                child: Scaffold(body: Text('Main App')),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('startup_intro')), findsOneWidget);
        expect(find.byKey(const Key('launch_intro')), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Main App'), findsOneWidget);

        await controller.logout();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('startup_welcome')), findsOneWidget);
      },
    );
  });
}
