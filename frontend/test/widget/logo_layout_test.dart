import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/shared/widgets/nyaya_logo.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Black.ttf'));
    await fonts.load();
  });
  testWidgets('wordmark reveal reserves full descender height at every stage', (
    tester,
  ) async {
    for (final ms in [2300.0, 2700.0, 3200.0, 3700.0, 5100.0, 6600.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: AnimatedLockup(ms: ms)),
          ),
        ),
      );
      final text = find.text('yaya Mitra');
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      final painter = TextPainter(
        text: TextSpan(
          text: 'yaya Mitra',
          style: logoTextStyle(44, Colors.black),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(paragraph.size.height, greaterThanOrEqualTo(painter.height));
      expect(paragraph.size.height, greaterThan(44));
      expect(tester.takeException(), isNull);
      painter.dispose();
    }
  });
  test('handoff slot matches the settled wordmark text height', () {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Nyaya Mitra',
        style: logoTextStyle(38, Colors.black),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(HandoffTitle.slotSize().height, closeTo(painter.height, .01));
    painter.dispose();
  });
}
