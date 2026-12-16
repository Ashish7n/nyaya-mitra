import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/features/home/widgets/home_hero.dart';
import 'package:nyaya_mitra/shared/widgets/app_snack.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget host(Widget child, {ThemeData? theme}) => MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
    home: Scaffold(body: child),
  );

  for (final dark in [false, true]) {
    testWidgets('AppSnack shows all four kinds (${dark ? 'dark' : 'light'})', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => Column(
              children: [
                for (final k in SnackKind.values)
                  TextButton(
                    key: Key('snack_${k.name}'),
                    onPressed: () =>
                        AppSnack.show(context, 'Message ${k.name}', kind: k),
                    child: Text(k.name),
                  ),
              ],
            ),
          ),
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        ),
      );
      for (final k in SnackKind.values) {
        await tester.tap(find.byKey(Key('snack_${k.name}')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Message ${k.name}'), findsOneWidget);
      }
    });
  }

  testWidgets('HomeHero does not overflow on a narrow phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: const Scaffold(
          body: Padding(padding: EdgeInsets.all(16), child: HomeHero()),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home_hero')), findsOneWidget);
  });
}
