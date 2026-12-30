import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:diff_match_patch/diff_match_patch.dart';
import 'package:nyaya_mitra/features/admin/request_diff.dart';

void main() {
  test(
    'only changed words are marked and distant edits form separate passages',
    () {
      final middle = List.generate(40, (i) => 'unchanged$i').join(' ');
      final before = 'First old word $middle last old word';
      final after = 'First new word $middle last new word';
      final changes = wordChanges(before, after);
      expect(
        changes
            .where((d) => d.operation == DIFF_DELETE)
            .map((d) => d.text)
            .join(),
        'oldold',
      );
      final passages = changePassages(changes);
      expect(passages.length, 2);
      expect(
        passages.expand((p) => p).map((d) => d.text).join(),
        isNot(contains('unchanged20')),
      );
    },
  );
  test('insertion and deletion retain all changed content', () {
    for (final pair in [
      ('alpha beta', 'alpha inserted beta'),
      ('alpha removed beta', 'alpha beta'),
      ('', 'new text'),
      ('old text', ''),
    ]) {
      final changes = wordChanges(pair.$1, pair.$2);
      final shown = changePassages(changes).expand((p) => p);
      for (final operation in [DIFF_DELETE, DIFF_INSERT]) {
        expect(
          shown
              .where((d) => d.operation == operation)
              .map((d) => d.text)
              .join(),
          changes
              .where((d) => d.operation == operation)
              .map((d) => d.text)
              .join(),
        );
      }
    }
  });
  testWidgets('unchanged text is collapsed by default and can be expanded', (
    tester,
  ) async {
    final prefix = List.generate(30, (i) => 'context$i').join(' ');
    Map document(String value) => {
      'heading': 'Heading',
      'blocks': [
        {'kind': 'text', 'marker': '', 'text': '$prefix $value ending'},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RequestDiff(before: document('old'), after: document('new')),
          ),
        ),
      ),
    );
    String visible() => tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((w) => w.textSpan!.toPlainText())
        .join();
    expect(visible(), isNot(contains('context0')));
    expect(visible(), contains('oldnew'));
    await tester.tap(find.text('Show full context'));
    await tester.pump();
    expect(visible(), contains('context0'));
    await tester.tap(find.text('Show changes only'));
    await tester.pump();
    expect(visible(), isNot(contains('context0')));
  });
}
