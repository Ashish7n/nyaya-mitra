import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/features/sections/services/approved_content.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy approved paragraphs recover numbered levels', () {
    final section = ApprovedProvision.fromDocument(
      {
        'heading': 'Example',
        'blocks': [
          {
            'kind': 'text',
            'marker': '',
            'text': '(1) First\n(a) Clause\n(i) Detail\n(2) Next',
          },
        ],
      },
      act: 'bns',
      section: '103',
      language: 'en',
    );
    expect(section.blocks.map((b) => b.kind), [
      'subsection',
      'clause',
      'subclause',
      'subsection',
    ]);
  });

  test('approved revision persists and survives an offline restart', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = LocalStorageService();
    const config = AppConfig(baseUrl: 'https://test.example');
    final online = ApiClient(
      config: config,
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/content/approved');
        return http.Response(
          jsonEncode([
            {
              'act': 'bns',
              'section_number': '103',
              'language': 'en',
              'document': {
                'heading': 'Approved heading',
                'blocks': [
                  {
                    'kind': 'subclause',
                    'marker': '(i)',
                    'text': 'Approved text',
                  },
                ],
              },
            },
          ]),
          200,
        );
      }),
    );
    final publisher = ApprovedContent(online, cache);
    final updated = Completer<void>();
    publisher.addListener(() => updated.complete());
    await publisher.start();
    await updated.future;
    expect(publisher.get('bns', 103, 'en')?.heading, 'Approved heading');
    publisher.dispose();

    final offline = ApiClient(
      config: config,
      client: MockClient((_) async => http.Response('{}', 503)),
    );
    final reader = ApprovedContent(offline, LocalStorageService());
    await reader.start();
    final provision = reader.get('bns', 103, 'en');
    expect(provision?.heading, 'Approved heading');
    expect(provision?.blocks.single.marker, '(i)');
    expect(reader.get('bns', 103, 'te'), isNull);
    reader.dispose();
    online.dispose();
    offline.dispose();
  });
}
