import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../controllers/account_controller.dart';
import '../screens/email_login_screen.dart';
import '../screens/register_screen.dart';
import 'google_web_sign_in_button.dart';
import '../../../core/theme/app_motion.dart';

/// Profile view shown when the user is browsing as a Guest.
class ProfileGuestView extends StatelessWidget {
  const ProfileGuestView({
    super.key,
    required this.accountController,
    required this.onGoogleSignIn,
  });

  final AccountController accountController;
  final VoidCallback onGoogleSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final busy = accountController.isBusy;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: gold,
                child: const Text(
                  'G',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.legalNavy,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Guest',
                      key: const Key('profile_guest_label'),
                      style: AppTypography.legislationHeadline(
                        context,
                        color: ink,
                      ).copyWith(fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'GUEST ACCESS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: gold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Text(
              'Guest access lets you read every law, search and save bookmarks on this device. Creating an account is optional, and your bookmarks and reading history stay on this device.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: sub,
                height: 1.6,
              ),
            ),
          ),
          if (accountController.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              accountController.errorMessage!,
              key: const Key('settings_account_error'),
              style: const TextStyle(color: Color(0xFF9B3A32), fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('settings_register_button'),
            onPressed: busy
                ? null
                : () => Navigator.of(context).push(
                    SmoothPageRoute(
                      builder: (_) =>
                          RegisterScreen(accountController: accountController),
                    ),
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: AppColors.legalNavy,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Create account',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (accountController.usesWebSignInButton)
            GoogleWebSignInButton(
              accountController: accountController,
              onIdToken: (idToken) async {
                await accountController.signInWithWebIdToken(idToken);
              },
            )
          else
            OutlinedButton(
              key: const Key('settings_google_signin_button'),
              onPressed: busy ? null : onGoogleSignIn,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                accountController.state == AccountAuthState.signingIn
                    ? 'Signing in...'
                    : 'Continue with Google',
              ),
            ),
          const SizedBox(height: 12),
          TextButton(
            key: const Key('settings_email_signin_button'),
            onPressed: busy
                ? null
                : () => Navigator.of(context).push(
                    SmoothPageRoute(
                      builder: (_) => EmailLoginScreen(
                        accountController: accountController,
                      ),
                    ),
                  ),
            child: const Text('Login with Email'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('guest_logout_button'),
            onPressed: busy
                ? null
                : () async {
                    await accountController.exitGuestMode();
                    if (!context.mounted) return;
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Log Out'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
