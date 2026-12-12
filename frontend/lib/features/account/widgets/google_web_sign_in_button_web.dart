import 'package:flutter/material.dart';
import 'package:google_sign_in_web/web_only.dart' as web_only;

import '../../../core/theme/app_colors.dart';

/// Renders the official Google Identity Services (GIS) button on Flutter Web
/// after ensuring [GoogleSignIn.instance.initialize] completed with `clientId`.
Widget buildPlatformWebGoogleSignInButton({
  required Future<void> Function() ensureInitialized,
  required bool isDark,
  bool preferContinueLabel = true,
}) {
  return _WebGisButtonHost(
    ensureInitialized: ensureInitialized,
    isDark: isDark,
    preferContinueLabel: preferContinueLabel,
  );
}

class _WebGisButtonHost extends StatefulWidget {
  final Future<void> Function() ensureInitialized;
  final bool isDark;
  final bool preferContinueLabel;

  const _WebGisButtonHost({
    required this.ensureInitialized,
    required this.isDark,
    required this.preferContinueLabel,
  });

  @override
  State<_WebGisButtonHost> createState() => _WebGisButtonHostState();
}

class _WebGisButtonHostState extends State<_WebGisButtonHost> {
  late final Future<void> _initFuture;

  @override
  void initState() {
    super.initState();
    _initFuture = widget.ensureInitialized();
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.statusError.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              'Unable to initialize Google Sign-In on Web: ${snapshot.error}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.statusError,
              ),
            ),
          );
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text(
                  'Preparing Google Sign-In...',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth.clamp(220.0, 380.0).toDouble()
                : 320.0;
            return SizedBox(
              height: 44,
              width: double.infinity,
              child: Center(
                child: web_only.renderButton(
                  configuration: web_only.GSIButtonConfiguration(
                    theme: widget.isDark
                        ? web_only.GSIButtonTheme.filledBlack
                        : web_only.GSIButtonTheme.outline,
                    size: web_only.GSIButtonSize.large,
                    shape: web_only.GSIButtonShape.pill,
                    text: widget.preferContinueLabel
                        ? web_only.GSIButtonText.continueWith
                        : web_only.GSIButtonText.signinWith,
                    minimumWidth: maxWidth,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
