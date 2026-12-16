import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';
import 'package:nyaya_mitra/core/network/api_client.dart';
import 'package:nyaya_mitra/features/bookmarks/controllers/bookmark_controller.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/history/controllers/history_controller.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/sections/models/legal_section.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Alphanumeric and Multi-Law Frontend Tests', () {
    const testConfig = AppConfig(baseUrl: 'http://testserver:8000');

    http.Response utf8Response(String body, int statusCode) {
      return http.Response.bytes(
        utf8.encode(body),
        statusCode,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }

    test('BnsSectionSummary parses alphanumeric section number', () {
      final json = {
        'section_number': '107A',
        'heading_en': 'Special Provision',
        'text_en': 'Statutory text...',
        'heading_te': 'ప్రత్యేక నిబంధన',
        'text_te': 'చట్టబద్ధమైన వచనం...',
        'translation_status': 'translated',
        'source': 'Official Gazette',
      };

      final summary = BnsSectionSummary.fromJson(json);
      expect(summary.sectionNumber, '107A');
      expect(summary.headingEn, 'Special Provision');
      expect(summary.hasValidTelugu, isTrue);

      final outJson = summary.toJson();
      expect(outJson['section_number'], '107A');
    });

    test('BnsSectionDetail parses alphanumeric section number', () {
      final json = {
        'section_number': '144A',
        'heading_en': 'Unlawful Assembly Weapon',
        'text_en': 'Text of provision 144A...',
        'heading_te': '',
        'text_te': '',
        'translation_status': 'not_translated',
        'source': 'India Code',
        'updated_at': '2026-11-04 12:00:00',
      };

      final detail = BnsSectionDetail.fromJson(json);
      expect(detail.sectionNumber, '144A');
      expect(detail.headingEn, 'Unlawful Assembly Weapon');
      expect(detail.updatedAt, '2026-11-04 12:00:00');
    });

    test('BnsLanguageSection parses alphanumeric section number', () {
      final json = {
        'section_number': '107A',
        'language': 'en',
        'heading': 'Special Provision Heading',
        'text': 'Special Provision Text',
      };

      final langSection = BnsLanguageSection.fromJson(json);
      expect(langSection.sectionNumber, '107A');
      expect(langSection.language, 'en');
      expect(langSection.heading, 'Special Provision Heading');
    });

    test('BookmarkedSection supports alphanumeric section number', () {
      final timestamp = DateTime.parse('2026-11-04T12:00:00.000Z');
      final bookmark = BookmarkedSection(
        sectionNumber: '107A',
        headingEn: 'Special Provision',
        headingTe: 'ప్రత్యేక నిబంధన',
        bookmarkedAt: timestamp,
      );

      final json = bookmark.toJson();
      expect(json['section_number'], '107A');

      final deserialized = BookmarkedSection.fromJson(json);
      expect(deserialized.sectionNumber, '107A');
      expect(deserialized.headingEn, 'Special Provision');
      expect(deserialized.hasTelugu, isTrue);
    });

    test('HistoryItem supports alphanumeric section number', () {
      final timestamp = DateTime.parse('2026-11-04T12:00:00.000Z');
      final historyItem = HistoryItem(
        sectionNumber: '144A',
        headingEn: 'Unlawful Assembly Weapon',
        headingTe: null,
        lastViewedAt: timestamp,
      );

      final json = historyItem.toJson();
      expect(json['section_number'], '144A');

      final deserialized = HistoryItem.fromJson(json);
      expect(deserialized.sectionNumber, '144A');
      expect(deserialized.headingEn, 'Unlawful Assembly Weapon');
    });

    test('BookmarkController handles alphanumeric section numbers', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = BookmarkController();
      await controller.initialize();

      expect(controller.isBookmarked('107A'), isFalse);

      final bookmark = BookmarkedSection(
        sectionNumber: '107A',
        headingEn: 'Alphanumeric Bookmark',
        bookmarkedAt: DateTime.now(),
      );

      await controller.addBookmark(bookmark);
      expect(controller.isBookmarked('107A'), isTrue);
      expect(
        controller.getBookmark('107A')?.headingEn,
        'Alphanumeric Bookmark',
      );

      await controller.removeBookmark('107A');
      expect(controller.isBookmarked('107A'), isFalse);
    });

    test(
      'HistoryController handles alphanumeric section numbers and deduplication',
      () async {
        SharedPreferences.setMockInitialValues({});
        final controller = HistoryController();
        await controller.initialize();

        final item1 = HistoryItem(
          sectionNumber: '107A',
          headingEn: 'Alphanumeric History',
          lastViewedAt: DateTime.now(),
        );

        await controller.recordVisit(item1);
        expect(controller.count, 1);
        expect(controller.getHistoryItem('107A'), isNotNull);

        // Re-visit moves to top
        final item2 = HistoryItem(
          sectionNumber: '107A',
          headingEn: 'Alphanumeric History Revisit',
          lastViewedAt: DateTime.now().add(const Duration(seconds: 1)),
        );
        await controller.recordVisit(item2);
        expect(controller.count, 1);
        expect(
          controller.history.first.headingEn,
          'Alphanumeric History Revisit',
        );
      },
    );

    test(
      'SectionRepository fetches alphanumeric section detail and language endpoint',
      () async {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/sections/107A') {
            return utf8Response('''
          {
            "section_number": "107A",
            "heading_en": "Special provision on theft",
            "text_en": "Text...",
            "heading_te": "ప్రత్యేక నిబంధన",
            "text_te": "వచనం...",
            "translation_status": "translated",
            "source": "India Code",
            "updated_at": "2026-11-04 12:00:00"
          }
          ''', 200);
          }
          if (request.url.path == '/sections/107A/language/en') {
            return utf8Response('''
          {
            "section_number": "107A",
            "language": "en",
            "heading": "Special provision on theft",
            "text": "Text..."
          }
          ''', 200);
          }
          return http.Response('Not Found', 404);
        });

        final apiClient = ApiClient(client: mockClient, config: testConfig);
        final repository = SectionRepository(apiClient: apiClient);

        final detail = await repository.getSectionDetail('107A');
        expect(detail.sectionNumber, '107A');
        expect(detail.headingEn, 'Special provision on theft');

        final langSection = await repository.getSectionByLanguage('107A', 'en');
        expect(langSection.sectionNumber, '107A');
        expect(langSection.language, 'en');
      },
    );

    test(
      'SectionRepository withAct sends act query parameter for non-BNS acts',
      () async {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/sections/1' &&
              request.url.queryParameters['act'] == 'bnss') {
            return utf8Response('''
          {
            "section_number": 1,
            "heading_en": "BNSS Short title",
            "text_en": "BNSS Text 1...",
            "heading_te": "బిఎన్ఎస్ఎస్ శీర్షిక",
            "text_te": "వచనం...",
            "translation_status": "translated",
            "source": "India Code - BNSS 2023",
            "updated_at": "2026-11-04 12:00:00"
          }
          ''', 200);
          }
          return http.Response('Not Found', 404);
        });

        final apiClient = ApiClient(client: mockClient, config: testConfig);
        final bnssRepository = SectionRepository(
          apiClient: apiClient,
        ).withAct('bnss');

        final detail = await bnssRepository.getSectionDetail(1);
        expect(detail.sectionNumber, 1);
        expect(detail.headingEn, 'BNSS Short title');
      },
    );
  });
}
