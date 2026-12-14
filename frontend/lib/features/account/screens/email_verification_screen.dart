import '../widgets/auth_theme.dart';
import '../../../core/theme/app_motion.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'email_login_screen.dart';

/// Displays email verification instructions, handles verification links/tokens,
/// supports resending with cooldown protection, and navigates to Sign In.
class EmailVerificationScreen extends StatefulWidget {
  final AccountController accountController;
  final String? email;
  final String? initialToken;

  const EmailVerificationScreen({
    super.key,
    required this.accountController,
    this.email,
    this.initialToken,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final _tokenController = TextEditingController();
  final _emailController = TextEditingController();

  bool _verified = false;
  bool _verifyingInitialLink = false;
  Timer? _cooldownTicker;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.email?.trim().toLowerCase() ?? '';
    _startCooldownTickerIfNeeded();

    final initialToken = widget.initialToken?.trim() ?? '';
    if (initialToken.isNotEmpty) {
      _tokenController.text = initialToken;
      _verifyingInitialLink = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _verifyToken(initialToken);
        }
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.accountController.clearMessages();
      });
    }
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _tokenController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _startCooldownTickerIfNeeded() {
    if (!widget.accountController.isResendOnCooldown) return;
    _cooldownTicker?.cancel();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !widget.accountController.isResendOnCooldown) {
        timer.cancel();
        if (mounted) setState(() {});
        return;
      }
      setState(() {});
    });
  }

  Future<void> _verifyToken(String rawInput) async {
    final extracted = AuthValidation.extractOneTimeToken(rawInput);
    if (extracted == null) {
      setState(() {
        _verifyingInitialLink = false;
      });
      widget.accountController.reportWebSignInError(
        'Please paste a valid verification link or token.',
      );
      return;
    }

    final ok = await widget.accountController.verifyEmailToken(
      token: extracted,
    );
    if (!mounted) return;
    setState(() {
      _verifyingInitialLink = false;
      _verified = ok;
    });
  }

  Future<void> _resendVerification() async {
    final email = AuthValidation.normalizeEmail(_emailController.text);
    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      widget.accountController.reportWebSignInError(emailError);
      return;
    }

    final ok = await widget.accountController.resendVerificationEmail(
      email: email,
    );
    if (!mounted) return;
    if (ok) {
      _startCooldownTickerIfNeeded();
    }
  }

  void _goToLogin() {
    final email = _emailController.text.trim();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => EmailLoginScreen(
          accountController: widget.accountController,
          initialEmail: email.isEmpty ? null : email,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return ListenableBuilder(
      listenable: widget.accountController,
      builder: (context, _) {
        final isBusy = widget.accountController.isBusy || _verifyingInitialLink;
        final cooldown = widget.accountController.resendCooldownSeconds;
        final error = widget.accountController.errorMessage;
        final notice = widget.accountController.statusNotice;
        final displayEmail = _emailController.text.trim();

        return AuthScreenShell(
          appBarTitle: 'Email Verification',
          headline: _verified
              ? 'Email verified'
              : (_verifyingInitialLink
                    ? 'Verifying your email...'
                    : 'Check your email inbox'),
          subtitle: _verified
              ? 'Your email address has been confirmed. You can now sign in with your password.'
              : 'We sent a single-use verification link (valid for 24 hours). Complete verification before signing in.',
          children: [
            _VerificationStateIcon(
              verifying: _verifyingInitialLink,
              verified: _verified,
              failed: !_verified && !_verifyingInitialLink && error != null,
            ),
            const SizedBox(height: 18),
            if (_verifyingInitialLink)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: const Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text('Confirming verification link...'),
                  ],
                ),
              )
            else if (_verified) ...[
              AuthBannerMessage(
                key: const Key('verification_success_banner'),
                message:
                    notice ??
                    'Your email address has been verified successfully.',
                isSuccess: true,
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('verification_back_to_login_button'),
                onPressed: _goToLogin,
                child: const Text('Continue to Sign In'),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.mark_email_read_outlined,
                          color: isDark
                              ? AppColors.antiqueGoldLight
                              : AppColors.antiqueGold,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            displayEmail.isNotEmpty
                                ? 'Verification destination:'
                                : 'Enter your registered email to resend',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: sub,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (displayEmail.isNotEmpty)
                      Text(
                        displayEmail,
                        key: const Key('verification_email_display'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      )
                    else
                      TextField(
                        key: const Key('verification_resend_email_input'),
                        controller: _emailController,
                        enabled: !isBusy,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Address',
                        ),
                      ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      key: const Key('verification_resend_button'),
                      onPressed: (isBusy || cooldown > 0)
                          ? null
                          : _resendVerification,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(
                        cooldown > 0
                            ? 'Resend Verification (${cooldown}s)'
                            : 'Resend Verification Email',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (notice != null) ...[
                AuthBannerMessage(
                  key: const Key('verification_notice_banner'),
                  message: notice,
                ),
                const SizedBox(height: 12),
              ],
              if (error != null) ...[
                AuthBannerMessage(
                  key: const Key('verification_error_banner'),
                  message: error,
                  isError: true,
                ),
                const SizedBox(height: 12),
              ],
              Text(
                'Already copied your verification link or code?',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('verify_token_input'),
                controller: _tokenController,
                enabled: !isBusy,
                decoration: InputDecoration(
                  labelText: 'Verification Link or Token',
                  filled: true,
                  fillColor: surface,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('verify_token_submit_button'),
                onPressed: isBusy
                    ? null
                    : () => _verifyToken(_tokenController.text),
                child: const Text('Verify Email'),
              ),
              const SizedBox(height: 12),
              TextButton(
                key: const Key('verification_back_to_login_button'),
                onPressed: isBusy ? null : _goToLogin,
                child: const Text('Back to Sign In'),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Large state icon: envelope (waiting), spinner (checking), check (verified)
/// or alert (failed or expired link). It cross-fades between states.
class _VerificationStateIcon extends StatelessWidget {
  final bool verifying;
  final bool verified;
  final bool failed;

  const _VerificationStateIcon({
    required this.verifying,
    required this.verified,
    required this.failed,
  });

  @override
  Widget build(BuildContext context) {
    final Widget icon;
    if (verifying) {
      icon = const SizedBox(
        key: ValueKey('state_checking'),
        width: 64,
        height: 64,
        child: Padding(
          padding: EdgeInsets.all(14),
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    } else if (verified) {
      icon = const Icon(
        Icons.check_circle_outline_rounded,
        key: ValueKey('state_verified'),
        size: 64,
        color: AppColors.antiqueGold,
      );
    } else if (failed) {
      icon = const Icon(
        Icons.error_outline_rounded,
        key: ValueKey('state_failed'),
        size: 64,
        color: AuthTheme.error,
      );
    } else {
      icon = const Icon(
        Icons.mark_email_unread_outlined,
        key: ValueKey('state_waiting'),
        size: 64,
        color: AppColors.antiqueGold,
      );
    }
    return Center(
      child: AnimatedSwitcher(
        duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.content,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1).animate(anim),
            child: child,
          ),
        ),
        child: icon,
      ),
    );
  }
}
