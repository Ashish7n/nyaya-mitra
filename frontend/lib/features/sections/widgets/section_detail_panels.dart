import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/law_metadata.dart';
import '../models/legal_section.dart';

/// Language selector pills (English / Telugu) for laws with Telugu statutory text.
class SectionLanguagePills extends StatelessWidget {
  const SectionLanguagePills({
    super.key,
    required this.act,
    required this.currentLanguage,
    required this.isLoading,
    required this.isDark,
    required this.onLanguageChanged,
  });

  final String act;
  final String currentLanguage;
  final bool isLoading;
  final bool isDark;
  final ValueChanged<String> onLanguageChanged;

  @override
  Widget build(BuildContext context) {
    if (!LawMetadata.forAct(act.toLowerCase()).hasTelugu) {
      return const SizedBox.shrink();
    }
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.champagneBorder;

    Widget pill(String code, String label) {
      final on = currentLanguage == code;
      return GestureDetector(
        key: Key('language_pill_$code'),
        onTap: isLoading ? null : () => onLanguageChanged(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOutCubic,
          width: 92,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on
                ? gold
                : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? gold : line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              color: on
                  ? (isDark ? AppColors.darkBackground : AppColors.legalNavy)
                  : (isDark ? AppColors.darkTextPrimary : AppColors.legalNavy),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        pill('en', 'English'),
        const SizedBox(height: 6),
        pill('te', 'తెలుగు'),
      ],
    );
  }
}

/// Related legacy statute reference panel (e.g., corresponding IPC sections).
class RelatedIpcPanel extends StatelessWidget {
  const RelatedIpcPanel({
    super.key,
    required this.act,
    required this.detail,
    required this.isDark,
  });

  final String act;
  final BnsSectionDetail detail;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final normalizedAct = act.toLowerCase();
    final refs = detail.relatedIpcSections
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final law = LawMetadata.forAct(normalizedAct).replacedAct;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      key: const Key('section_related_ipc_card'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: line),
          bottom: BorderSide(color: line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            normalizedAct == 'bns'
                ? 'RELATED IPC REFERENCE'
                : 'RELATED REFERENCE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: gold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            key: const Key('section_related_ipc_value'),
            '$law · ${refs.length == 1 ? 'Section' : 'Sections'} ${refs.join(', ')}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
            ),
          ),
        ],
      ),
    );
  }
}
