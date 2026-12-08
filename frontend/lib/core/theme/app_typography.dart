import 'package:flutter/material.dart';

/// Typography configuration for Nyaya Mitra (LexIndia-AI).
/// Couples bundled PlayfairDisplay / Lora editorial serif faces for headings
/// and statutory titles with bundled NotoSansTelugu for guaranteed Telugu coverage.
abstract class AppTypography {
  static const String displaySerifFamily = 'PlayfairDisplay';
  static const String bodySerifFamily = 'Lora';
  static const String teluguFamily = 'NotoSansTelugu';

  static const List<String> fontFallbacks = [
    teluguFamily,
    'Noto Sans Telugu',
    'Nirmala UI',
    'Gautami',
    'Segoe UI',
    'Roboto',
    'sans-serif',
  ];

  static const List<String> editorialSerifFallbacks = [
    displaySerifFamily,
    bodySerifFamily,
    teluguFamily,
    'Georgia',
    'Noto Serif',
    'Times New Roman',
    'serif',
  ];

  /// Style helper for Telugu statutory headings and chapter group titles.
  static TextStyle teluguHeading(
    BuildContext context, {
    bool isPrimary = true,
    Color? color,
  }) {
    final theme = Theme.of(context);
    final base = isPrimary ? theme.textTheme.titleMedium : theme.textTheme.bodySmall;
    return (base ?? const TextStyle()).copyWith(
      fontFamily: teluguFamily,
      fontSize: isPrimary ? 16.5 : 13,
      fontWeight: isPrimary ? FontWeight.w700 : FontWeight.w400,
      height: 1.48,
      color: color,
      fontFamilyFallback: fontFallbacks,
    );
  }

  /// Brand identity header typography ("Nyaya Mitra").
  static TextStyle brandTitle(BuildContext context, {Color? color}) {
    return TextStyle(
      fontFamily: displaySerifFamily,
      fontSize: 18.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
      height: 1.15,
      color: color,
      fontFamilyFallback: editorialSerifFallbacks,
    );
  }

  /// Large editorial serif display heading ("Explore Laws", "My Bookmarks").
  static TextStyle editorialTitle(BuildContext context, {Color? color}) {
    final theme = Theme.of(context);
    return (theme.textTheme.headlineMedium ?? const TextStyle()).copyWith(
      fontFamily: displaySerifFamily,
      fontSize: 31,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.45,
      height: 1.12,
      color: color,
      fontFamilyFallback: editorialSerifFallbacks,
    );
  }

  /// Authoritative serif title for the selected Legislation Panel headline.
  static TextStyle legislationHeadline(BuildContext context, {Color? color}) {
    final theme = Theme.of(context);
    return (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
      fontFamily: displaySerifFamily,
      fontSize: 20.5,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.25,
      height: 1.2,
      color: color,
      fontFamilyFallback: editorialSerifFallbacks,
    );
  }

  /// Serif heading for chapter cards and section titles in bookmarks.
  static TextStyle editorialSerifHeading(
    BuildContext context, {
    double fontSize = 15.5,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: bodySerifFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: -0.1,
      height: 1.3,
      color: color,
      fontFamilyFallback: editorialSerifFallbacks,
    );
  }

  static TextTheme textTheme(Color textPrimary, Color textSecondary) {
    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: displaySerifFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.2,
        color: textPrimary,
        fontFamilyFallback: editorialSerifFallbacks,
      ),
      headlineMedium: TextStyle(
        fontFamily: displaySerifFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.25,
        color: textPrimary,
        fontFamilyFallback: editorialSerifFallbacks,
      ),
      headlineSmall: TextStyle(
        fontFamily: bodySerifFamily,
        fontSize: 18.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.32,
        color: textPrimary,
        fontFamilyFallback: editorialSerifFallbacks,
      ),
      titleLarge: TextStyle(
        fontFamily: bodySerifFamily,
        fontSize: 17.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        height: 1.35,
        color: textPrimary,
        fontFamilyFallback: editorialSerifFallbacks,
      ),
      titleMedium: TextStyle(
        fontFamily: bodySerifFamily,
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        height: 1.38,
        color: textPrimary,
        fontFamilyFallback: editorialSerifFallbacks,
      ),
      titleSmall: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.38,
        color: textSecondary,
        fontFamilyFallback: fontFallbacks,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.6,
        letterSpacing: 0.1,
        color: textPrimary,
        fontFamilyFallback: fontFallbacks,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        letterSpacing: 0.1,
        color: textPrimary,
        fontFamilyFallback: fontFallbacks,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        letterSpacing: 0.15,
        color: textSecondary,
        fontFamilyFallback: fontFallbacks,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: textPrimary,
        fontFamilyFallback: fontFallbacks,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.25,
        color: textSecondary,
        fontFamilyFallback: fontFallbacks,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
        color: textSecondary,
        fontFamilyFallback: fontFallbacks,
      ),
    );
  }
}
