import 'package:flutter/material.dart';

/// Stub builder for non-Web platforms (Android uses native Credential Manager).
Widget buildPlatformWebGoogleSignInButton({
  required Future<void> Function() ensureInitialized,
  required bool isDark,
  required double width,
  bool preferContinueLabel = true,
}) {
  return const SizedBox.shrink();
}
