import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// Editorial theme used by Nyaya Mitra authentication screens in both light
/// and dark appearances.
abstract final class AuthTheme {
  /// Muted brick red used for errors on light authentication screens.
  static const Color error = Color(0xFF9B3A32);

  /// Accessible coral-red used for errors on dark authentication screens.
  static const Color errorDark = Color(0xFFE07A70);

  static ThemeData get light => forBrightness(Brightness.light);

  static ThemeData forBrightness(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final errColor = isDark ? errorDark : error;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final defaultBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final focusGold = isDark
        ? AppColors.antiqueGoldLight
        : AppColors.antiqueGold;
    final secondaryText = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: w),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    const label = TextStyle(
      fontFamily: 'Inter',
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    return base.copyWith(
      scaffoldBackgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: border(defaultBorder),
        enabledBorder: border(defaultBorder),
        focusedBorder: border(focusGold, 1.6),
        errorBorder: border(errColor, 1.6),
        focusedErrorBorder: border(errColor, 1.6),
        labelStyle: TextStyle(color: secondaryText),
        hintStyle: TextStyle(
          color: secondaryText,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        floatingLabelStyle: TextStyle(
          color: isDark
              ? AppColors.antiqueGoldLight
              : AppColors.champagneGoldText,
        ),
        errorStyle: TextStyle(
          color: errColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: focusGold,
          foregroundColor: AppColors.legalNavy,
          disabledBackgroundColor: focusGold.withValues(alpha: 0.45),
          disabledForegroundColor: AppColors.legalNavy.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(52),
          shape: shape,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: surface,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.champagneBorder,
          ),
          shape: shape,
          textStyle: label.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark
              ? AppColors.antiqueGoldLight
              : AppColors.champagneGoldText,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
