import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import 'google_web_sign_in_button_stub.dart'
    if (dart.library.js_interop) 'google_web_sign_in_button_web.dart';

/// Computes the integer pixel width for Google's GIS button within [maxWidth].
///
/// Google Identity Services caps rendered button width at 400 CSS pixels.
/// For bounded containers under 400px, the available width is used without
/// forcing a minimum larger than the container so narrow layouts never overflow.
double computeGoogleWebButtonWidth(double maxWidth) {
  if (!maxWidth.isFinite || maxWidth <= 0) return 320.0;
  final available = maxWidth.floorToDouble();
  if (available <= 0) return 1.0;
  if (available >= 200.0) {
    return available.clamp(200.0, 400.0).toDouble();
  }
  return available;
}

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
    _subscribe(widget.accountController);
  }

  @override
  void didUpdateWidget(covariant GoogleWebSignInButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountController != widget.accountController) {
      _tokenSub?.cancel();
      _errorSub?.cancel();
      _subscribe(widget.accountController);
    }
  }

  void _subscribe(AccountController controller) {
    _tokenSub = controller.webIdTokenEvents.listen(_onToken);
    _errorSub = controller.webErrorEvents.listen(_onError);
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = computeGoogleWebButtonWidth(constraints.maxWidth);
        if (widget.accountController.isBusy) {
          return Center(
            child: SizedBox(
              height: 44,
              width: targetWidth,
              child: FilledButton.icon(
                onPressed: null,
                style: FilledButton.styleFrom(
                  minimumSize: Size(targetWidth, 44),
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
            ),
          );
        }

        return buildPlatformWebGoogleSignInButton(
          ensureInitialized:
              widget.accountController.ensureWebGoogleInitialized,
          isDark: isDark,
          width: targetWidth,
          preferContinueLabel: widget.preferContinueLabel,
        );
      },
    );
  }
}
