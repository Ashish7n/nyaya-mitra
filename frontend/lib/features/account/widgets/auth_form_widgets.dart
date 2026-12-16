import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_typography.dart';
import '../controllers/account_controller.dart';
import 'auth_theme.dart';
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
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    return Theme(
      data: AuthTheme.forBrightness(brightness),
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Scaffold(
            backgroundColor: isDark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            body: SafeArea(
              child: Column(
                children: [
                  _AuthHeader(title: headline, subtitle: subtitle),
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: _AuthEntrance(
                            child: DefaultTextStyle.merge(
                              style: theme.textTheme.bodyMedium!,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: children,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Back arrow, Nyaya Mitra brand row, page title and subtitle with a hairline.
class _AuthHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _AuthHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(canPop ? 12 : 24, 8, 24, 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canPop)
            IconButton(
              key: const Key('auth_back_button'),
              tooltip: 'Back',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Text(
                '\u2190',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              onPressed: () => Navigator.of(context).maybePop(),
            )
          else
            const SizedBox(height: 12),
          Padding(
            padding: EdgeInsets.only(left: canPop ? 12 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ShaderMask(
                      shaderCallback: (b) =>
                          AppColors.richGoldGradient.createShader(b),
                      child: const Icon(
                        Icons.balance_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Nyaya Mitra',
                      style: AppTypography.brandTitle(context, color: ink),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: AppTypography.legislationHeadline(
                    context,
                    color: ink,
                  ).copyWith(fontSize: 28, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 14, height: 1.5, color: sub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Form content fades and rises in once when a screen opens.
class _AuthEntrance extends StatefulWidget {
  final Widget child;

  const _AuthEntrance({required this.child});

  @override
  State<_AuthEntrance> createState() => _AuthEntranceState();
}

class _AuthEntranceState extends State<_AuthEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(parent: _c, curve: AppMotion.enter);
    return FadeTransition(
      opacity: t,
      child: SlideTransition(
        position: t.drive(
          Tween(begin: const Offset(0, 0.03), end: Offset.zero),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Eye icon for password fields; the glyph cross-fades when it changes.
class PasswordVisibilityIcon extends StatelessWidget {
  final bool obscured;

  const PasswordVisibilityIcon({super.key, required this.obscured});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.icon,
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: Icon(
        obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        key: ValueKey(obscured),
      ),
    );
  }
}

/// Messages ease in instead of popping in.
class _Appear extends StatelessWidget {
  final Widget child;

  const _Appear({required this.child});

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 8),
          child: child,
        ),
      ),
      child: child,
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
    final errAccent = isDark ? AuthTheme.errorDark : AuthTheme.error;
    final accent = isError
        ? errAccent
        : (isSuccess
              ? AppColors.statusSuccess
              : (isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold));
    final textColor = isError
        ? errAccent
        : (isDark ? AppColors.darkTextPrimary : AppColors.legalNavy);

    return _Appear(
      child: Container(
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
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Continue with Google'),
          ),
      ],
    );
  }
}
