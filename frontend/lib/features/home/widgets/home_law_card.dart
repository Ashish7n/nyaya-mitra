import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/pressable_scale.dart';
import '../../sections/models/law_metadata.dart';

/// Approved Home law card: identical layout for every law, blue shades in
/// light mode, cream shades in dark mode, gold edge on the left.
class HomeLawCard extends StatelessWidget {
  const HomeLawCard({
    super.key,
    required this.law,
    required this.shade,
    required this.onTap,
  });

  final LawMetadata law;
  final int shade; // 0 BNS, 1 BNSS, 2 BSA
  final VoidCallback onTap;

  static const _light = [
    Color(0xFF1C304F),
    Color(0xFF233858),
    Color(0xFF263D5C),
  ];
  static const _dark = [
    Color(0xFFF3E9D4),
    Color(0xFFEFE1C4),
    Color(0xFFE4CC9E),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = (isDark ? _dark : _light)[shade];
    final main = isDark ? AppColors.legalNavy : AppColors.ivory;
    final meta = isDark
        ? AppColors.lightTextSecondary
        : const Color(0xFFDCE2EC);
    final accent = isDark ? const Color(0xFF916722) : AppColors.ivory;
    const font = AppTypography.displaySerifFamily;
    TextStyle s(double size, FontWeight w, Color c, [double? h]) => TextStyle(
      fontFamily: font,
      fontSize: size,
      fontWeight: w,
      color: c,
      height: h,
    );

    return PressableScale(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      builder: (context, pressed) => Container(
        key: Key('home_law_card_${law.actCode}'),
        constraints: const BoxConstraints(minHeight: 216),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(26, 22, 22, 22),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: const Border(
            left: BorderSide(color: AppColors.antiqueGold, width: 4),
          ),
        ),
        child: IntrinsicHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(law.shortName, style: s(30, FontWeight.w900, main)),
                  Text('2023', style: s(13, FontWeight.w600, meta)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                law.officialTitle,
                style: s(15, FontWeight.w700, main, 1.35),
              ),
              const SizedBox(height: 6),
              Text(
                'Replaces ${law.replacedAct}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: s(13, FontWeight.w400, meta),
              ),
              const Spacer(),
              Text(
                '${law.totalChapters} chapters · ${law.totalSections} sections',
                style: s(13, FontWeight.w400, meta),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'EXPLORE LAW',
                    style: TextStyle(
                      fontFamily: font,
                      fontSize: 12,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                  AnimatedPadding(
                    duration: const Duration(milliseconds: 120),
                    padding: EdgeInsets.only(left: pressed ? 10 : 6),
                    child: Text(
                      '\u2192',
                      style: TextStyle(
                        fontFamily: font,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
