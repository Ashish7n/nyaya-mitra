import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../controllers/account_controller.dart';
import 'google_web_sign_in_button.dart';

/// Shared Editorial scaffold wrapper for Nyaya Mitra account/auth screens.
class AuthScreenShell extends StatelessWidget {
  final String appBarTitle;
  final String headline;
  final String subtitle;
  final List<Widget> children;

  const AuthScreenShell({
    super.key,
    required this.appBarTitle,
    required this.headline,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Scaffold(
      appBar: AppBar(
        title: Text(appBarTitle),
        foregroundColor: ink,
        iconTheme: IconThemeData(color: ink),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    headline,
                    style: AppTypography.legislationHeadline(
                      context,
                      color: ink,
                    ).copyWith(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: sub,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial status/error message box for authentication screens.
class AuthBannerMessage extends StatelessWidget {
  final String message;
  final bool isError;
  final bool isSuccess;
  final Widget? action;

  const AuthBannerMessage({
    super.key,
    required this.message,
    this.isError = false,
    this.isSuccess = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isError
        ? AppColors.statusError
        : (isSuccess
              ? AppColors.statusSuccess
              : (isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold));
    final textColor = isError
        ? AppColors.statusError
        : (isDark ? AppColors.darkTextPrimary : AppColors.legalNavy);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : (isSuccess
                          ? Icons.check_circle_outline_rounded
                          : Icons.info_outline_rounded),
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: action!),
          ],
        ],
      ),
    );
  }
}

/// Renders the existing Google Sign-In option cleanly alongside email auth screens.
class AuthGoogleOptionSection extends StatelessWidget {
  final AccountController accountController;
  final Key? buttonKey;
  final VoidCallback onSignedIn;

  const AuthGoogleOptionSection({
    super.key,
    required this.accountController,
    this.buttonKey,
    required this.onSignedIn,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: Divider(color: line)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR CONTINUE WITH',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: sub,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Expanded(child: Divider(color: line)),
          ],
        ),
        const SizedBox(height: 16),
        if (accountController.usesWebSignInButton)
          GoogleWebSignInButton(
            accountController: accountController,
            onIdToken: (idToken) async {
              final ok = await accountController.signInWithWebIdToken(idToken);
              if (ok) onSignedIn();
            },
          )
        else
          OutlinedButton.icon(
            key: buttonKey,
            onPressed: accountController.isBusy
                ? null
                : () async {
                    final ok = await accountController.signInWithGoogle();
                    if (ok) onSignedIn();
                  },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Continue with Google'),
          ),
      ],
    );
  }
}
