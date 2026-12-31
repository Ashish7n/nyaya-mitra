import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:nyaya_mitra/core/theme/app_theme.dart';
import 'package:nyaya_mitra/features/admin/boundary_editor.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/features/account/controllers/account_controller.dart';
import 'package:nyaya_mitra/features/account/models/account_models.dart';
import 'package:nyaya_mitra/features/account/providers/account_provider.dart';
import 'package:nyaya_mitra/features/admin/admin_panel_screen.dart';
import 'package:nyaya_mitra/features/admin/admin_repository.dart';
import 'package:nyaya_mitra/features/admin/content_editor_screen.dart';
import 'package:nyaya_mitra/features/admin/content_templates.dart';

class AdminAccount extends AccountController {
  AdminAccount(this.role);
  final String role;
  @override
  AccountProfile get profile => AccountProfile.fromJson({
    'role': role,
    'email_verified': true,
    'has_google': true,
    'public_user_id': 'NM000300',
    'account_status': 'active',
  });
  @override
  Future<T> executeAdminRequest<T>(Future<T> Function(String) request) =>
      request('test-token');
}

void main() {
  const capture = bool.fromEnvironment('CAPTURE_ADMIN_MOCKS');
  setUpAll(() async {
    if (!capture) return;
    final loader = FontLoader('Inter');
    for (final font in ['Inter-Regular', 'Inter-SemiBold', 'Inter-Black']) {
      loader.addFont(rootBundle.load('assets/fonts/$font.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  Future<void> mount(
    WidgetTester tester,
    Widget screen,
    String role,
    Future<http.Response> Function(http.Request) handle, {
    bool dark = false,
    double textScale = 1,
  }) async {
    final account = AdminAccount(role);
    final client = ApiClient(
      config: AppConfig.development(overrideBaseUrl: 'https://test.example'),
      client: MockClient(handle),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountControllerProvider.overrideWith((ref) => account),
          adminRepositoryProvider.overrideWithValue(
            AdminRepository(client, account),
          ),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets('admin layouts fit $width with large text, dark=$dark', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        for (final screen in <Widget>[
          const AdminPanelScreen(),
          const ContentEditorScreen(act: 'bns', section: '2', language: 'en'),
          const AccountActionScreen(
            account: {
              'id': 'NM000041',
              'display_name': 'Contributor with a longer name',
              'email': 'contributor@example.com',
              'role': 'content_admin',
              'access': 'content_admin',
              'status': 'active',
              'account_key': 'key',
            },
          ),
          const RequestReviewScreen(
            request: {
              'id': 24,
              'act': 'bns',
              'section_number': '2',
              'language': 'en',
              'status': 'pending',
              'author': 'NM000041',
              'author_name': 'Contributor',
              'reason': 'Correct formatting',
              'before': {'heading': 'Previous heading', 'blocks': []},
              'document': {'heading': 'Updated heading', 'blocks': []},
            },
          ),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await mount(
            tester,
            screen,
            'admin',
            (request) async => http.Response(
              request.url.path.endsWith('/requests')
                  ? '[]'
                  : '{"base_id":1,"document":{"heading":"Definitions","blocks":[]}}',
              200,
            ),
            dark: dark,
            textScale: 1.5,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: screen.runtimeType.toString(),
          );
          if (capture) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byType(RepaintBoundary).first,
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '../output/playwright/flutter-${screen.runtimeType}-$width-${dark ? "dark" : "light"}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        }
      });
    }
  }

  test('templates restart child numbering under new parents', () {
    final blocks = <Map<String, dynamic>>[];
    for (final kind in [
      'subsection',
      'clause',
      'subclause',
      'subclause',
      'clause',
      'subclause',
      'subsection',
      'clause',
    ]) {
      blocks.add({'kind': kind, 'marker': nextMarker(kind, blocks)});
    }
    expect(blocks.map((b) => b['marker']), [
      '(1)',
      '(a)',
      '(i)',
      '(ii)',
      '(b)',
      '(i)',
      '(2)',
      '(a)',
    ]);
  });

  testWidgets('Main Admin confirms access for a regular account', (
    tester,
  ) async {
    Map? sent;
    await mount(
      tester,
      const AccountActionScreen(
        account: {
          'id': 'NM000301',
          'role': 'user',
          'access': 'user',
          'status': 'active',
          'account_key': 'stable-key',
          'display_name': 'Example',
          'email': 'example@example.com',
        },
      ),
      'admin',
      (request) async {
        sent = jsonDecode(request.body);
        return http.Response('{"id":"NM000041"}', 200);
      },
    );
    await tester.tap(find.text('Change access'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Content Admin').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'NM000301');
    await tester.enterText(find.byType(TextField).last, 'Editing');
    await tester.ensureVisible(find.text('Assign Content Admin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assign Content Admin'));
    await tester.pumpAndSettle();
    expect(sent, isNull);
    await tester.tap(find.text('Assign Content Admin').last);
    await tester.pumpAndSettle();
    expect(sent?['action'], 'content_admin');
    expect(sent?['account_key'], 'stable-key');
  });

  testWidgets('preview shows unchanged clauses alongside proposed edits', (
    tester,
  ) async {
    const clause = {
      'kind': 'clause',
      'marker': '(a)',
      'text': 'Unchanged clause',
    };
    await mount(
      tester,
      const RequestReviewScreen(
        request: {
          'id': 43,
          'act': 'bns',
          'section_number': '103',
          'language': 'en',
          'status': 'pending',
          'before': {
            'heading': 'Example',
            'blocks': [
              {'kind': 'subsection', 'marker': '(1)', 'text': 'Previous'},
              clause,
            ],
          },
          'document': {
            'heading': 'Example',
            'blocks': [
              {'kind': 'subsection', 'marker': '(1)', 'text': 'Proposed'},
              clause,
              {
                'kind': 'subclause',
                'marker': '(i)',
                'text': 'New detail',
                'parent': 2,
              },
            ],
          },
        },
      ),
      'admin',
      (_) async => http.Response('{}', 200),
    );
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    for (final label in [
      '(1)',
      'Proposed',
      '(a)',
      'Unchanged clause',
      '(i)',
      'New detail',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Previous'), findsNothing);
  });

  testWidgets(
    'content admin has own requests without account or stats controls',
    (tester) async {
      await mount(tester, const AdminPanelScreen(), 'content_admin', (
        request,
      ) async {
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(request.url.path, '/api/v1/admin/requests');
        return http.Response('[]', 200);
      });
      expect(find.text('My requests'), findsOneWidget);
      expect(find.text('Accounts'), findsNothing);
      expect(find.text('Statistics'), findsNothing);
      expect(find.text('No records yet.'), findsOneWidget);
    },
  );

  testWidgets('search profiles and open matching account access', (
    tester,
  ) async {
    await mount(tester, const AdminPanelScreen(), 'admin', (request) async {
      if (request.url.path.endsWith('/accounts/search')) {
        expect(request.method, 'POST');
        final body = jsonDecode(request.body);
        expect(body['offset'], 0);
        if (body['query'] == 'missing') return http.Response('[]', 200);
        expect(body['query'], 'NM000359');
        return http.Response(
          jsonEncode([
            {
              'id': 'NM000359',
              'account_key': 'key',
              'role': 'user',
              'access': 'user',
              'display_name': 'Reader',
              'email': 'reader@example.com',
              'status': 'active',
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No matching accounts'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'NM000359');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reader (NM000359)'));
    await tester.pumpAndSettle();
    expect(find.text('Change access'), findsOneWidget);
  });

  testWidgets('traffic chart switches days and metrics', (tester) async {
    await mount(
      tester,
      const AdminPanelScreen(),
      'admin',
      (request) async => http.Response(
        request.url.path.endsWith('/traffic')
            ? jsonEncode({
                'source': 'local',
                'days': [
                  for (int i = 1; i <= 7; i++)
                    {
                      'day': '2026-12-0$i',
                      'requests': i == 1 ? null : i * 10,
                      'logins': i,
                      'duration_ms': i * 300,
                      'errors': 0,
                      'slow': 0,
                      'signups': 1,
                      'people': 1,
                    },
                ],
              })
            : '[]',
        200,
      ),
    );
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('API requests'), findsNothing);
    expect(find.text('Accounts that signed in'), findsOneWidget);
    await tester.tap(find.text('05'));
    await tester.pumpAndSettle();
    expect(find.text('1 · Accounts that signed in'), findsOneWidget);
    await tester.tap(find.text('Accounts that signed in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Total sign-ins').last);
    await tester.pumpAndSettle();
    expect(find.text('5 · Total sign-ins'), findsOneWidget);
    expect(find.text('1 more than the previous day'), findsOneWidget);
    await tester.tap(find.text('App speed'));
    await tester.pumpAndSettle();
    expect(find.text('0 · Slow replies'), findsOneWidget);
    await tester.tap(find.text('Slow replies').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calls to the server').last);
    await tester.pumpAndSettle();
    expect(find.text('50 · Calls to the server'), findsOneWidget);
    await tester.tap(find.text('01'));
    await tester.pumpAndSettle();
    expect(find.text('No reading for this day'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Daily average'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('45.0'), findsOneWidget);
  });

  testWidgets('main admin opens stats using the same app session', (
    tester,
  ) async {
    await mount(
      tester,
      const AdminPanelScreen(),
      'admin',
      (request) async => http.Response(
        request.url.path.endsWith('stats')
            ? jsonEncode({
                'accounts': {'active': 8},
                'requests': {
                  'pending': 2,
                  'published': 4,
                  'superseded': 2,
                  'rejected': 2,
                },
                'active_sessions': 3,
                'active_accounts_by_role': {'admin': 1},
              })
            : '[]',
        200,
      ),
    );
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('2 edits need review'), findsOneWidget);
    expect(find.text('75% of reviewed edits were approved.'), findsOneWidget);
    expect(find.text('Active sessions'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('failed admin load exposes retry and recovers', (tester) async {
    var attempts = 0;
    await mount(tester, const AdminPanelScreen(), 'content_admin', (_) async {
      attempts++;
      return attempts == 1
          ? http.Response('{"detail":"Unavailable"}', 503)
          : http.Response('[]', 200);
    });
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No records yet.'), findsOneWidget);
  });

  testWidgets(
    'editor submits structured blocks and reason without publishing directly',
    (tester) async {
      Map<String, dynamic>? submitted;
      await mount(
        tester,
        const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
        'content_admin',
        (request) async {
          if (request.method == 'POST') {
            submitted = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('{"status":"pending"}', 201);
          }
          return http.Response(
            jsonEncode({
              'base_id': 12,
              'document': {
                'heading': 'Original heading',
                'blocks': [
                  {'kind': 'text', 'marker': '', 'text': 'Original text'},
                ],
              },
            }),
            200,
          );
        },
      );
      await tester.tap(find.text('Original heading'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit_heading')),
        'Corrected heading',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review changes'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('change_reason')),
        'Correct a transcription error',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit for approval'));
      await tester.pumpAndSettle();
      expect(submitted?['base_id'], 12);
      expect(submitted?['document']['heading'], 'Corrected heading');
      expect(submitted?['document']['blocks'][0]['text'], 'Original text');
      expect(submitted?['reason'], 'Correct a transcription error');
    },
  );

  testWidgets('reader cannot view admin controls', (tester) async {
    await mount(
      tester,
      const AdminPanelScreen(),
      'user',
      (_) async => http.Response('{"detail":"Forbidden"}', 403),
    );
    expect(find.text('Administrator access required.'), findsOneWidget);
    expect(find.text('Accounts'), findsNothing);
  });

  testWidgets(
    'numbered group adds three levels and incomplete drafts stay editable',
    (tester) async {
      await mount(
        tester,
        const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
        'content_admin',
        (_) async =>
            http.Response('{"document":{"heading":"Test","blocks":[]}}', 200),
      );
      await tester.tap(find.text('Add content'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Numbered group'));
      await tester.pumpAndSettle();
      for (final marker in ['(1)', '(a)', '(i)']) {
        expect(find.text(marker), findsOneWidget);
      }
      await tester.tap(find.text('Review changes'));
      await tester.pumpAndSettle();
      expect(
        find.text('Complete the empty content items first.'),
        findsOneWidget,
      );
    },
  );
  testWidgets('filter isolates pending requests', (tester) async {
    await mount(
      tester,
      const AdminPanelScreen(),
      'content_admin',
      (_) async => http.Response(
        jsonEncode([
          for (final status in ['pending', 'published'])
            {
              'status': status,
              'act': 'bns',
              'section_number': '103',
              'language': 'en',
              'document': {'heading': 'Title $status'},
            },
        ]),
        200,
      ),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Awaiting review'));
    await tester.pumpAndSettle();
    expect(find.text('Title published'), findsNothing);
    expect(find.text('Title pending'), findsOneWidget);
  });

  for (final action in ['approve', 'reject']) {
    testWidgets(
      'Main Admin can inspect differences and $action a pending edit',
      (tester) async {
        Map? decision;
        await mount(tester, const AdminPanelScreen(), 'admin', (request) async {
          if (request.method == 'POST') {
            expect(request.url.path, '/api/v1/admin/requests/42/review');
            decision = jsonDecode(request.body);
            return http.Response('{}', 200);
          }
          return http.Response(
            jsonEncode([
              {
                'id': 42,
                'created_at': DateTime(2026, 12, 29, 10, 35).toIso8601String(),
                'act': 'bns',
                'section_number': '103',
                'language': 'en',
                'author': 'NM000301',
                'author_name': 'Editor',
                'status': 'pending',
                'reason': 'Correct heading',
                'before': {'heading': 'Old heading', 'blocks': []},
                'document': {'heading': 'New heading', 'blocks': []},
              },
            ]),
            200,
          );
        });
        expect(find.textContaining('10:35'), findsOneWidget);
        await tester.tap(find.text('New heading'));
        await tester.pumpAndSettle();
        expect(find.textContaining('10:35'), findsOneWidget);
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();
        expect(find.text('103. New heading.'), findsOneWidget);
        expect(decision, isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is SelectableText &&
                (w.textSpan?.toPlainText().contains('Old') ?? false),
          ),
          findsOneWidget,
        );
        expect(find.text('− Removed'), findsOneWidget);
        expect(find.text('+ Added'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is SelectableText &&
                (w.textSpan?.toPlainText().contains('New') ?? false),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Correct heading'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byType(TextField),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(find.byType(TextField), 'Reviewed');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final button = find.text(
          action == 'approve' ? 'Approve and publish' : 'Reject',
        );
        await tester.scrollUntilVisible(
          button,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(decision, {'action': action, 'note': 'Reviewed'});
        expect(find.text('Edits'), findsOneWidget);
      },
    );
  }

  testWidgets('format selected passage only and undo', (tester) async {
    await mount(
      tester,
      const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
      'content_admin',
      (_) async => http.Response(
        '{"document":{"heading":"Example","blocks":[{"kind":"text","marker":"","text":"First middle last"}]}}',
        200,
      ),
    );
    await tester.tap(find.text('First middle last'));
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(find.byType(EditableText).last);
    field.controller.selection = const TextSelection(
      baseOffset: 6,
      extentOffset: 12,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Format selection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clause'));
    await tester.pumpAndSettle();
    for (final value in ['First', 'middle', 'last', '(a)']) {
      expect(find.text(value), findsOneWidget);
    }
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('First middle last'), findsOneWidget);
  });

  testWidgets(
    'existing subsection tags transform without entering reader text',
    (tester) async {
      await mount(
        tester,
        const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
        'content_admin',
        (_) async => http.Response(
          jsonEncode({
            'base_id': 7,
            'document': {
              'heading': 'Example',
              'blocks': [
                {'kind': 'text', 'marker': '', 'text': '(1) First\n(2) Second'},
              ],
            },
          }),
          200,
        ),
      );
      expect(find.text('<subsection>'), findsNWidgets(2));
      expect(find.text('</subsection>'), findsNWidgets(2));
      await tester.tap(find.text('<subsection>').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clause'));
      await tester.pumpAndSettle();
      expect(find.text('<clause>'), findsOneWidget);
      expect(find.text('</clause>'), findsOneWidget);
      await tester.tap(find.text('Review changes'));
      await tester.pumpAndSettle();
      expect(find.text('<clause>'), findsNothing);
      expect(find.text('(a)'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
    },
  );

  testWidgets('live preview follows typing without submitting', (tester) async {
    await mount(
      tester,
      const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
      'content_admin',
      (request) async {
        expect(request.method, 'GET');
        return http.Response(
          '{"document":{"heading":"Example","blocks":[{"kind":"text","marker":"","text":"First"}]}}',
          200,
        );
      },
    );
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit_heading')), 'New title');
    await tester.pumpAndSettle();
    expect(find.text('New title'), findsNWidgets(2));
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(find.text('New title'), findsOneWidget);
  });

  testWidgets('subsection encloses all clauses and their subclauses', (
    tester,
  ) async {
    final kinds = [
      'subsection',
      'clause',
      'subclause',
      'subclause',
      'clause',
      'subclause',
      'subsection',
      'clause',
    ];
    await mount(
      tester,
      const ContentEditorScreen(act: 'bns', section: '103', language: 'en'),
      'content_admin',
      (_) async => http.Response(
        jsonEncode({
          'base_id': 5,
          'document': {
            'heading': 'Example',
            'blocks': [
              for (final kind in kinds)
                {'kind': kind, 'marker': '', 'text': 'Example'},
            ],
          },
        }),
        200,
      ),
    );
    final tags = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .whereType<String>()
        .where((s) => s.startsWith('<'));
    expect(tags, [
      '<subsection>',
      '<clause>',
      '<subclause>',
      '</subclause>',
      '<subclause>',
      '</subclause>',
      '</clause>',
      '<clause>',
      '<subclause>',
      '</subclause>',
      '</clause>',
      '</subsection>',
      '<subsection>',
      '<clause>',
      '</clause>',
      '</subsection>',
    ]);
  });

  testWidgets(
    'BNS 1(5) explanation and illustration follow clause c inside subsection',
    (tester) async {
      await mount(
        tester,
        const ContentEditorScreen(act: 'bns', section: '1', language: 'en'),
        'content_admin',
        (_) async => http.Response(
          jsonEncode({
            'document': {
              'heading': 'Example',
              'blocks': [
                {
                  'kind': 'text',
                  'marker': '',
                  'text':
                      '(5) Intro\n\n(c) resource located in India.  \n\nExplanation. Example\n\nIllustration. Example\n\n(6) Next',
                },
              ],
            },
          }),
          200,
        ),
      );
      final tags = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .where((s) => s.startsWith('<'));
      expect(tags, [
        '<subsection>',
        '<clause>',
        '</clause>',
        '<text>',
        '</text>',
        '<text>',
        '</text>',
        '</subsection>',
        '<subsection>',
        '</subsection>',
      ]);
      expect(find.text('Explanation. Example'), findsOneWidget);
    },
  );

  test('moving ends preserves wording and parent on reopening', () {
    final doc = SectionRanges([
      {'kind': 'subsection', 'marker': '(5)', 'text': 'Intro'},
      {'kind': 'clause', 'marker': '(c)', 'text': 'Clause. Explanation.'},
      {'kind': 'subsection', 'marker': '(6)', 'text': 'Next'},
    ]);
    final clause = doc.spans[1];
    final rows = doc.resize(
      clause,
      TextSelection(baseOffset: clause.start, extentOffset: clause.start + 7),
    );
    expect(rows[2]['parent'], 1);
    expect(rows[2]['text'], 'Explanation.');
    final again = SectionRanges(rows);
    expect(again.spans[1].end, clause.start + 7);
    expect(again.spans.first.end, again.text.toString().indexOf('Next') - 2);
    expect(
      () => doc.resize(
        clause,
        TextSelection(baseOffset: clause.start, extentOffset: doc.text.length),
      ),
      throwsFormatException,
    );
  });
  testWidgets('move a closing tag by cursor', (tester) async {
    await mount(
      tester,
      const ContentEditorScreen(act: 'bns', section: '42', language: 'en'),
      'content_admin',
      (_) async => http.Response(
        jsonEncode({
          'document': {
            'heading': 'Example',
            'blocks': [
              {'kind': 'subsection', 'marker': '(5)', 'text': 'Intro'},
              {
                'kind': 'clause',
                'marker': '(c)',
                'text': 'Clause. Explanation.',
              },
            ],
          },
        }),
        200,
      ),
    );
    await tester.tap(find.text('</clause>'));
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(find.byType(EditableText));
    field.controller.selection = TextSelection.collapsed(
      offset: field.controller.text.indexOf('Explanation'),
    );
    await tester.tap(find.text('End here'));
    await tester.pumpAndSettle();
    expect(find.text('Explanation.'), findsOneWidget);
    expect(find.text('Clause.'), findsOneWidget);
  });
}
