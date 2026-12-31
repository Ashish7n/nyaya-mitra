import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/features/admin/section_video.dart';

void main() {
  for (final assigned in [true, false]) {
    testWidgets(
      'Section card shows the correct YouTube actions when assigned=$assigned',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 720);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sectionVideosProvider.overrideWith(
                (ref) => Stream.value({
                  if (assigned)
                    'bns:103': {
                      'video': 'abcdEF12345',
                      'title': 'Example explanation',
                    },
                }),
              ),
            ],
            child: const MaterialApp(home: Scaffold(body: ListViewForTest())),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('More videos'),
          assigned ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Example explanation'),
          assigned ? findsOneWidget : findsNothing,
        );
        expect(
          find.textContaining('Explore @telugudigi9'),
          assigned ? findsNothing : findsOneWidget,
        );
        await tester.tap(find.text('Manage videos'));
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(find.textContaining('channel card'), findsOneWidget);
      },
    );
  }
}

class ListViewForTest extends StatelessWidget {
  const ListViewForTest({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    children: const [
      SectionVideoCard(act: 'bns', number: '103', canEdit: true),
    ],
  );
}
