import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

enum SnackKind { success, error, warning, info }

/// One look for every message: light ivory card, navy text and a coloured
/// icon for the kind of message. Identical in light and dark themes.
abstract final class AppSnack {
  static const Color _brick = Color(0xFF9B3A32);

  static void show(
    BuildContext context,
    String message, {
    SnackKind kind = SnackKind.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final (icon, color) = switch (kind) {
      SnackKind.success => (
        Icons.check_circle_outline_rounded,
        AppColors.statusSuccess,
      ),
      SnackKind.error => (Icons.error_outline_rounded, _brick),
      SnackKind.warning => (
        Icons.warning_amber_rounded,
        AppColors.champagneGoldText,
      ),
      SnackKind.info => (Icons.info_outline_rounded, AppColors.legalNavy),
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.ivory,
          elevation: 3,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.champagneBorder),
          ),
          duration: Duration(seconds: kind == SnackKind.error ? 6 : 4),
          action: actionLabel == null
              ? null
              : SnackBarAction(
                  label: actionLabel,
                  textColor: AppColors.champagneGoldText,
                  onPressed: onAction ?? () {},
                ),
          content: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontFamily: AppTypography.displaySerifFamily,
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: AppColors.legalNavy,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
