import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../shared/widgets/pressable_scale.dart';

enum NavTone { normal, dark, disabled }

/// Muted brick red that sits with the navy and champagne palette.
const Color _disabledRed = Color(0xFF9B3A32);

class NavTones {
  const NavTones(this.previous, this.next);
  final NavTone previous;
  final NavTone next;
}

/// Colour logic for the Previous and Next buttons.
/// Explore: pass whether the neighbour is in another chapter.
/// Bookmarks: pass whether the neighbour is in another law.
NavTones computeNavTones({
  required bool hasPrevious,
  required bool hasNext,
  required bool previousCrosses,
  required bool nextCrosses,
}) {
  NavTone tone(bool has, bool crosses) => !has
      ? NavTone.disabled
      : crosses
      ? NavTone.dark
      : NavTone.normal;
  return NavTones(
    tone(hasPrevious, previousCrosses),
    tone(hasNext, nextCrosses),
  );
}

/// Two pill buttons placed in the content flow (not pinned).
class SectionNavButtons extends StatelessWidget {
  const SectionNavButtons({
    super.key,
    required this.tones,
    this.onPrevious,
    this.onNext,
  });

  final NavTones tones;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _Pill('Previous', tones.previous, false, onPrevious)),
        const SizedBox(width: 12),
        Expanded(child: _Pill('Next', tones.next, true, onNext)),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.tone, this.forward, this.onTap);
  final String label;
  final NavTone tone;
  final bool forward;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg, border) = switch (tone) {
      // Light mode: cream normally, dark on a crossing.
      // Dark mode is inverted: dark normally, light on a crossing.
      NavTone.normal =>
        isDark
            ? (
                AppColors.darkSurface,
                AppColors.darkTextPrimary,
                AppColors.darkBorder,
              )
            : (
                AppColors.champagneTint,
                AppColors.legalNavy,
                AppColors.champagneBorder,
              ),
      NavTone.dark =>
        isDark
            ? (
                AppColors.champagneTint,
                AppColors.legalNavy,
                AppColors.champagneBorder,
              )
            : (
                AppColors.legalNavyDeep,
                AppColors.ivory,
                AppColors.legalNavyDeep,
              ),
      NavTone.disabled => (_disabledRed, AppColors.white, _disabledRed),
    };
    final enabled = tone != NavTone.disabled && onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressableScale(
        onTap: enabled ? onTap : null,
        builder: (context, pressed) => AnimatedContainer(
          duration: AppMotion.press,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!forward) _arrow('\u2190', fg, pressed, -4),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  if (forward) _arrow('\u2192', fg, pressed, 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _arrow(String glyph, Color c, bool pressed, double dx) =>
      AnimatedSlide(
        duration: AppMotion.press,
        offset: Offset(pressed ? dx / 18 : 0, 0),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            glyph,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ),
      );
}
