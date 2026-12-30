import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'email_login_screen.dart';
import '../../../core/theme/app_motion.dart';

/// Sets a new password using the reset token returned by `/api/v1/auth/verify-reset-otp`.
class ResetPasswordScreen extends StatefulWidget {
  final AccountController accountController;
  final String resetToken;
  final String? email;
  final ValueChanged<String>? onReturnToLogin;

  const ResetPasswordScreen({
    super.key,
    required this.accountController,
    required this.resetToken,
    this.email,
    this.onReturnToLogin,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.accountController.clearMessages();
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitReset() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await widget.accountController.resetPassword(
      resetToken: widget.resetToken,
      newPassword: _passwordController.text,
      email: widget.email,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _completed = true;
      });
    }
  }

  void _openLogin() {
    final normalizedEmail = widget.email?.trim().toLowerCase();
    final onReturnToLogin = widget.onReturnToLogin;
    if (onReturnToLogin != null) {
      onReturnToLogin(normalizedEmail ?? '');
      return;
    }
    Navigator.of(context).pushReplacement(
      SmoothPageRoute(
        builder: (_) => EmailLoginScreen(
          accountController: widget.accountController,
          initialEmail: (normalizedEmail == null || normalizedEmail.isEmpty)
              ? null
              : normalizedEmail,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return ListenableBuilder(
      listenable: widget.accountController,
      builder: (context, _) {
        final isBusy = widget.accountController.isBusy;
        final error = widget.accountController.errorMessage;
        final notice = widget.accountController.statusNotice;

        return AuthScreenShell(
          appBarTitle: 'Reset Password',
          headline: _completed ? 'Password updated' : 'Reset password',
          subtitle: _completed
              ? 'All existing sessions have been signed out for your security.'
              : 'Choose a new password for your account.',
          children: [
            if (_completed) ...[
              AuthBannerMessage(
                key: const Key('reset_password_success_banner'),
                message:
                    notice ??
                    'Your password has been reset. Please sign in with your new password.',
                isSuccess: true,
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('reset_to_login_button'),
                onPressed: _openLogin,
                child: const Text('Go to login'),
              ),
            ] else
              AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthLabeledField(
                        label: 'New password',
                        child: TextFormField(
                          key: const Key('reset_new_password_input'),
                          controller: _passwordController,
                          enabled: !isBusy,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            hintText: 'At least 12 characters',
                            helperMaxLines: 2,
                            filled: true,
                            fillColor: surface,
                            suffixIcon: IconButton(
                              key: const Key(
                                'reset_new_password_visibility_toggle',
                              ),
                              tooltip: _obscurePassword
                                  ? 'Show new password'
                                  : 'Hide new password',
                              icon: PasswordVisibilityIcon(
                                obscured: _obscurePassword,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                          ),
                          validator: AuthValidation.validateNewPassword,
                        ),
                      ),
                      const SizedBox(height: 14),
                      AuthLabeledField(
                        label: 'Confirm new password',
                        child: TextFormField(
                          key: const Key('reset_confirm_password_input'),
                          controller: _confirmController,
                          enabled: !isBusy,
                          obscureText: _obscureConfirm,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.newPassword],
                          onFieldSubmitted: (_) =>
                              isBusy ? null : _submitReset(),
                          decoration: InputDecoration(
                            hintText: 'Re-enter password',
                            filled: true,
                            fillColor: surface,
                            suffixIcon: IconButton(
                              key: const Key(
                                'reset_confirm_password_visibility_toggle',
                              ),
                              tooltip: _obscureConfirm
                                  ? 'Show confirm password'
                                  : 'Hide confirm password',
                              icon: PasswordVisibilityIcon(
                                obscured: _obscureConfirm,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscureConfirm = !_obscureConfirm;
                                });
                              },
                            ),
                          ),
                          validator: (value) =>
                              AuthValidation.validateConfirmPassword(
                                value,
                                _passwordController.text,
                              ),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 14),
                        AuthBannerMessage(
                          key: const Key('reset_password_error_banner'),
                          message: error,
                          isError: true,
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        key: const Key('reset_password_submit_button'),
                        onPressed: isBusy ? null : _submitReset,
                        child: isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Reset password'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
