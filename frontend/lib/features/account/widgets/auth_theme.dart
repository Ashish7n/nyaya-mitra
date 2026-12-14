import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// Light theme used by every authentication screen, whatever the device or
/// app theme. Fields and buttons follow the approved Nyaya Mitra look.
abstract final class AuthTheme {
  /// Muted brick red used for errors on authentication screens.
  static const Color error = Color(0xFF9B3A32);

  static ThemeData get light {
    final base = AppTheme.lightTheme;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: w),
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const label = TextStyle(
      fontFamily: 'Inter',
      fontSize: 16,
      fontWeight: FontWeight.w800,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.lightBackground,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: border(AppColors.lightBorder),
        enabledBorder: border(AppColors.lightBorder),
        focusedBorder: border(AppColors.antiqueGold, 1.6),
        errorBorder: border(error, 1.6),
        focusedErrorBorder: border(error, 1.6),
        labelStyle: const TextStyle(color: AppColors.lightTextSecondary),
        floatingLabelStyle: const TextStyle(color: AppColors.champagneGoldText),
        errorStyle: const TextStyle(
          color: error,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.antiqueGold,
          foregroundColor: AppColors.legalNavy,
          disabledBackgroundColor: AppColors.antiqueGold.withValues(alpha: 0.45),
          disabledForegroundColor: AppColors.legalNavy.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(52),
          shape: shape,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.lightSurface,
          foregroundColor: AppColors.legalNavy,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AppColors.champagneBorder),
          shape: shape,
          textStyle: label.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.champagneGoldText,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
