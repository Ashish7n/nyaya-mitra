import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../sections/models/law_metadata.dart';

/// Segmented sliding selector for switching between BNS, BNSS, and BSA.
class SegmentedLawSelector extends StatelessWidget {
  const SegmentedLawSelector({
    super.key,
    required this.selectedAct,
    required this.isDark,
    required this.onSelectLaw,
  });

  final String selectedAct;
  final bool isDark;
  final ValueChanged<String> onSelectLaw;

  @override
  Widget build(BuildContext context) {
    const laws = LawMetadata.allLaws;
    final activeIdx = laws.indexWhere((l) => l.actCode == selectedAct);
    final selectedIdx = activeIdx < 0 ? 0 : activeIdx;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.champagneBorder,
          width: 0.9,
        ),
        boxShadow: isDark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x1614243B),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / laws.length;

          return SizedBox(
            height: 44,
            child: Stack(
              children: [
                for (int sep = 1; sep < laws.length; sep++)
                  Positioned(
                    left: segmentWidth * sep - 0.5,
                    top: 11,
                    bottom: 11,
                    child: Container(
                      width: 1,
                      color: isDark
                          ? AppColors.darkDivider
                          : AppColors.subtleOutlineLight,
                    ),
                  ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubic,
                  left: segmentWidth * selectedIdx,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: Container(
                    key: const Key('explore_tab_indicator'),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.antiqueGold,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: isDark
                          ? const []
                          : const [
                              BoxShadow(
                                color: Color(0x38966924),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (int i = 0; i < laws.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: laws[i].actCode == selectedAct,
                          label: '${laws[i].shortName} law tab',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: Key('explore_tab_${laws[i].actCode}'),
                              onTap: () => onSelectLaw(laws[i].actCode),
                              borderRadius: BorderRadius.circular(10),
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                  style: TextStyle(
                                    fontFamily: AppTypography.bodySerifFamily,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                    color: laws[i].actCode == selectedAct
                                        ? (isDark
                                              ? AppColors.darkBackground
                                              : AppColors.white)
                                        : (isDark
                                              ? AppColors.darkTextPrimary
                                              : AppColors.legalNavy),
                                    fontFamilyFallback:
                                        AppTypography.editorialSerifFallbacks,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(laws[i].shortName),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
