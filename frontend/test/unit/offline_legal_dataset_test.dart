import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/core/network/api_exceptions.dart';
import 'package:nyaya_mitra/features/sections/services/offline_legal_data_source.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Offline Legal Dataset & Repository Parity Tests', () {
    late OfflineLegalDataSource offlineDataSource;

    setUp(() {
      offlineDataSource = OfflineLegalDataSource();
    });

    test('bundle contains verified counts, metadata, and checksum', () async {
      final bnsChapters = await offlineDataSource.getChapters('bns');
      final bnssChapters = await offlineDataSource.getChapters('bnss');
      final bsaChapters = await offlineDataSource.getChapters('bsa');

      expect(bnsChapters.length, 20);
      expect(bnssChapters.length, 39);
      expect(bsaChapters.length, 12);

      final bnsProgress = await offlineDataSource.getTranslationProgress('bns');
      final bnssProgress = await offlineDataSource.getTranslationProgress(
        'bnss',
      );
      final bsaProgress = await offlineDataSource.getTranslationProgress('bsa');

      expect(bnsProgress.totalSections, 358);
      expect(bnsProgress.translatedSections, 358);
      expect(bnsProgress.remainingSections, 0);

      expect(bnssProgress.totalSections, 531);
      expect(bnssProgress.translatedSections, 0);
      expect(bnssProgress.remainingSections, 531);

      expect(bsaProgress.totalSections, 170);
      expect(bsaProgress.translatedSections, 0);
      expect(bsaProgress.remainingSections, 170);

      final meta = offlineDataSource.metadata;
      expect(meta, isNotNull);
      expect(meta!['chapter_count'], 71);
      expect(meta['section_count'], 1059);
      expect(meta['source_database'], 'nyaya_mitra.db');
      expect((meta['payload_sha256'] as String).length, 64);
    });

    test(
      'BNS chapters include Chapter 16 and exact multi-heading groups',
      () async {
        final chapters = await offlineDataSource.getChapters('bns');
        final chNumbers = chapters.map((c) => c.chapterNumber).toList();
        expect(chNumbers, List<int>.generate(20, (i) => i + 1));
        expect(chNumbers, contains(16));

        final ch12 = await offlineDataSource.getChapterDetail(12, 'bns');
        expect(ch12.headingTe, 'ప్రజా ప్రశాంతత');
        expect(ch12.allSuppliedChapterNames, [
          'ప్రజా ప్రశాంతత',
          'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
        ]);
        expect(ch12.headingGroups.length, 2);
        expect(ch12.headingGroups[0].sectionNumbers, [198, 199, 200, 201, 202]);
        expect(ch12.headingGroups[1].sectionNumbers, [203, 204, 205]);

        for (final multiCh in [3, 4, 5, 6, 12, 17, 18, 19]) {
          final detail = chapters.firstWhere((c) => c.chapterNumber == multiCh);
          expect(detail.headingGroups.length, greaterThan(1));
        }
      },
    );

    test(
      'preserves IPC fields, previous/next links, and language rules across laws',
      () async {
        final repoBns = SectionRepository.offlineOnly(
          offlineDataSource: offlineDataSource,
        );
        expect(repoBns.isOfflineOnly, isTrue);

        final sec1 = await repoBns.getSectionDetail(1);
        expect(sec1.previousSectionNumber, isNull);
        expect(sec1.nextSectionNumber, 2);

        final sec325 = await repoBns.getSectionDetail(325);
        expect(sec325.ipcOriginal, '428429');
        expect(sec325.relatedIpcSections, ['428', '429']);
        expect(sec325.formattedIpcReferences, '428, 429');

        final sec358 = await repoBns.getSectionDetail(358);
        expect(sec358.previousSectionNumber, 357);
        expect(sec358.nextSectionNumber, isNull);

        final bnsTe = await repoBns.getSectionByLanguage(1, 'te');
        expect(bnsTe.isAvailableTelugu, isTrue);
        expect(bnsTe.isMissingTelugu, isFalse);

        final repoBnss = repoBns.withAct('bnss');
        final bnss1 = await repoBnss.getSectionDetail(1);
        expect(bnss1.headingEn, isNotEmpty);
        expect(bnss1.textEn, isNotEmpty);
        expect(bnss1.hasValidTelugu, isFalse);
        final bnss1Te = await repoBnss.getSectionByLanguage(1, 'te');
        expect(bnss1Te.isAvailableTelugu, isFalse);
        expect(bnss1Te.isMissingTelugu, isTrue);
        expect(bnss1Te.heading.trim(), isEmpty);
        expect(bnss1Te.text.trim(), isEmpty);

        final repoBsa = repoBns.withAct('bsa');
        final bsa170 = await repoBsa.getSectionDetail(170);
        expect(bsa170.previousSectionNumber, 169);
        expect(bsa170.nextSectionNumber, isNull);
        final bsa1Te = await repoBsa.getSectionByLanguage(1, 'te');
        expect(bsa1Te.isMissingTelugu, isTrue);
      },
    );

    test(
      'search preserves exact numeric, suffix numeric, text, and hidden keyword parity',
      () async {
        final repo = SectionRepository.offlineOnly(
          offlineDataSource: offlineDataSource,
        );

        final exact5 = await repo.getSections(search: '5');
        expect(exact5.total, 1);
        expect(exact5.sections.single.sectionNumber, 5);

        final ranked5 = await repo.searchRankedSections(
          search: '5',
          pageSize: 100,
        );
        expect(ranked5.sections.first.sectionNumber, 5);
        final suffixNums = ranked5.sections
            .map((s) => s.sectionNumber.toString())
            .toList();
        expect(suffixNums.indexOf('5'), 0);
        expect(suffixNums.indexOf('15'), lessThan(suffixNums.indexOf('25')));
        expect(suffixNums.indexOf('25'), lessThan(suffixNums.indexOf('325')));

        final murderResults = await repo.searchRankedSections(search: 'murder');
        expect(murderResults.total, greaterThan(0));
        expect(
          murderResults.sections.any((s) => s.sectionNumber == 103),
          isTrue,
        );

        final sec1 = await repo.getSectionDetail(1);
        if (sec1.keywords.isNotEmpty) {
          final kwMatch = await repo.searchRankedSections(
            search: sec1.keywords.first,
          );
          expect(kwMatch.sections.any((s) => s.sectionNumber == 1), isTrue);
        }
      },
    );

    test(
      'falls back to offline bundle when configured backend is unreachable, while keeping explicit ApiClient errors intact',
      () async {
        const testConfig = AppConfig(baseUrl: 'http://testserver:8000');

        final offlineErrorClient = MockClient((_) async {
          throw const SocketException('Backend unreachable');
        });

        final fallbackRepo = SectionRepository(
          apiClient: ApiClient(client: offlineErrorClient, config: testConfig),
          offlineDataSource: offlineDataSource,
          enableOfflineFallback: true,
        );

        final chapters = await fallbackRepo.getChapters();
        expect(chapters.length, 20);
        final sec103 = await fallbackRepo.getSectionDetail(103);
        expect(sec103.headingEn.toLowerCase(), contains('murder'));

        // Explicit ApiClient without fallback keeps throwing NetworkException cleanly
        final strictRepo = SectionRepository(
          apiClient: ApiClient(client: offlineErrorClient, config: testConfig),
          offlineDataSource: offlineDataSource,
        );
        expect(
          () => strictRepo.getChapters(),
          throwsA(isA<NetworkException>()),
        );

        // Authoritative 404 propagates even when offline fallback is enabled
        final notFoundClient = MockClient(
          (_) async => http.Response('{"detail": "Not found"}', 404),
        );
        final notFoundRepo = SectionRepository(
          apiClient: ApiClient(client: notFoundClient, config: testConfig),
          offlineDataSource: offlineDataSource,
          enableOfflineFallback: true,
        );
        expect(
          () => notFoundRepo.getSectionDetail(999),
          throwsA(isA<NotFoundException>()),
        );
      },
    );

    test(
      'AppConfig.tryFromEnvironment falls back to defaultApiBaseUrl without weakening HTTPS checks',
      () {
        expect(AppConfig.hasConfiguredEnvUrl, isFalse);
        expect(
          AppConfig.tryFromEnvironment()?.baseUrl,
          AppConfig.defaultApiBaseUrl,
        );
        expect(
          AppConfig.production().baseUrl,
          AppConfig.productionApiBaseUrl,
        );
        expect(
          () => AppConfig.production(
            overrideBaseUrl: 'http://insecure.example.com',
          ),
          throwsA(isA<ArgumentError>()),
        );
      },
    );

    test(
      'auth and client error responses never fall back to offline dataset',
      () async {
        final testConfig = AppConfig.development(
          overrideBaseUrl: 'https://api.nyayamitra.example',
        );
        for (final statusCode in [400, 401, 403, 422]) {
          final client = MockClient(
            (_) async => http.Response('{"detail": "Denied"}', statusCode),
          );
          final repo = SectionRepository(
            apiClient: ApiClient(client: client, config: testConfig),
            offlineDataSource: offlineDataSource,
            enableOfflineFallback: true,
          );
          await expectLater(
            () => repo.getChapters(),
            throwsA(isA<ApiException>()),
          );
          await expectLater(
            () => repo.getSectionDetail(103),
            throwsA(isA<ApiException>()),
          );
        }
      },
    );

    test(
      'corrupted or tampered offline bundles fail with controlled MalformedResponseException',
      () async {
        final corruptSource = OfflineLegalDataSource(
          assetLoader: (_) async =>
              ByteData.sublistView(Uint8List.fromList(<int>[1, 2, 3, 4, 5])),
        );
        await expectLater(
          () => corruptSource.getChapters('bns'),
          throwsA(
            isA<MalformedResponseException>().having(
              (e) => e.message,
              'message',
              'Unable to load or parse the offline legal dataset.',
            ),
          ),
        );

        final tamperedSource = OfflineLegalDataSource();
        expect(
          () => tamperedSource.loadFromDecodedMap({
            'metadata': {'chapter_count': 999, 'section_count': 1},
            'acts': {
              'bns': {
                'chapters': [
                  {
                    'chapter_number': '1',
                    'heading_en': 'Preliminary',
                    'total_sections': 1,
                  },
                ],
                'sections': [
                  {
                    'section_number': '1',
                    'chapter_number': '1',
                    'heading_en': 'Short title',
                    'text_en': 'Text',
                  },
                ],
              },
            },
          }),
          throwsA(isA<MalformedResponseException>()),
        );
      },
    );
  });
}
