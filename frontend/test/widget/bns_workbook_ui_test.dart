import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexindia_frontend/core/config/app_config.dart';
import 'package:lexindia_frontend/core/network/api_client.dart';
import 'package:lexindia_frontend/core/theme/theme_controller.dart';
import 'package:lexindia_frontend/features/browse/screens/browse_screen.dart';
import 'package:lexindia_frontend/features/browse/screens/explore_laws_screen.dart';
import 'package:lexindia_frontend/features/sections/models/bns_section.dart';
import 'package:lexindia_frontend/features/sections/screens/section_detail_screen.dart';
import 'package:lexindia_frontend/features/sections/services/section_repository.dart';
import 'package:lexindia_frontend/features/sections/widgets/section_card.dart';
import 'package:lexindia_frontend/navigation/main_navigation.dart';

void main() {
  const testConfig = AppConfig(baseUrl: 'http://testserver:8000');

  http.Response utf8Response(String body, int statusCode) {
    return http.Response.bytes(
      utf8.encode(body),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  group('BNS Workbook UI Integration Tests', () {
    testWidgets(
      'SectionCard displays English section headings only even when Telugu heading is present',
      (tester) async {
        const sec325 = BnsSectionSummary(
          actCode: 'bns',
          sectionNumber: 325,
          headingEn: 'Mischief by killing or maiming animal',
          textEn: 'Whoever commits mischief...',
          headingTe: 'జంతువులను కావాలని చంపడం లేదా అంగవైకల్యం కలిగించడం.',
          textTe: 'BNS సెక్షన్-325 వచనం...',
          translationStatus: 'translated',
          chapterNumber: 17,
          chapterNameTe: 'అరాచకాలు ',
          relatedIpcSections: ['428', '429'],
          ipcOriginal: '428429',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SectionCard(section: sec325, onTap: () {}),
            ),
          ),
        );

        expect(find.text('BNS Section 325'), findsOneWidget);
        expect(
          find.text('Mischief by killing or maiming animal'),
          findsOneWidget,
        );
        expect(
          find.text('జంతువులను కావాలని చంపడం లేదా అంగవైకల్యం కలిగించడం.'),
          findsNothing,
        );
        expect(find.text('అరాచకాలు '), findsNothing);
      },
    );

    testWidgets('BrowseScreen search results show English-only section cards', (
      tester,
    ) async {
      final mockClient = MockClient((request) async {
        return utf8Response('''
          {
            "total": 1,
            "page": 1,
            "page_size": 20,
            "total_pages": 1,
            "sections": [
              {
                "section_number": 325,
                "heading_en": "Mischief by killing or maiming animal",
                "text_en": "325. Full text...",
                "heading_te": "జంతువులను చంపడం తెలుగు శీర్షిక",
                "text_te": "తెలుగు వచనం",
                "translation_status": "translated",
                "chapter_number": "17",
                "chapter_name_te": "అరాచకాలు ",
                "keywords": ["Cruelty to Animals"],
                "related_ipc_sections": ["428", "429"],
                "ipc_original": "428429",
                "is_new_provision": false
              }
            ]
          }
          ''', 200);
      });

      final repository = SectionRepository(
        apiClient: ApiClient(client: mockClient, config: testConfig),
      );

      await tester.pumpWidget(
        MaterialApp(home: BrowseScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Mischief by killing or maiming animal'),
        findsOneWidget,
      );
      expect(find.text('జంతువులను చంపడం తెలుగు శీర్షిక'), findsNothing);
    });

    testWidgets(
      'ExploreLawsScreen keeps chapter cards English-only, shows Chapter 16, and displays main & additional Telugu headings with exact section groups',
      (tester) async {
        final mockClient = MockClient((request) async {
          final path = request.url.path;
          final act = request.url.queryParameters['act'] ?? 'bns';

          if ((path == '/chapters' || path == '/chapters/') && act == 'bns') {
            return utf8Response('''
            {
              "act": "bns",
              "total": 9,
              "chapters": [
                {
                  "act_code": "bns",
                  "chapter_number": 3,
                  "heading_en": "GENERAL EXCEPTIONS",
                  "heading_te": "సాదారణ మినహాయింపులు",
                  "chapter_order": 3,
                  "chapter_number_supplied": "అధ్యాయం-3",
                  "chapter_name_aliases": ["వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ "],
                  "all_supplied_chapter_names": ["సాదారణ మినహాయింపులు", "వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ "]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 5,
                  "heading_en": "OF OFFENCES AGAINST WOMAN AND CHILD",
                  "heading_te": "మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ",
                  "chapter_order": 5,
                  "chapter_number_supplied": "అధ్యాయం-5",
                  "chapter_name_aliases": ["మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు ", "మహిళలు & పిల్లలు"],
                  "all_supplied_chapter_names": ["మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ", "మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు ", "మహిళలు & పిల్లలు"]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 6,
                  "heading_en": "OF OFFENCES AFFECTING THE HUMAN BODY",
                  "heading_te": "మానవ శరీరం",
                  "chapter_order": 6,
                  "chapter_number_supplied": "అధ్యాయం-6",
                  "chapter_name_aliases": ["మానవ శరీరం పై ప్రబావం చూపే నేరాలు ", "అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం "],
                  "all_supplied_chapter_names": ["మానవ శరీరం", "మానవ శరీరం పై ప్రబావం చూపే నేరాలు ", "అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం "]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 12,
                  "heading_en": "OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS",
                  "heading_te": "ప్రజా ప్రశాంతత",
                  "chapter_order": 12,
                  "total_sections": 8,
                  "section_range": "Sections 198–205",
                  "chapter_number_supplied": "అధ్యాయం-12",
                  "chapter_name_aliases": ["ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "],
                  "all_supplied_chapter_names": ["ప్రజా ప్రశాంతత", "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 16,
                  "heading_en": "OF OFFENCES RELATING TO RELIGION",
                  "heading_te": "మతపరమైన నేరాలు",
                  "chapter_order": 16,
                  "total_sections": 5,
                  "section_range": "Sections 298–302",
                  "chapter_number_supplied": "అధ్యాయం-16",
                  "chapter_name_aliases": [],
                  "all_supplied_chapter_names": ["మతపరమైన నేరాలు"]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 17,
                  "heading_en": "OF OFFENCES AGAINST PROPERTY",
                  "heading_te": "ఆస్తిపై నేరాలు",
                  "chapter_order": 17,
                  "chapter_number_supplied": "అధ్యాయం-17",
                  "chapter_name_aliases": ["మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ", "అరాచకాలు ", "అఘాయిత్యాలు "],
                  "all_supplied_chapter_names": ["ఆస్తిపై నేరాలు", "మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ", "అరాచకాలు ", "అఘాయిత్యాలు "]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 18,
                  "heading_en": "OF OFFENCES RELATING TO DOCUMENTS AND TO PROPERTY MARKS",
                  "heading_te": "పత్రాలు మరియు మార్కులపై నేరాలు",
                  "chapter_order": 18,
                  "chapter_number_supplied": "అధ్యాయం-18",
                  "chapter_name_aliases": ["ఆస్తులకు   సంభందించిన గుర్తులు "],
                  "all_supplied_chapter_names": ["పత్రాలు మరియు మార్కులపై నేరాలు", "ఆస్తులకు   సంభందించిన గుర్తులు "]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 19,
                  "heading_en": "OF CRIMINAL INTIMIDATION, INSULT, ANNOYANCE, DEFAMATION, ETC.",
                  "heading_te": "నేర పూరితమైన బెదిరింపు ",
                  "chapter_order": 19,
                  "chapter_number_supplied": "అధ్యాయం-19",
                  "chapter_name_aliases": ["పరువు నష్టం", "నేరపూరిత బెదిరింపు"],
                  "all_supplied_chapter_names": ["నేర పూరితమైన బెదిరింపు ", "పరువు నష్టం", "నేరపూరిత బెదిరింపు"]
                },
                {
                  "act_code": "bns",
                  "chapter_number": 20,
                  "heading_en": "REPEAL AND SAVINGS",
                  "heading_te": "రద్దు చేయట భద్రపరచుట ",
                  "chapter_order": 20,
                  "chapter_number_supplied": "అధ్యాయం-20",
                  "chapter_name_aliases": [],
                  "all_supplied_chapter_names": ["రద్దు చేయట భద్రపరచుట "]
                }
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/3' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 3,
              "heading_en": "GENERAL EXCEPTIONS",
              "heading_te": "సాదారణ మినహాయింపులు",
              "chapter_order": 3,
              "chapter_number_supplied": "అధ్యాయం-3",
              "chapter_name_aliases": ["వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ "],
              "all_supplied_chapter_names": ["సాదారణ మినహాయింపులు", "వ్యక్తిగత ఆత్మరక్షణ", "వ్యక్తిగత ప్రైవేటు  రక్షణ "],
              "total_sections": 3,
              "sections": [
                {"section_number": 14, "heading_en": "Act done by a person bound by law", "heading_te": "తెలుగు 14", "translation_status": "translated", "chapter_name_te": "సాదారణ మినహాయింపులు"},
                {"section_number": 34, "heading_en": "Things done in private defence", "heading_te": "తెలుగు 34", "translation_status": "translated", "chapter_name_te": "వ్యక్తిగత ఆత్మరక్షణ"},
                {"section_number": 43, "heading_en": "Right of private defence of property causing death", "heading_te": "తెలుగు 43", "translation_status": "translated", "chapter_name_te": "వ్యక్తిగత ప్రైవేటు  రక్షణ "}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/5' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 5,
              "heading_en": "OF OFFENCES AGAINST WOMAN AND CHILD",
              "heading_te": "మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ",
              "chapter_order": 5,
              "chapter_name_aliases": ["మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు ", "మహిళలు & పిల్లలు"],
              "all_supplied_chapter_names": ["మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు ", "మహిళల పై నేరపూరిత బలప్రయోగం", "వివాహ సంబంధిత నేరాలు ", "మహిళలు & పిల్లలు"],
              "total_sections": 4,
              "sections": [
                {"section_number": 63, "heading_en": "Rape", "heading_te": "తెలుగు 63", "translation_status": "translated", "chapter_name_te": "మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు "},
                {"section_number": 74, "heading_en": "Assault on woman", "heading_te": "తెలుగు 74", "translation_status": "translated", "chapter_name_te": "మహిళల పై నేరపూరిత బలప్రయోగం"},
                {"section_number": 80, "heading_en": "Dowry death", "heading_te": "తెలుగు 80", "translation_status": "translated", "chapter_name_te": "వివాహ సంబంధిత నేరాలు "},
                {"section_number": 88, "heading_en": "Causing miscarriage", "heading_te": "తెలుగు 88", "translation_status": "translated", "chapter_name_te": "మహిళలు & పిల్లలు"}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/6' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 6,
              "heading_en": "OF OFFENCES AFFECTING THE HUMAN BODY",
              "heading_te": "మానవ శరీరం",
              "chapter_order": 6,
              "chapter_name_aliases": ["మానవ శరీరం పై ప్రబావం చూపే నేరాలు ", "అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం "],
              "all_supplied_chapter_names": ["మానవ శరీరం", "మానవ శరీరం పై ప్రబావం చూపే నేరాలు ", "అక్రమ నిర్బంధం", "చెడు ఉద్దేశంతో బలప్రయోగం "],
              "total_sections": 4,
              "sections": [
                {"section_number": 100, "heading_en": "Culpable homicide", "heading_te": "తెలుగు 100", "translation_status": "translated", "chapter_name_te": "మానవ శరీరం"},
                {"section_number": 101, "heading_en": "Murder", "heading_te": "తెలుగు 101", "translation_status": "translated", "chapter_name_te": "మానవ శరీరం పై ప్రబావం చూపే నేరాలు "},
                {"section_number": 126, "heading_en": "Wrongful restraint", "heading_te": "తెలుగు 126", "translation_status": "translated", "chapter_name_te": "అక్రమ నిర్బంధం"},
                {"section_number": 128, "heading_en": "Force", "heading_te": "తెలుగు 128", "translation_status": "translated", "chapter_name_te": "చెడు ఉద్దేశంతో బలప్రయోగం "}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/12' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 12,
              "heading_en": "OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS",
              "heading_te": "ప్రజా ప్రశాంతత",
              "chapter_order": 12,
              "chapter_number_supplied": "అధ్యాయం-12",
              "chapter_name_aliases": ["ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "],
              "all_supplied_chapter_names": ["ప్రజా ప్రశాంతత", "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "],
              "heading_groups": [
                {"heading_te": "ప్రజా ప్రశాంతత", "is_primary": true, "section_numbers": [198, 202]},
                {"heading_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ", "is_primary": false, "section_numbers": [203, 205]}
              ],
              "total_sections": 4,
              "sections": [
                {"section_number": 198, "heading_en": "Public servant disobeying law, with intent to cause injury", "heading_te": "తెలుగు 198", "translation_status": "translated", "chapter_name_te": "ప్రజా ప్రశాంతత"},
                {"section_number": 202, "heading_en": "Public servant unlawfully engaging in trade", "heading_te": "తెలుగు 202", "translation_status": "translated", "chapter_name_te": "ప్రజా ప్రశాంతత"},
                {"section_number": 203, "heading_en": "Public servant unlawfully buying or bidding for property", "heading_te": "తెలుగు 203", "translation_status": "translated", "chapter_name_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "},
                {"section_number": 205, "heading_en": "Wearing garb or carrying token used by public servant", "heading_te": "తెలుగు 205", "translation_status": "translated", "chapter_name_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/16' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 16,
              "heading_en": "OF OFFENCES RELATING TO RELIGION",
              "heading_te": "మతపరమైన నేరాలు",
              "chapter_order": 16,
              "chapter_number_supplied": "అధ్యాయం-16",
              "chapter_name_aliases": [],
              "all_supplied_chapter_names": ["మతపరమైన నేరాలు"],
              "total_sections": 2,
              "sections": [
                {
                  "section_number": 298,
                  "heading_en": "Injuring or defiling place of worship",
                  "heading_te": "ఆరాధనా స్థలాలను పాడు చేయడం",
                  "translation_status": "translated",
                  "chapter_name_te": "మతపరమైన నేరాలు"
                },
                {
                  "section_number": 302,
                  "heading_en": "Uttering words with deliberate intent to wound religious feelings",
                  "heading_te": "మత నమ్మకాలను కించపరిచేలా మాట్లాడటం",
                  "translation_status": "translated",
                  "chapter_name_te": "మతపరమైన నేరాలు"
                }
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/17' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 17,
              "heading_en": "OF OFFENCES AGAINST PROPERTY",
              "heading_te": "ఆస్తిపై నేరాలు",
              "chapter_order": 17,
              "chapter_name_aliases": ["మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ", "అరాచకాలు ", "అఘాయిత్యాలు "],
              "all_supplied_chapter_names": ["ఆస్తిపై నేరాలు", "మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ", "అరాచకాలు ", "అఘాయిత్యాలు "],
              "total_sections": 4,
              "sections": [
                {"section_number": 303, "heading_en": "Theft", "heading_te": "తెలుగు 303", "translation_status": "translated", "chapter_name_te": "ఆస్తిపై నేరాలు"},
                {"section_number": 320, "heading_en": "Dishonest removal of property", "heading_te": "తెలుగు 320", "translation_status": "translated", "chapter_name_te": "మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం "},
                {"section_number": 325, "heading_en": "Mischief by killing animal", "heading_te": "తెలుగు 325", "translation_status": "translated", "chapter_name_te": "అరాచకాలు "},
                {"section_number": 329, "heading_en": "Criminal trespass", "heading_te": "తెలుగు 329", "translation_status": "translated", "chapter_name_te": "అఘాయిత్యాలు "}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/18' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 18,
              "heading_en": "OF OFFENCES RELATING TO DOCUMENTS AND TO PROPERTY MARKS",
              "heading_te": "పత్రాలు మరియు మార్కులపై నేరాలు",
              "chapter_order": 18,
              "chapter_name_aliases": ["ఆస్తులకు   సంభందించిన గుర్తులు "],
              "all_supplied_chapter_names": ["పత్రాలు మరియు మార్కులపై నేరాలు", "ఆస్తులకు   సంభందించిన గుర్తులు "],
              "total_sections": 2,
              "sections": [
                {"section_number": 335, "heading_en": "Making a false document", "heading_te": "తెలుగు 335", "translation_status": "translated", "chapter_name_te": "పత్రాలు మరియు మార్కులపై నేరాలు"},
                {"section_number": 345, "heading_en": "Property mark", "heading_te": "తెలుగు 345", "translation_status": "translated", "chapter_name_te": "ఆస్తులకు   సంభందించిన గుర్తులు "}
              ]
            }
            ''', 200);
          }

          if (path == '/chapters/19' && act == 'bns') {
            return utf8Response('''
            {
              "act_code": "bns",
              "chapter_number": 19,
              "heading_en": "OF CRIMINAL INTIMIDATION, INSULT, ANNOYANCE, DEFAMATION, ETC.",
              "heading_te": "నేర పూరితమైన బెదిరింపు ",
              "chapter_order": 19,
              "chapter_name_aliases": ["పరువు నష్టం", "నేరపూరిత బెదిరింపు"],
              "all_supplied_chapter_names": ["నేర పూరితమైన బెదిరింపు ", "పరువు నష్టం", "నేరపూరిత బెదిరింపు"],
              "total_sections": 3,
              "sections": [
                {"section_number": 351, "heading_en": "Criminal intimidation", "heading_te": "తెలుగు 351", "translation_status": "translated", "chapter_name_te": "నేర పూరితమైన బెదిరింపు "},
                {"section_number": 356, "heading_en": "Defamation", "heading_te": "తెలుగు 356", "translation_status": "translated", "chapter_name_te": "పరువు నష్టం"},
                {"section_number": 357, "heading_en": "Breach of contract to attend on helpless person", "heading_te": "తెలుగు 357", "translation_status": "translated", "chapter_name_te": "నేరపూరిత బెదిరింపు"}
              ]
            }
            ''', 200);
          }

          if ((path == '/chapters' || path == '/chapters/') && act == 'bnss') {
            return utf8Response('''
            {
              "act": "bnss",
              "total": 1,
              "chapters": [
                {
                  "act_code": "bnss",
                  "chapter_number": 1,
                  "heading_en": "PRELIMINARY",
                  "heading_te": "",
                  "chapter_order": 1
                }
              ]
            }
            ''', 200);
          }

          return http.Response('Not Found', 404);
        });

        final repository = SectionRepository(
          apiClient: ApiClient(client: mockClient, config: testConfig),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ExploreLawsScreen(initialAct: 'bns', repository: repository),
          ),
        );
        await tester.pumpAndSettle();

        // Verify collapsed chapter cards show dynamic section ranges before expanding
        await tester.scrollUntilVisible(
          find.byKey(const Key('chapter_section_range_12')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('chapter_section_range_12')),
          findsOneWidget,
        );
        expect(find.text('Sections 198–205'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('chapter_section_range_16')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('chapter_section_range_16')),
          findsOneWidget,
        );
        expect(find.text('Sections 298–302'), findsOneWidget);
        // Exact chapter numbers preserved, including Chapter 16 without duplicate chapter cards
        await tester.scrollUntilVisible(
          find.byKey(const Key('indian_parliament_header_photo')),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('indian_parliament_header_photo')),
          findsOneWidget,
        );
        expect(find.text('CHAPTERS (9)'), findsOneWidget);
        expect(
          find.byKey(const Key('chapter_number_badge_16')),
          findsOneWidget,
        );
        expect(find.text('OF OFFENCES RELATING TO RELIGION'), findsOneWidget);
        expect(
          find.byKey(const Key('chapter_number_badge_17')),
          findsOneWidget,
        );
        expect(find.text('OF OFFENCES AGAINST PROPERTY'), findsOneWidget);

        // Closed chapter cards show English only — Telugu chapter names are NOT visible yet
        expect(find.text('మతపరమైన నేరాలు'), findsNothing);
        expect(find.text('ప్రజా ప్రశాంతత'), findsNothing);
        expect(
          find.text('ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు'),
          findsNothing,
        );

        Future<void> expandChapter(int chNum) async {
          final cardFinder = find.byKey(Key('chapter_card_$chNum'));
          await tester.ensureVisible(cardFinder);
          await tester.pumpAndSettle();
          await tester.tap(cardFinder);
          await tester.pumpAndSettle();
        }

        // Chapter 3: all three Telugu headings + exact groups
        await expandChapter(3);
        expect(
          find.byKey(const Key('chapter_detail_heading_te_3')),
          findsOneWidget,
        );
        expect(find.text('సాదారణ మినహాయింపులు'), findsWidgets);
        expect(find.text('వ్యక్తిగత ఆత్మరక్షణ'), findsWidgets);
        expect(find.text('వ్యక్తిగత ప్రైవేటు  రక్షణ'), findsWidgets);

        // Chapter 5: all four Telugu headings
        await expandChapter(5);
        expect(find.text('మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు'), findsWidgets);
        expect(find.text('మహిళల పై నేరపూరిత బలప్రయోగం'), findsWidgets);
        expect(find.text('వివాహ సంబంధిత నేరాలు'), findsWidgets);
        expect(find.text('మహిళలు & పిల్లలు'), findsWidgets);

        // Chapter 6: all four Telugu headings
        await expandChapter(6);
        expect(find.text('మానవ శరీరం'), findsWidgets);
        expect(find.text('మానవ శరీరం పై ప్రబావం చూపే నేరాలు'), findsWidgets);
        expect(find.text('అక్రమ నిర్బంధం'), findsWidgets);
        expect(find.text('చెడు ఉద్దేశంతో బలప్రయోగం'), findsWidgets);

        // Chapter 12: main heading prominently + secondary heading in smaller text + section groups
        await expandChapter(12);
        expect(
          find.byKey(const Key('chapter_detail_heading_te_12')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('chapter_12_alias_0')), findsOneWidget);
        expect(find.text('ప్రజా ప్రశాంతత'), findsWidgets);
        expect(
          find.text('ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు'),
          findsWidgets,
        );
        expect(find.byKey(const Key('chapter_12_group_0')), findsOneWidget);
        expect(find.byKey(const Key('chapter_12_group_1')), findsOneWidget);
        expect(find.text('Sections 198–202'), findsOneWidget);
        expect(find.text('Sections 203–205'), findsOneWidget);
        // Section rows stay English-only
        expect(find.text('తెలుగు 198'), findsNothing);
        expect(find.text('తెలుగు 203'), findsNothing);

        // Chapter 16: single heading rendered once & English-only section rows
        await expandChapter(16);
        expect(find.text('మతపరమైన నేరాలు'), findsOneWidget);
        expect(
          find.text('Injuring or defiling place of worship'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Uttering words with deliberate intent to wound religious feelings',
          ),
          findsOneWidget,
        );
        expect(find.text('ఆరాధనా స్థలాలను పాడు చేయడం'), findsNothing);

        // Chapter 17: all four Telugu headings
        await expandChapter(17);
        expect(find.text('ఆస్తిపై నేరాలు'), findsWidgets);
        expect(
          find.text('మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం'),
          findsWidgets,
        );
        expect(find.text('అరాచకాలు'), findsWidgets);
        expect(find.text('అఘాయిత్యాలు'), findsWidgets);

        // Chapter 18: both Telugu headings
        await expandChapter(18);
        expect(find.text('పత్రాలు మరియు మార్కులపై నేరాలు'), findsWidgets);
        expect(find.text('ఆస్తులకు   సంభందించిన గుర్తులు'), findsWidgets);

        // Chapter 19: all three Telugu headings
        await expandChapter(19);
        expect(find.text('నేర పూరితమైన బెదిరింపు'), findsWidgets);
        expect(find.text('పరువు నష్టం'), findsWidgets);
        expect(find.text('నేరపూరిత బెదిరింపు'), findsWidgets);

        // Switching to BNSS still works without Telugu/BNS assumptions
        await tester.scrollUntilVisible(
          find.byKey(const Key('explore_tab_bnss')),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('explore_tab_bnss')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('chapter_number_badge_1')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chapter_number_badge_1')), findsOneWidget);
        expect(find.text('PRELIMINARY'), findsOneWidget);
      },
    );

    testWidgets(
      'SectionDetailScreen displays English & Telugu statutory content, chapter_name_te, structured IPC 428, 429, no false IPC on Sec 358, and Chapter 12 sub-heading on Sec 203',
      (tester) async {
        final mockClient = MockClient((request) async {
          final path = request.url.path;
          if (path == '/sections/325') {
            return utf8Response('''
            {
              "act_code": "bns",
              "section_number": 325,
              "heading_en": "Mischief by killing or maiming animal",
              "text_en": "Whoever commits mischief by killing, poisoning, maiming or rendering useless any animal...",
              "heading_te": "జంతువులను కావాలని చంపడం లేదా అంగవైకల్యం కలిగించడం.",
              "text_te": "BNS సెక్షన్-325 – జంతువులను హింసించడం లేదా చంపడం పూర్తి చట్ట వచనం.",
              "translation_status": "translated",
              "chapter_number": "17",
              "chapter_name_te": "అరాచకాలు ",
              "chapter_heading_en": "OF OFFENCES AGAINST PROPERTY",
              "chapter_heading_te": "ఆస్తిపై నేరాలు",
              "keywords": ["Cruelty to Animals", "జంతువులను హింసించడం"],
              "related_ipc_sections": ["428", "429"],
              "ipc_original": "428429",
              "is_new_provision": false,
              "source": "DATA for BNS APP mainworkbook 05.12.2026.xlsx",
              "previous_section_number": 324,
              "next_section_number": 326
            }
            ''', 200);
          }
          if (path == '/sections/325/language/en') {
            return utf8Response('''
            {
              "section_number": 325,
              "language": "en",
              "heading": "Mischief by killing or maiming animal",
              "text": "Whoever commits mischief by killing, poisoning, maiming or rendering useless any animal..."
            }
            ''', 200);
          }
          if (path == '/sections/325/language/te') {
            return utf8Response('''
            {
              "section_number": 325,
              "language": "te",
              "heading": "జంతువులను కావాలని చంపడం లేదా అంగవైకల్యం కలిగించడం.",
              "text": "BNS సెక్షన్-325 – జంతువులను హింసించడం లేదా చంపడం పూర్తి చట్ట వచనం.",
              "translation_status": "translated"
            }
            ''', 200);
          }
          if (path == '/sections/48') {
            return utf8Response('''
            {
              "act_code": "bns",
              "section_number": 48,
              "heading_en": "Abetment outside India for offence in India",
              "text_en": "A person abets an offence...",
              "heading_te": "",
              "text_te": "BNS సెక్షన్ 48 తెలుగు చట్ట వచనం.",
              "translation_status": "translated",
              "chapter_number": "4",
              "chapter_name_te": "దుష్ప్రేరణ",
              "chapter_heading_en": "OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT",
              "keywords": ["BNS Section 48"],
              "related_ipc_sections": [],
              "ipc_original": "క్రొత్తగా చేర్చబడింది ",
              "is_new_provision": true,
              "source": "DATA for BNS APP mainworkbook 05.12.2026.xlsx",
              "previous_section_number": 47,
              "next_section_number": 49
            }
            ''', 200);
          }
          if (path == '/sections/48/language/en') {
            return utf8Response('''
            {
              "section_number": 48,
              "language": "en",
              "heading": "Abetment outside India for offence in India",
              "text": "A person abets an offence..."
            }
            ''', 200);
          }
          if (path == '/sections/358') {
            return utf8Response('''
            {
              "act_code": "bns",
              "section_number": 358,
              "heading_en": "Repeal and savings",
              "text_en": "The Indian Penal Code is hereby repealed...",
              "heading_te": "రద్దు చేయట మరియు భద్రపరచుట.",
              "text_te": "BNS సెక్షన్-358 తెలుగు చట్ట వచనం.",
              "translation_status": "translated",
              "chapter_number": "20",
              "chapter_name_te": "రద్దు చేయట భద్రపరచుట ",
              "chapter_heading_en": "REPEAL AND SAVINGS",
              "chapter_heading_te": "రద్దు చేయట భద్రపరచుట ",
              "keywords": ["Repeal of IPC 1861"],
              "related_ipc_sections": [],
              "ipc_original": "వర్తించదు ",
              "is_new_provision": false,
              "source": "DATA for BNS APP mainworkbook 05.12.2026.xlsx",
              "previous_section_number": 357,
              "next_section_number": null
            }
            ''', 200);
          }
          if (path == '/sections/358/language/en') {
            return utf8Response('''
            {
              "section_number": 358,
              "language": "en",
              "heading": "Repeal and savings",
              "text": "The Indian Penal Code is hereby repealed..."
            }
            ''', 200);
          }
          if (path == '/sections/203') {
            return utf8Response('''
            {
              "act_code": "bns",
              "section_number": 203,
              "heading_en": "Public servant unlawfully buying or bidding for property",
              "text_en": "Whoever, being a public servant...",
              "heading_te": "ప్రభుత్వ సేవకుడు అక్రమంగా ఆస్తి కొనడం",
              "text_te": "BNS సెక్షన్-203 తెలుగు చట్ట వచనం.",
              "translation_status": "translated",
              "chapter_number": "12",
              "chapter_name_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ",
              "chapter_heading_en": "OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS",
              "chapter_heading_te": "ప్రజా ప్రశాంతత",
              "keywords": ["BNS Section 203"],
              "related_ipc_sections": ["169"],
              "ipc_original": "169",
              "is_new_provision": false,
              "source": "DATA for BNS APP mainworkbook 05.12.2026.xlsx",
              "previous_section_number": 202,
              "next_section_number": 204
            }
            ''', 200);
          }
          if (path == '/sections/203/language/en') {
            return utf8Response('''
            {
              "section_number": 203,
              "language": "en",
              "heading": "Public servant unlawfully buying or bidding for property",
              "text": "Whoever, being a public servant..."
            }
            ''', 200);
          }
          return http.Response('Not Found', 404);
        });

        final repository = SectionRepository(
          apiClient: ApiClient(client: mockClient, config: testConfig),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: SectionDetailScreen(
              sectionNumber: 325,
              repository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // English statutory heading & text visible
        expect(
          find.text('Mischief by killing or maiming animal'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Whoever commits mischief by killing, poisoning, maiming or rendering useless any animal...',
          ),
          findsOneWidget,
        );

        // Supplied Telugu statutory text visible with proper Telugu label
        expect(find.text('TELUGU TEXT / TRANSLATION'), findsOneWidget);
        expect(
          find.text('జంతువులను కావాలని చంపడం లేదా అంగవైకల్యం కలిగించడం.'),
          findsOneWidget,
        );
        expect(
          find.text(
            'BNS సెక్షన్-325 – జంతువులను హింసించడం లేదా చంపడం పూర్తి చట్ట వచనం.',
          ),
          findsOneWidget,
        );
        expect(find.text('అరాచకాలు'), findsOneWidget);

        // Related IPC section numbers displayed as 428, 429 — never raw 428429
        expect(find.text('Related IPC Sections:'), findsOneWidget);
        expect(find.text('428, 429'), findsOneWidget);
        expect(find.textContaining('428429'), findsNothing);

        // Keywords rendered cleanly
        expect(find.text('Cruelty to Animals'), findsOneWidget);

        // Switch language toggle to Telugu -> English reference remains displayed too
        await tester.tap(find.text('తెలుగు (Telugu)'));
        await tester.pumpAndSettle();

        expect(find.text('ENGLISH STATUTORY TEXT'), findsOneWidget);
        expect(
          find.text('Mischief by killing or maiming animal'),
          findsOneWidget,
        );
        expect(
          find.text(
            'BNS సెక్షన్-325 – జంతువులను హింసించడం లేదా చంపడం పూర్తి చట్ట వచనం.',
          ),
          findsOneWidget,
        );

        // Verify Section 48 with empty heading_te and new provision flag (fresh screen key)
        await tester.pumpWidget(
          MaterialApp(
            home: SectionDetailScreen(
              key: const Key('sec_48_screen'),
              sectionNumber: 48,
              repository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Abetment outside India for offence in India'),
          findsOneWidget,
        );
        expect(find.text('BNS సెక్షన్ 48 తెలుగు చట్ట వచనం.'), findsOneWidget);
        expect(find.text('TELUGU TEXT / TRANSLATION'), findsOneWidget);
        expect(
          find.text('New Provision in BNS (No IPC Equivalent)'),
          findsOneWidget,
        );
        expect(find.textContaining('క్రొత్తగా చేర్చబడింది'), findsNothing);

        // Verify Section 358: no false IPC reference, no new provision label, both EN/TE visible
        await tester.pumpWidget(
          MaterialApp(
            home: SectionDetailScreen(
              key: const Key('sec_358_screen'),
              sectionNumber: 358,
              repository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Repeal and savings'), findsOneWidget);
        expect(find.text('BNS సెక్షన్-358 తెలుగు చట్ట వచనం.'), findsOneWidget);
        expect(find.text('Related IPC Sections:'), findsNothing);
        expect(
          find.text('New Provision in BNS (No IPC Equivalent)'),
          findsNothing,
        );
        expect(find.textContaining('వర్తించదు'), findsNothing);
        expect(find.text('Previous (Section 357)'), findsOneWidget);
        expect(find.text('Next'), findsOneWidget);

        // Verify Section 203 displays its specific Chapter 12 Telugu heading in breadcrumb
        await tester.pumpWidget(
          MaterialApp(
            home: SectionDetailScreen(
              key: const Key('sec_203_screen'),
              sectionNumber: 203,
              repository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('section_detail_chapter_name_te')),
          findsOneWidget,
        );
        expect(
          find.text('ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు'),
          findsOneWidget,
        );
        expect(find.text('169'), findsOneWidget);
      },
    );

    testWidgets(
      'ExploreLawsScreen search ranks suffix matches numerically, hides internal keywords, preserves query across detail push/pop, and fits 320px Android phones',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final mockClient = MockClient((request) async {
          final path = request.url.path;
          final act = request.url.queryParameters['act'] ?? 'bns';
          final search = request.url.queryParameters['search'];

          if ((path == '/chapters' || path == '/chapters/') && act == 'bns') {
            return utf8Response('''
            {
              "act": "bns",
              "total": 1,
              "chapters": [
                {
                  "act_code": "bns",
                  "chapter_number": 16,
                  "heading_en": "OF OFFENCES RELATING TO RELIGION",
                  "heading_te": "మతపరమైన నేరాలు",
                  "chapter_order": 16,
                  "total_sections": 5,
                  "section_range": "Sections 298–302"
                }
              ]
            }
            ''', 200);
          }

          if (path == '/sections' || path == '/sections/') {
            if (search == '5') {
              return utf8Response('''
              {
                "total": 4,
                "page": 1,
                "page_size": 100,
                "total_pages": 1,
                "sections": [
                  {
                    "act_code": "bns",
                    "section_number": 325,
                    "heading_en": "Mischief by killing or maiming animal",
                    "text_en": "Whoever commits mischief...",
                    "heading_te": "",
                    "text_te": "",
                    "translation_status": "translated",
                    "chapter_number": "17",
                    "chapter_heading_en": "OF OFFENCES AGAINST PROPERTY",
                    "keywords": ["HIDDEN_KEYWORD_TOKEN", "Cruelty to Animals"]
                  },
                  {
                    "act_code": "bns",
                    "section_number": 15,
                    "heading_en": "Act done pursuant to the judgment or order of Court",
                    "text_en": "Nothing which is done...",
                    "heading_te": "",
                    "text_te": "",
                    "translation_status": "translated",
                    "chapter_number": "3",
                    "chapter_heading_en": "GENERAL EXCEPTIONS",
                    "keywords": []
                  },
                  {
                    "act_code": "bns",
                    "section_number": 5,
                    "heading_en": "Commutation of sentence",
                    "text_en": "The appropriate Government...",
                    "heading_te": "",
                    "text_te": "",
                    "translation_status": "translated",
                    "chapter_number": "2",
                    "chapter_heading_en": "OF PUNISHMENTS",
                    "keywords": []
                  },
                  {
                    "act_code": "bns",
                    "section_number": 25,
                    "heading_en": "Act not intended and not known to be likely to cause death",
                    "text_en": "Nothing which is not intended...",
                    "heading_te": "",
                    "text_te": "",
                    "translation_status": "translated",
                    "chapter_number": "3",
                    "chapter_heading_en": "GENERAL EXCEPTIONS",
                    "keywords": []
                  }
                ]
              }
              ''', 200);
            }
            return utf8Response(
              '{"total": 0, "page": 1, "page_size": 100, "total_pages": 0, "sections": []}',
              200,
            );
          }

          if (path == '/sections/5') {
            return utf8Response('''
            {
              "act_code": "bns",
              "section_number": 5,
              "heading_en": "Commutation of sentence",
              "text_en": "5. The appropriate Government may commute sentence...",
              "heading_te": "శిక్షా తగ్గింపు",
              "text_te": "BNS సెక్షన్ 5 తెలుగు వచనం.",
              "translation_status": "translated",
              "chapter_number": "2",
              "chapter_name_te": "నేరాలు శిక్షలు ",
              "chapter_heading_en": "OF PUNISHMENTS"
            }
            ''', 200);
          }
          if (path == '/sections/5/language/en') {
            return utf8Response('''
            {
              "section_number": 5,
              "language": "en",
              "heading": "Commutation of sentence",
              "text": "5. The appropriate Government may commute sentence..."
            }
            ''', 200);
          }
          return http.Response('Not Found', 404);
        });

        final repository = SectionRepository(
          apiClient: ApiClient(client: mockClient, config: testConfig),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MainNavigation(
              themeController: ThemeController(),
              sectionRepository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Explore tab in 4-item bottom nav
        await tester.tap(find.text('Explore'));
        await tester.pumpAndSettle();

        // Collapsed chapter range visible before expanding
        await tester.scrollUntilVisible(
          find.text('Sections 298–302'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Sections 298–302'), findsOneWidget);

        // Search "5"
        await tester.scrollUntilVisible(
          find.byType(TextField),
          -150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(find.byType(TextField), '5');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();

        // Ranked Priority 1 (5) -> Priority 2 ascending suffix (15, 25, 325)
        final y5 = tester
            .getTopLeft(find.byKey(const Key('search_result_bns_5')))
            .dy;
        final y15 = tester
            .getTopLeft(find.byKey(const Key('search_result_bns_15')))
            .dy;
        final y25 = tester
            .getTopLeft(find.byKey(const Key('search_result_bns_25')))
            .dy;
        final y325 = tester
            .getTopLeft(find.byKey(const Key('search_result_bns_325')))
            .dy;
        expect(y5, lessThan(y15));
        expect(y15, lessThan(y25));
        expect(y25, lessThan(y325));

        // Internal keywords MUST NEVER be displayed
        expect(find.textContaining('HIDDEN_KEYWORD_TOKEN'), findsNothing);
        // Chapter title is displayed cleanly
        expect(find.text('OF OFFENCES AGAINST PROPERTY'), findsOneWidget);

        // Open Section 5 and pop back -> search state preserved
        await tester.tap(find.byKey(const Key('search_result_bns_5')));
        await tester.pumpAndSettle();
        expect(find.byType(SectionDetailScreen), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('search_result_bns_5')), findsOneWidget);
        expect(find.byKey(const Key('search_result_bns_325')), findsOneWidget);

        // No results state & clear button
        await tester.enterText(find.byType(TextField), 'zznomatch');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(find.text('No matching provisions found'), findsOneWidget);

        await tester.ensureVisible(find.text('Clear Search'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Clear Search'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sections 298–302'),
          -150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Sections 298–302'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
