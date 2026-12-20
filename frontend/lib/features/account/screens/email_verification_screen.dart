import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import '../widgets/auth_theme.dart';
import '../widgets/otp_code_input.dart';
import 'email_login_screen.dart';

/// Displays 6-digit email verification OTP entry with a 5-minute expiry timer,
/// 60-second resend cooldown, paste support, and Sign In transition.
class EmailVerificationScreen extends StatefulWidget {
  final AccountController accountController;
  final String? email;

  const EmailVerificationScreen({
    super.key,
    required this.accountController,
    this.email,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final _otpController = TextEditingController();
  final _emailController = TextEditingController();

  bool _verified = false;
  String? _localValidationError;
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.email?.trim().toLowerCase() ?? '';
    _startTickerIfNeeded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.accountController.clearMessages();
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    _otpController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String get _normalizedEmail =>
      AuthValidation.normalizeEmail(_emailController.text);

  bool get _hasActiveTimer {
    final email = _normalizedEmail;
    return widget.accountController.isResendOnCooldownFor(
          OtpPurpose.emailVerification,
          email,
        ) ||
        widget.accountController.otpRemainingSecondsFor(
              OtpPurpose.emailVerification,
              email,
            ) >
            0;
  }

  void _startTickerIfNeeded() {
    if (!_hasActiveTimer) return;
    _countdownTicker?.cancel();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_hasActiveTimer) {
        timer.cancel();
        if (mounted) setState(() {});
        return;
      }
      setState(() {});
    });
  }

  Future<void> _verifyOtp() async {
    final email = _normalizedEmail;
    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      setState(() {
        _localValidationError = emailError;
      });
      return;
    }

    final otp = AuthValidation.normalizeOtp(_otpController.text);
    final otpError = AuthValidation.validateOtp(otp);
    if (otpError != null) {
      setState(() {
        _localValidationError = otpError;
      });
      return;
    }

    setState(() {
      _localValidationError = null;
    });

    final ok = await widget.accountController.verifyEmailOtp(
      email: email,
      otp: otp,
    );
    if (!mounted) return;
    if (ok) {
      _countdownTicker?.cancel();
      setState(() {
        _verified = true;
      });
    }
  }

  Future<void> _resendVerification() async {
    final email = _normalizedEmail;
    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      setState(() {
        _localValidationError = emailError;
      });
      return;
    }

    setState(() {
      _localValidationError = null;
    });

    final ok = await widget.accountController.resendVerificationEmail(
      email: email,
    );
    if (!mounted) return;
    if (ok) {
      _otpController.clear();
      _startTickerIfNeeded();
    }
  }

  void _goToLogin() {
    final email = _normalizedEmail;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => EmailLoginScreen(
          accountController: widget.accountController,
          initialEmail: email.isEmpty ? null : email,
        ),
      ),
    );
  }

  static String _formatCountdown(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return ListenableBuilder(
      listenable: widget.accountController,
      builder: (context, _) {
        final isBusy = widget.accountController.isBusy;
        final email = _normalizedEmail;
        final cooldown = widget.accountController.resendCooldownSecondsFor(
          OtpPurpose.emailVerification,
          email,
        );
        final hasTrackedExpiry = widget.accountController.hasTrackedOtpWindow(
          OtpPurpose.emailVerification,
          email,
        );
        final remainingOtpSeconds = widget.accountController
            .otpRemainingSecondsFor(OtpPurpose.emailVerification, email);
        final isOtpExpired = hasTrackedExpiry && remainingOtpSeconds <= 0;
        final combinedError =
            _localValidationError ?? widget.accountController.errorMessage;
        final notice = widget.accountController.statusNotice;
        final fixedEmail = widget.email?.trim().toLowerCase() ?? '';

        final shownError =
            combinedError ?? (isOtpExpired ? 'Code expired.' : null);
        final canResend = !isBusy && cooldown <= 0;
        return AuthScreenShell(
          appBarTitle: 'Email Verification',
          headline: _verified ? 'Email verified' : 'Verify your email',
          subtitle: _verified
              ? 'Your account is ready.'
              : 'Enter the 6-digit code sent to your email.',
          children: [
            if (_verified) ...[
              const Center(
                child: _VerificationStateIcon(verified: true, failed: false),
              ),
              const SizedBox(height: 18),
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
                child: const Text('Continue to login'),
              ),
            ] else ...[
              if (notice != null) ...[
                AuthBannerMessage(
                  key: const Key('verification_notice_banner'),
                  message: notice,
                  isSuccess: true,
                ),
                const SizedBox(height: 16),
              ],
              if (shownError != null) ...[
                AuthBannerMessage(
                  key: const Key('verification_error_banner'),
                  message: shownError,
                  isError: true,
                  detail: isOtpExpired
                      ? 'Request a new code to continue.'
                      : 'Check the 6 digits and try again.',
                  action: canResend
                      ? AuthMessageLink(
                          label: 'Send a new code',
                          onTap: _resendVerification,
                        )
                      : null,
                ),
                const SizedBox(height: 16),
              ],
              if (fixedEmail.isNotEmpty) ...[
                Text(
                  'Code sent to',
                  style: TextStyle(fontSize: 13, color: sub),
                ),
                const SizedBox(height: 2),
                Text(
                  fixedEmail,
                  key: const Key('verification_email_display'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ] else
                AuthLabeledField(
                  label: 'Email address',
                  child: TextField(
                    key: const Key('verification_resend_email_input'),
                    controller: _emailController,
                    enabled: !isBusy,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    onChanged: (_) {
                      if (_localValidationError != null) {
                        setState(() => _localValidationError = null);
                      }
                    },
                    decoration: const InputDecoration(
                      hintText: 'name@example.com',
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              OtpCodeInput(
                controller: _otpController,
                keyPrefix: 'verify_otp',
                enabled: !isBusy,
                hasError: shownError != null,
                onChanged: (_) {
                  if (_localValidationError != null) {
                    setState(() => _localValidationError = null);
                  }
                },
                onSubmitted: isBusy ? null : _verifyOtp,
              ),
              if (hasTrackedExpiry && !isOtpExpired) ...[
                const SizedBox(height: 10),
                Text(
                  'Code expires in ${_formatCountdown(remainingOtpSeconds)}',
                  key: const Key('verification_otp_timer_text'),
                  style: TextStyle(fontSize: 12, color: sub),
                ),
              ],
              if (cooldown > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'New code in ${_formatCountdown(cooldown)}',
                  style: TextStyle(fontSize: 12, color: sub),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('verify_otp_submit_button'),
                onPressed: isBusy ? null : _verifyOtp,
                child: isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify code'),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('verification_resend_button'),
                onPressed: canResend ? _resendVerification : null,
                child: Text(
                  cooldown > 0
                      ? 'Send a new code (${cooldown}s)'
                      : 'Send a new code',
                ),
              ),
              TextButton(
                key: const Key('verification_back_to_login_button'),
                onPressed: isBusy ? null : _goToLogin,
                child: const Text('Back to login'),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Large state icon: unread mail (waiting), check (verified), or alert (error).
class _VerificationStateIcon extends StatelessWidget {
  final bool verified;
  final bool failed;

  const _VerificationStateIcon({required this.verified, required this.failed});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final errColor = isDark ? AuthTheme.errorDark : AuthTheme.error;

    final Widget icon;
    if (verified) {
      icon = Icon(
        Icons.check_circle_outline_rounded,
        key: const ValueKey('state_verified'),
        size: 64,
        color: gold,
      );
    } else if (failed) {
      icon = Icon(
        Icons.error_outline_rounded,
        key: const ValueKey('state_failed'),
        size: 64,
        color: errColor,
      );
    } else {
      icon = Icon(
        Icons.mark_email_unread_outlined,
        key: const ValueKey('state_waiting'),
        size: 64,
        color: gold,
      );
    }
    return Center(
      child: AnimatedSwitcher(
        duration: AppMotion.reduced(context)
            ? Duration.zero
            : AppMotion.content,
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
