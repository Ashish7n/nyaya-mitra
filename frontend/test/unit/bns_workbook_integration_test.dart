import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/features/sections/models/legal_section.dart';
import 'package:nyaya_mitra/features/sections/models/chapter.dart';
import 'package:nyaya_mitra/features/sections/services/section_repository.dart';

void main() {
  group('BNS Workbook API Model Parsing', () {
    test('BnsSectionDetail parses all new workbook API fields accurately', () {
      final json = {
        'act_code': 'bns',
        'section_number': 325,
        'heading_en': 'Mischief by killing or maiming animal',
        'text_en': '325. Mischief by killing or maiming animal...',
        'heading_te':
            'జంతువులను కావాలని చంపడం లేదా అవి పనికిరాకుండా అంగవైకల్యం కలిగించడం.',
        'text_te': 'BNS సెక్షన్-325 – జంతువులను హింసించడం లేదా చంపడం...',
        'translation_status': 'translated',
        'chapter_number': '17',
        'source': 'DATA for BNS APP mainworkbook 05.12.2026.xlsx',
        'updated_at': '2026-12-04 16:01:07',
        'chapter_name_te': 'అరాచకాలు ',
        'chapter_heading_en': 'OF OFFENCES AGAINST PROPERTY',
        'chapter_heading_te': 'ఆస్తిపై నేరాలు',
        'keywords': ['Cruelty to Animals', 'జంతువులను హింసించడం'],
        'related_ipc_sections': ['428', '429'],
        'ipc_original': '428429',
        'is_new_provision': false,
        'previous_section_number': 324,
        'next_section_number': 326,
      };

      final detail = BnsSectionDetail.fromJson(json);

      expect(detail.sectionNumber, 325);
      expect(detail.chapterNumber, 17);
      expect(detail.chapterNameTe, 'అరాచకాలు ');
      expect(detail.chapterHeadingEn, 'OF OFFENCES AGAINST PROPERTY');
      expect(detail.chapterHeadingTe, 'ఆస్తిపై నేరాలు');
      expect(detail.resolvedChapterNameTe, 'అరాచకాలు ');
      expect(detail.keywords, ['Cruelty to Animals', 'జంతువులను హింసించడం']);
      expect(detail.relatedIpcSections, ['428', '429']);
      expect(detail.formattedIpcReferences, '428, 429');
      expect(detail.ipcOriginal, '428429');
      expect(detail.isNewProvision, isFalse);
      expect(detail.previousSectionNumber, 324);
      expect(detail.nextSectionNumber, 326);
      expect(detail.previousSection, 324);
      expect(detail.nextSection, 326);
    });

    test(
      'BnsSectionDetail also supports previous_section / next_section alias keys and new provision flag',
      () {
        final json = {
          'act_code': 'bns',
          'section_number': 48,
          'heading_en': 'Abetment outside India for offence in India',
          'text_en': '48. Full text...',
          'heading_te': '',
          'text_te': 'BNS సెక్షన్ 48 వచనం...',
          'translation_status': 'translated',
          'chapter_number': 4,
          'chapter_name_te': 'దుష్ప్రేరణ',
          'chapter_heading_en': 'OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT',
          'chapter_heading_te': 'దుష్ప్రేరణ',
          'keywords': ['BNS Section 48'],
          'related_ipc_sections': <String>[],
          'ipc_original': 'క్రొత్తగా చేర్చబడింది ',
          'is_new_provision': true,
          'previous_section': 47,
          'next_section': 49,
        };

        final detail = BnsSectionDetail.fromJson(json);

        expect(detail.hasTeluguHeading, isFalse);
        expect(detail.hasTeluguText, isTrue);
        expect(detail.isNewProvision, isTrue);
        expect(detail.hasRelatedIpc, isFalse);
        expect(detail.ipcOriginal, 'క్రొత్తగా చేర్చబడింది ');
        expect(detail.previousSection, 47);
        expect(detail.nextSection, 49);
      },
    );

    test(
      'BNSS and BSA responses with null or missing workbook fields parse safely',
      () {
        final bnssJson = {
          'act_code': 'bnss',
          'section_number': 1,
          'heading_en': 'Short title, extent and commencement',
          'text_en': '1. This Act may be called...',
          'heading_te': null,
          'text_te': null,
          'translation_status': 'not_translated',
          'chapter_number': '1',
          'chapter_name_te': null,
          'chapter_heading_en': 'PRELIMINARY',
          'chapter_heading_te': null,
          'keywords': null,
          'related_ipc_sections': null,
          'ipc_original': null,
          'is_new_provision': null,
          'previous_section_number': null,
          'next_section_number': 2,
        };

        final bnssDetail = BnsSectionDetail.fromJson(bnssJson);
        expect(bnssDetail.sectionNumber, 1);
        expect(bnssDetail.headingTe, '');
        expect(bnssDetail.textTe, '');
        expect(bnssDetail.chapterNameTe, '');
        expect(bnssDetail.chapterHeadingTe, isNull);
        expect(bnssDetail.keywords, isEmpty);
        expect(bnssDetail.relatedIpcSections, isEmpty);
        expect(bnssDetail.formattedIpcReferences, '');
        expect(bnssDetail.ipcOriginal, isNull);
        expect(bnssDetail.isNewProvision, isFalse);
        expect(bnssDetail.hasValidTelugu, isFalse);
        expect(bnssDetail.previousSectionNumber, isNull);
        expect(bnssDetail.nextSectionNumber, 2);

        // Minimal BSA summary payload missing all optional keys
        final bsaSummary = BnsSectionSummary.fromJson({
          'section_number': 1,
          'heading_en': 'Short title, application and commencement',
          'text_en': 'Full text...',
        });
        expect(bsaSummary.keywords, isEmpty);
        expect(bsaSummary.relatedIpcSections, isEmpty);
        expect(bsaSummary.chapterNameTe, '');
        expect(bsaSummary.isNewProvision, isFalse);
      },
    );

    test(
      'BnsSectionDetail handles Section 358 non-applicable IPC and Section 203 Chapter 12 sub-heading cleanly',
      () {
        final sec358 = BnsSectionDetail.fromJson({
          'act_code': 'bns',
          'section_number': 358,
          'heading_en': 'Repeal and savings',
          'text_en': '358. (1) The Indian Penal Code is hereby repealed...',
          'heading_te': 'రద్దు చేయట మరియు భద్రపరచుట.',
          'text_te': 'BNS సెక్షన్-358 వచనం...',
          'translation_status': 'translated',
          'chapter_number': '20',
          'chapter_name_te': 'రద్దు చేయట భద్రపరచుట ',
          'chapter_heading_en': 'REPEAL AND SAVINGS',
          'chapter_heading_te': 'రద్దు చేయట భద్రపరచుట ',
          'keywords': ['BNS SECTION 358 – Repeal and Saving'],
          'related_ipc_sections': <String>[],
          'ipc_original': 'వర్తించదు ',
          'is_new_provision': false,
          'previous_section_number': 357,
          'next_section_number': null,
        });

        expect(sec358.sectionNumber, 358);
        expect(sec358.hasRelatedIpc, isFalse);
        expect(sec358.formattedIpcReferences, '');
        expect(sec358.ipcOriginal, 'వర్తించదు ');
        expect(sec358.isNewProvision, isFalse);
        expect(sec358.chapterNameTe, 'రద్దు చేయట భద్రపరచుట ');
        expect(sec358.previousSectionNumber, 357);
        expect(sec358.nextSectionNumber, isNull);

        final sec203 = BnsSectionDetail.fromJson({
          'act_code': 'bns',
          'section_number': 203,
          'heading_en':
              'Public servant unlawfully buying or bidding for property',
          'text_en': '203. Whoever...',
          'heading_te': 'ప్రభుత్వ సేవకుడు అక్రమంగా ఆస్తి కొనడం...',
          'text_te': 'BNS సెక్షన్-203...',
          'translation_status': 'translated',
          'chapter_number': '12',
          'chapter_name_te': 'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
          'chapter_heading_en': 'OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS',
          'chapter_heading_te': 'ప్రజా ప్రశాంతత',
          'keywords': ['BNS Section 203'],
          'related_ipc_sections': ['169'],
          'ipc_original': '169',
          'is_new_provision': false,
          'previous_section_number': 202,
          'next_section_number': 204,
        });

        // Specific Telugu chapter heading takes precedence and stays untrimmed in model
        expect(sec203.chapterHeadingTe, 'ప్రజా ప్రశాంతత');
        expect(sec203.chapterNameTe, 'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ');
        expect(
          sec203.resolvedChapterNameTe,
          'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
        );
      },
    );

    test(
      'ChapterSummary and ChapterDetail parse 20-chapter structure, multi-heading groups, and untrimmed aliases',
      () {
        final listJson = {
          'act': 'bns',
          'total': 3,
          'chapters': [
            {
              'act_code': 'bns',
              'chapter_number': 12,
              'heading_en': 'OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS',
              'heading_te': 'ప్రజా ప్రశాంతత',
              'chapter_order': 12,
              'source': 'DATA for BNS APP mainworkbook 05.12.2026.xlsx',
              'chapter_number_supplied': 'అధ్యాయం-12',
              'chapter_name_aliases': [
                'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
              ],
              'all_supplied_chapter_names': [
                'ప్రజా ప్రశాంతత',
                'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
              ],
              'heading_groups': [
                {
                  'heading_te': 'ప్రజా ప్రశాంతత',
                  'is_primary': true,
                  'section_numbers': [198, 199, 200, 201, 202],
                },
                {
                  'heading_te': 'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
                  'is_primary': false,
                  'section_numbers': [203, 204, 205],
                },
              ],
            },
            {
              'act_code': 'bns',
              'chapter_number': 16,
              'heading_en': 'OF OFFENCES RELATING TO RELIGION',
              'heading_te': 'మతపరమైన నేరాలు',
              'chapter_order': 16,
              'chapter_number_supplied': 'అధ్యాయం-16',
              'chapter_name_aliases': <String>[],
              'all_supplied_chapter_names': ['మతపరమైన నేరాలు'],
              'heading_groups': [
                {
                  'heading_te': 'మతపరమైన నేరాలు',
                  'is_primary': true,
                  'section_numbers': [298, 299, 300, 301, 302],
                },
              ],
            },
            {
              'act_code': 'bns',
              'chapter_number': 17,
              'heading_en': 'OF OFFENCES AGAINST PROPERTY',
              'heading_te': 'ఆస్తిపై నేరాలు',
              'chapter_order': 17,
              'chapter_number_supplied': 'అధ్యాయం-17',
              'chapter_name_aliases': [
                'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ',
                'అరాచకాలు ',
                'అఘాయిత్యాలు ',
              ],
              'all_supplied_chapter_names': [
                'ఆస్తిపై నేరాలు',
                'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ',
                'అరాచకాలు ',
                'అఘాయిత్యాలు ',
              ],
            },
          ],
        };

        final response = ChaptersListResponse.fromJson(listJson);
        expect(response.total, 3);
        expect(response.chapters.map((c) => c.chapterNumber).toList(), [
          12,
          16,
          17,
        ]);
        expect(response.chapters[0].chapterNumberSupplied, 'అధ్యాయం-12');
        expect(response.chapters[0].chapterNameAliases, [
          'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
        ]);
        expect(response.chapters[0].additionalTeluguHeadings, [
          'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
        ]);
        expect(response.chapters[0].allSuppliedChapterNames.length, 2);
        expect(response.chapters[0].headingGroups.length, 2);
        expect(response.chapters[0].headingGroups[0].isPrimary, isTrue);
        expect(response.chapters[0].headingGroups[0].sectionNumbers, [
          198,
          199,
          200,
          201,
          202,
        ]);
        expect(response.chapters[0].headingGroups[1].isPrimary, isFalse);
        expect(
          response.chapters[0].headingGroups[1].headingTe,
          'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ',
        );
        expect(response.chapters[0].headingGroups[1].sectionNumbers, [
          203,
          204,
          205,
        ]);
        // Display title remains English only
        expect(
          response.chapters[0].displayTitle,
          'Chapter 12: OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS',
        );
        expect(response.chapters[1].chapterNumber, 16);
        expect(response.chapters[2].chapterNumber, 17);
        expect(response.chapters[2].additionalTeluguHeadings.length, 3);

        // BNSS/BSA null-safe chapter parsing
        final bnssChapter = ChapterSummary.fromJson({
          'act_code': 'bnss',
          'chapter_number': 1,
          'heading_en': 'PRELIMINARY',
          'heading_te': null,
          'chapter_number_supplied': null,
          'chapter_name_aliases': null,
          'all_supplied_chapter_names': null,
          'heading_groups': null,
        });
        expect(bnssChapter.headingTe, '');
        expect(bnssChapter.hasTeluguName, isFalse);
        expect(bnssChapter.chapterNumberSupplied, '');
        expect(bnssChapter.chapterNameAliases, isEmpty);
        expect(bnssChapter.allSuppliedChapterNames, isEmpty);
        expect(bnssChapter.headingGroups, isEmpty);

        // Collapsed section_range computed dynamically from heading_groups when absent
        expect(response.chapters[0].sectionRange, 'Sections 198–205');
        expect(response.chapters[0].totalSections, 8);
        expect(response.chapters[1].sectionRange, 'Sections 298–302');
        expect(response.chapters[1].totalSections, 5);
      },
    );

    test(
      'rankAndFilterSections prioritizes exact match, ascending numeric suffix matches, text matches, and isolates laws',
      () {
        const candidates = [
          BnsSectionSummary(
            actCode: 'bns',
            sectionNumber: 125,
            headingEn: 'Act endangering life',
            textEn: '',
            headingTe: '',
            textTe: '',
            translationStatus: 'translated',
          ),
          BnsSectionSummary(
            actCode: 'bnss',
            sectionNumber: 25,
            headingEn: 'BNSS section that must be filtered out',
            textEn: '',
            headingTe: '',
            textTe: '',
            translationStatus: 'not_translated',
          ),
          BnsSectionSummary(
            actCode: 'bns',
            sectionNumber: 50,
            headingEn: 'Text mentioning 25 years',
            textEn: 'Maximum 25 years',
            headingTe: '',
            textTe: '',
            translationStatus: 'translated',
          ),
          BnsSectionSummary(
            actCode: 'bns',
            sectionNumber: 325,
            headingEn: 'Mischief by killing animal',
            textEn: '',
            headingTe: '',
            textTe: '',
            translationStatus: 'translated',
          ),
          BnsSectionSummary(
            actCode: 'bns',
            sectionNumber: 25,
            headingEn: 'Exact section 25',
            textEn: '',
            headingTe: '',
            textTe: '',
            translationStatus: 'translated',
          ),
          BnsSectionSummary(
            actCode: 'bns',
            sectionNumber: 25,
            headingEn: 'Duplicate 25 should be removed',
            textEn: '',
            headingTe: '',
            textTe: '',
            translationStatus: 'translated',
          ),
        ];

        final ranked = rankAndFilterSections(candidates, '25', actCode: 'bns');
        expect(ranked.map((s) => s.sectionNumber).toList(), [25, 125, 325, 50]);
      },
    );
  });
}
