import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import 'google_web_sign_in_button_stub.dart'
    if (dart.library.js_interop) 'google_web_sign_in_button_web.dart';

/// Displays the Google Identity Services button on Flutter Web and forwards
/// verified ID tokens only to the currently active route.
class GoogleWebSignInButton extends StatefulWidget {
  final AccountController accountController;
  final Future<void> Function(String idToken) onIdToken;
  final bool enabled;
  final bool preferContinueLabel;
  final String busyLabel;

  const GoogleWebSignInButton({
    super.key,
    required this.accountController,
    required this.onIdToken,
    this.enabled = true,
    this.preferContinueLabel = true,
    this.busyLabel = 'Signing in...',
  });

  @override
  State<GoogleWebSignInButton> createState() => _GoogleWebSignInButtonState();
}

class _GoogleWebSignInButtonState extends State<GoogleWebSignInButton> {
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<String>? _errorSub;

  @override
  void initState() {
    super.initState();
    _tokenSub = widget.accountController.webIdTokenEvents.listen(_onToken);
    _errorSub = widget.accountController.webErrorEvents.listen(_onError);
  }

  @override
  void dispose() {
    _tokenSub?.cancel();
    _errorSub?.cancel();
    super.dispose();
  }

  bool get _isActiveRoute => ModalRoute.of(context)?.isCurrent ?? true;

  Future<void> _onToken(String idToken) async {
    if (!mounted || !widget.enabled || !_isActiveRoute) return;
    if (widget.accountController.isBusy) return;
    await widget.onIdToken(idToken);
  }

  void _onError(String message) {
    if (!mounted || !widget.enabled || !_isActiveRoute) return;
    widget.accountController.reportWebSignInError(message);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.accountController.isBusy) {
      return SizedBox(
        height: 46,
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: null,
          style: FilledButton.styleFrom(
            backgroundColor: isDark
                ? AppColors.antiqueGoldLight
                : AppColors.legalNavy,
          ),
          icon: const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          label: Text(widget.busyLabel),
        ),
      );
    }

    return buildPlatformWebGoogleSignInButton(
      ensureInitialized: widget.accountController.ensureWebGoogleInitialized,
      isDark: isDark,
      preferContinueLabel: widget.preferContinueLabel,
    );
  }
}
