import 'package:flutter/material.dart';

/// Centralized Premium Editorial palette for Nyaya Mitra.
/// Driven directly by the warm ivory, deep midnight navy, and dimensional
/// burnished champagne-gold publication aesthetic.
abstract class AppColors {
  // Core Brand Colors
  static const Color legalNavy = Color(0xFF14243B);
  static const Color legalNavyDeep = Color(0xFF0F1C30);
  static const Color legalNavyElevated = Color(0xFF1C304F);
  static const Color ivory = Color(0xFFFBF8F1);
  static const Color warmCreamCanvas = Color(0xFFF5EFE4);
  static const Color antiqueGold = Color(0xFFB58B3B);
  static const Color antiqueGoldLight = Color(0xFFD4AF37);
  static const Color white = Color(0xFFFFFFFF);
  static const Color bodyText = Color(0xFF2D3849);

  // Light Mode Editorial Surfaces & Text
  static const Color lightBackground = warmCreamCanvas;
  static const Color lightSurface = Color(0xFFFDFBF6);
  static const Color lightSurfaceVariant = Color(0xFFF4ECDC);
  static const Color lightTextPrimary = legalNavy;
  static const Color lightTextSecondary = Color(0xFF535D6C);
  static const Color lightTextMuted = Color(0xFF7B7468);
  static const Color lightBorder = Color(0xFFE7DEC9);
  static const Color lightDivider = Color(0xFFEADEC9);

  // Dark Mode Surfaces & Text
  static const Color darkBackground = Color(0xFF0C1726);
  static const Color darkSurface = Color(0xFF14253F);
  static const Color darkSurfaceVariant = Color(0xFF1B3152);
  static const Color darkTextPrimary = Color(0xFFE5EDF6);
  static const Color darkTextSecondary = Color(0xFFA5B5C8);
  static const Color darkTextMuted = Color(0xFF718295);
  static const Color darkBorder = Color(0xFF263D5C);
  static const Color darkDivider = Color(0xFF1E3350);

  // Reference-Matched Champagne, Cream-Gold & Scrim Accents
  static const Color champagneGoldText = Color(0xFF916722);
  static const Color champagneGoldSolid = Color(0xFFAC7E34);
  static const Color champagneGoldBright = Color(0xFFC5964C);
  static const Color champagneGoldDeep = Color(0xFF966924);
  static const Color champagneCreamPill = Color(0xFFEFE1C4);
  static const Color champagneCreamPillDeep = Color(0xFFE4CC9E);
  static const Color editorialCream = Color(0xFFFAF5EA);
  static const Color editorialPanelFooter = Color(0xFFF6EEDF);
  static const Color sunkenSurfaceLight = Color(0xFFF5F0E5);
  static const Color subtleOutlineLight = Color(0xFFE7DEC9);
  static const Color champagneTint = Color(0xFFF3E9D4);
  static const Color champagneTintDark = Color(0xFF233858);
  static const Color champagneBorder = Color(0xFFDEC89E);
  static const Color softShadowLight = Color(0x1214243B);
  static const Color softShadowDark = Color(0x38000000);

  // Review highlights: restrained overlays on the editorial card surface.
  static const Color reviewAddedLight = Color(0xFF27623E);
  static const Color reviewAddedDark = Color(0xFF8FD4AA);
  static const Color reviewRemovedDark = Color(0xFFF2B6A8);

  // Functional & Semantic States
  static const Color statusSuccess = Color(0xFF15803D);
  static const Color statusWarning = Color(0xFFB45309);
  static const Color statusError = Color(0xFFB91C1C);

  /// The one red for every destructive action and error.
  static const Color danger = Color(0xFF9B3A32);
  static const Color statusInfo = Color(0xFF1D4ED8);

  /// Dimensional opaque champagne-gold linear gradient matching selected pills & CTAs.
  static const LinearGradient richGoldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [champagneGoldBright, champagneGoldSolid, champagneGoldDeep],
    stops: [0.0, 0.55, 1.0],
  );

  /// Warm sand-gold pill gradient for chapter indices and emblem badges.
  static const LinearGradient warmSandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [champagneCreamPill, champagneCreamPillDeep],
  );

  /// Soft ambient elevation for warm paper cards.
  static List<BoxShadow> editorialShadows(bool isDark) => isDark
      ? const [
          BoxShadow(
            color: softShadowDark,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x0E14243B),
            blurRadius: 18,
            spreadRadius: -3,
            offset: Offset(0, 6),
          ),
          BoxShadow(
            color: Color(0x0814243B),
            blurRadius: 5,
            offset: Offset(0, 1.5),
          ),
        ];
}
