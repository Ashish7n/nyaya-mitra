import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import '../widgets/otp_code_input.dart';
import 'reset_password_screen.dart';
import '../../../core/theme/app_motion.dart';

/// Verifies a 6-digit password reset OTP via `/api/v1/auth/verify-reset-otp`
/// before advancing to [ResetPasswordScreen].
class ResetOtpScreen extends StatefulWidget {
  final AccountController accountController;
  final String? initialEmail;
  final ValueChanged<String>? onReturnToLogin;

  const ResetOtpScreen({
    super.key,
    required this.accountController,
    this.initialEmail,
    this.onReturnToLogin,
  });

  @override
  State<ResetOtpScreen> createState() => _ResetOtpScreenState();
}

class _ResetOtpScreenState extends State<ResetOtpScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  String? _localValidationError;
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.initialEmail?.trim().toLowerCase() ?? '';
    _startTickerIfNeeded();
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  String get _normalizedEmail =>
      AuthValidation.normalizeEmail(_emailController.text);

  bool get _hasActiveTimer {
    final email = _normalizedEmail;
    return widget.accountController.isResendOnCooldownFor(
          OtpPurpose.passwordReset,
          email,
        ) ||
        widget.accountController.otpRemainingSecondsFor(
              OtpPurpose.passwordReset,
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
      setState(() => _localValidationError = emailError);
      return;
    }

    final otp = AuthValidation.normalizeOtp(_otpController.text);
    final otpError = AuthValidation.validateOtp(otp);
    if (otpError != null) {
      setState(() => _localValidationError = otpError);
      return;
    }

    setState(() => _localValidationError = null);

    final resetToken = await widget.accountController.verifyResetOtp(
      email: email,
      otp: otp,
    );
    if (!mounted) return;
    if (resetToken != null) {
      _countdownTicker?.cancel();
      Navigator.of(context).pushReplacement(
        SmoothPageRoute(
          builder: (_) => ResetPasswordScreen(
            accountController: widget.accountController,
            email: email,
            resetToken: resetToken,
            onReturnToLogin: widget.onReturnToLogin,
          ),
        ),
      );
    }
  }

  Future<void> _resendCode() async {
    final email = _normalizedEmail;
    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      setState(() => _localValidationError = emailError);
      return;
    }

    setState(() => _localValidationError = null);
    final ok = await widget.accountController.requestPasswordReset(
      email: email,
    );
    if (!mounted) return;
    if (ok) {
      _otpController.clear();
      _startTickerIfNeeded();
    }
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
          OtpPurpose.passwordReset,
          email,
        );
        final hasTrackedExpiry = widget.accountController.hasTrackedOtpWindow(
          OtpPurpose.passwordReset,
          email,
        );
        final remainingOtpSeconds = widget.accountController
            .otpRemainingSecondsFor(OtpPurpose.passwordReset, email);
        final isOtpExpired = hasTrackedExpiry && remainingOtpSeconds <= 0;
        final combinedError =
            _localValidationError ?? widget.accountController.errorMessage;
        final notice = widget.accountController.statusNotice;
        final fixedEmail = widget.initialEmail?.trim().toLowerCase() ?? '';

        final shownError =
            combinedError ?? (isOtpExpired ? 'Code expired.' : null);
        final canResend = !isBusy && cooldown <= 0;
        return AuthScreenShell(
          appBarTitle: 'Verify Reset Code',
          headline: 'Enter reset code',
          subtitle: 'Enter the 6-digit code sent to your email.',
          children: [
            if (notice != null) ...[
              AuthBannerMessage(
                key: const Key('reset_otp_notice_banner'),
                message: notice,
                isSuccess: true,
              ),
              const SizedBox(height: 16),
            ],
            if (shownError != null) ...[
              AuthBannerMessage(
                key: const Key('reset_otp_error_banner'),
                message: shownError,
                isError: true,
                detail: isOtpExpired
                    ? 'Request a new code to continue.'
                    : 'Check the 6 digits and try again.',
                action: canResend
                    ? AuthMessageLink(
                        label: 'Send a new code',
                        onTap: _resendCode,
                      )
                    : null,
              ),
              const SizedBox(height: 16),
            ],
            if (fixedEmail.isNotEmpty) ...[
              Text('Code sent to', style: TextStyle(fontSize: 13, color: sub)),
              const SizedBox(height: 2),
              Text(
                fixedEmail,
                key: const Key('reset_otp_email_display'),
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
                  key: const Key('reset_otp_email_input'),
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
              keyPrefix: 'reset_otp',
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
                key: const Key('reset_otp_timer_text'),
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
              key: const Key('reset_otp_submit_button'),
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
              key: const Key('reset_otp_resend_button'),
              onPressed: canResend ? _resendCode : null,
              child: Text(
                cooldown > 0
                    ? 'Send a new code (${cooldown}s)'
                    : 'Send a new code',
              ),
            ),
            TextButton(
              key: const Key('reset_otp_back_button'),
              onPressed: isBusy ? null : () => Navigator.of(context).pop(),
              child: const Text('Back to login'),
            ),
          ],
        );
      },
    );
  }
}
