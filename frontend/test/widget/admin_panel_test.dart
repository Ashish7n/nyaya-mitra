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
  Future<void> mount(
    WidgetTester tester,
    Widget screen,
    String role,
    Future<http.Response> Function(http.Request) handle,
  ) async {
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
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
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
                'requests': {'pending': 2},
                'active_sessions': 3,
                'active_accounts_by_role': {'admin': 1},
              })
            : '[]',
        200,
      ),
    );
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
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
      await tester.enterText(
        find.byType(TextFormField).first,
        'Corrected heading',
      );
      await tester.scrollUntilVisible(
        find.text('Why are you making this change?'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Why are you making this change?'),
        'Correct a transcription error',
      );
      await tester.scrollUntilVisible(
        find.text('Submit for approval'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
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
}
