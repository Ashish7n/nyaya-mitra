import '../../../shared/widgets/app_snack.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/typewriter_text.dart';
import '../../../shared/widgets/nyaya_logo.dart';
import '../controllers/account_controller.dart';
import '../widgets/google_web_sign_in_button.dart';
import 'email_login_screen.dart';
import 'register_screen.dart';

/// First-launch Welcome screen. Always light, as designed.
/// Signing in is handled by the existing [AccountController]; the startup
/// gate moves on to the app when the controller becomes registered.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.accountController,
    required this.onGuest,
    this.handoff,
  });

  final AccountController accountController;
  final VoidCallback onGuest;

  /// Set while the launch sequence hands over to this screen.
  final WelcomeHandoff? handoff;

  static const _font = AppTypography.displaySerifFamily;

  /// Fades a group in during the launch hand-off; outside of it, falls back to
  /// the screen's usual [Reveal].
  Widget _stage(int order, double start, Widget child) {
    final h = handoff;
    if (h == null) return Reveal(order: order, child: child);
    return AnimatedBuilder(
      animation: h.reveal,
      builder: (context, _) {
        final t = Curves.easeOut.transform(
          ((h.reveal.value - start) / 0.4).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
        );
      },
    );
  }

  Future<void> _google(BuildContext context) async {
    final ok = await accountController.signInWithGoogle();
    if (!context.mounted) return;
    _outcome(context, ok);
  }

  void _outcome(BuildContext context, bool ok) {
    final error = accountController.errorMessage;
    if (ok || error == null) return;
    AppSnack.show(context, error, kind: SnackKind.error);
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.lightTheme,
      child: Builder(
        builder: (context) => Scaffold(
          key: const Key('welcome_screen'),
          backgroundColor: AppColors.lightBackground,
          body: SafeArea(
            child: ListenableBuilder(
              listenable: accountController,
              builder: (context, _) => Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: c.maxHeight),
                          child: Center(child: _top(context)),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                    child: _stage(
                      3,
                      0.65,
                      _actions(context, accountController.isBusy),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _top(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stage(
          0,
          0,
          SizedBox(
            height: 110,
            width: double.infinity,
            child: ExcludeSemantics(
              child: CustomPaint(painter: _CourthousePainter()),
            ),
          ),
        ),
        handoff == null ? Reveal(order: 1, child: _brand()) : _brand(),
        const SizedBox(height: 18),
        _stage(2, 0.5, _features()),
      ],
    );
  }

  Widget _brand() {
    final h = handoff;
    Widget g(double start, Widget w) => h == null ? w : _stage(1, start, w);
    final title = h == null
        ? const FittedBox(
            fit: BoxFit.scaleDown,
            child: TypewriterText(
              'Nyaya Mitra',
              id: 'welcome_title',
              style: TextStyle(
                fontFamily: _font,
                fontSize: 38,
                fontWeight: FontWeight.w900,
                height: 1,
                color: AppColors.legalNavy,
              ),
            ),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedOpacity(
              opacity: h.titleVisible ? 1 : 0,
              duration: const Duration(milliseconds: 260),
              child: LogoWordmark(key: h.titleKey, fontSize: 38),
            ),
          );
    return Column(
      children: [
        g(
          0,
          const Text(
            'THE NEW CRIMINAL LAWS OF INDIA',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _font,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
              color: AppColors.champagneGoldText,
            ),
          ),
        ),
        const SizedBox(height: 16),
        g(0.12, const SizedBox(width: 84, height: 84, child: _Emblem())),
        const SizedBox(height: 10),
        title,
        const SizedBox(height: 12),
        // The short gold rule is part of the logo: it lands with the title.
        h == null
            ? Container(width: 40, height: 3, color: AppColors.antiqueGold)
            : AnimatedOpacity(
                opacity: h.titleVisible ? 1 : 0,
                duration: const Duration(milliseconds: 260),
                child: Container(
                  width: 40,
                  height: 3,
                  color: AppColors.antiqueGold,
                ),
              ),
        const SizedBox(height: 12),
        g(
          0.25,
          const Column(
            children: [
              Text(
                'Understanding the Law. Simplifying Justice.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: _font,
                  fontSize: 15,
                  height: 1.5,
                  color: AppColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        g(
          0.38,
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              for (final t in const ['BNS', 'BNSS', 'BSA'])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.antiqueGold),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    t,
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 11,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w700,
                      color: AppColors.champagneGoldText,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _features() {
    Widget f(IconData icon, String a, String b) => Expanded(
      child: Column(
        children: [
          Icon(icon, size: 22, color: AppColors.antiqueGold),
          const SizedBox(height: 6),
          Text(
            a,
            style: const TextStyle(
              fontFamily: _font,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.legalNavy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            b,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: _font,
              fontFamilyFallback: AppTypography.fontFallbacks,
              fontSize: 11,
              color: AppColors.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: AppColors.lightBorder),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          f(Icons.menu_book_outlined, 'Read', 'English, తెలుగు (BNS)'),
          f(Icons.search_rounded, 'Search', 'By number or words'),
          f(Icons.bookmark_outline_rounded, 'Save', 'Bookmarks on device'),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context, bool busy) {
    final signingIn = accountController.state == AccountAuthState.signingIn;
    return Column(
      children: [
        if (accountController.usesWebSignInButton)
          GoogleWebSignInButton(
            accountController: accountController,
            onIdToken: (idToken) async {
              final ok = await accountController.signInWithWebIdToken(idToken);
              if (context.mounted) _outcome(context, ok);
            },
          )
        else
          _WelcomeButton(
            key: const Key('welcome_google_button'),
            label: signingIn ? 'Signing in...' : 'Continue with Google',
            leading: const _GoogleMark(),
            onPressed: busy ? null : () => _google(context),
          ),
        const SizedBox(height: 10),
        _WelcomeButton(
          key: const Key('welcome_email_login_button'),
          label: 'Login with Email',
          primary: true,
          onPressed: busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        EmailLoginScreen(accountController: accountController),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        _WelcomeButton(
          key: const Key('welcome_create_account_button'),
          label: 'Create Account',
          onPressed: busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        RegisterScreen(accountController: accountController),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('welcome_guest_button'),
          onPressed: busy ? null : onGuest,
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            foregroundColor: AppColors.legalNavy,
          ),
          child: const Text(
            'Continue as Guest',
            style: TextStyle(
              fontFamily: _font,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Text(
          'No account needed to read the laws. Informational reference, not legal advice.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: _font,
            fontSize: 11,
            height: 1.5,
            color: AppColors.lightTextMuted,
          ),
        ),
      ],
    );
  }
}

class _WelcomeButton extends StatelessWidget {
  const _WelcomeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: primary ? AppColors.antiqueGold : AppColors.lightSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: primary
              ? BorderSide.none
              : const BorderSide(color: AppColors.champagneBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: Opacity(
            opacity: onPressed == null ? 0.6 : 1,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 10)],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.displaySerifFamily,
                      fontSize: primary ? 16 : 15,
                      fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
                      color: AppColors.legalNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Neutral placeholder. Replace with Google's official "G" asset before release.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.legalNavy, width: 1.5),
    ),
    child: const Text(
      'G',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: AppColors.legalNavy,
      ),
    ),
  );
}

class _Emblem extends StatelessWidget {
  const _Emblem();

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _EmblemPainter());
}

class _EmblemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppColors.antiqueGold;
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, size.width / 2 - 1, gold..strokeWidth = 1.2);
    canvas.drawCircle(
      c,
      size.width / 2 - 7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = AppColors.antiqueGold.withValues(alpha: 0.55),
    );
    final k = size.width / 84 * 2;
    canvas.save();
    canvas.translate(size.width * 0.214, size.height * 0.214);
    canvas.scale(k);
    canvas.drawPath(
      Path()
        ..moveTo(12, 3)
        ..lineTo(12, 21)
        ..moveTo(5, 21)
        ..lineTo(19, 21)
        ..moveTo(4, 7)
        ..lineTo(20, 7)
        ..moveTo(4, 7)
        ..lineTo(1, 15)
        ..lineTo(7, 15)
        ..close()
        ..moveTo(20, 7)
        ..lineTo(17, 15)
        ..lineTo(23, 15)
        ..close(),
      gold..strokeWidth = 0.6,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EmblemPainter old) => false;
}

class _CourthousePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = AppColors.antiqueGold.withValues(alpha: 0.28);
    final k = size.width / 342;
    canvas.save();
    canvas.scale(k);
    final d = Path()
      ..moveTo(171, 20)
      ..lineTo(171, 30)
      ..moveTo(140, 62)
      ..cubicTo(140, 44, 151, 30, 171, 30)
      ..cubicTo(191, 30, 202, 44, 202, 62)
      ..close()
      ..moveTo(125, 62)
      ..lineTo(217, 62)
      ..moveTo(115, 76)
      ..lineTo(227, 76)
      ..moveTo(90, 120)
      ..lineTo(252, 120)
      ..moveTo(80, 128)
      ..lineTo(262, 128);
    for (final x in const <double>[110, 138, 166, 176, 204, 232]) {
      d
        ..moveTo(x, 76)
        ..lineTo(x, 120);
    }
    d
      ..moveTo(40, 100)
      ..cubicTo(40, 90, 48, 84, 57, 84)
      ..cubicTo(66, 84, 74, 90, 74, 100)
      ..moveTo(268, 100)
      ..cubicTo(268, 90, 276, 84, 285, 84)
      ..cubicTo(294, 84, 302, 90, 302, 100)
      ..moveTo(57, 100)
      ..lineTo(57, 128)
      ..moveTo(285, 100)
      ..lineTo(285, 128);
    canvas.drawPath(d, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CourthousePainter old) => false;
}
