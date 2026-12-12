import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'email_login_screen.dart';

/// Sets a new password using a single-use 1-hour reset token, revoking all sessions.
class ResetPasswordScreen extends StatefulWidget {
  final AccountController accountController;
  final String? initialToken;

  const ResetPasswordScreen({
    super.key,
    required this.accountController,
    this.initialToken,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tokenController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialToken != null && widget.initialToken!.trim().isNotEmpty) {
      _tokenController.text = widget.initialToken!.trim();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.accountController.clearMessages();
    });
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitReset() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final extractedToken = AuthValidation.extractOneTimeToken(
      _tokenController.text,
    );
    if (extractedToken == null) {
      widget.accountController.reportWebSignInError(
        'Please enter a valid password reset link or token.',
      );
      return;
    }

    final ok = await widget.accountController.resetPassword(
      token: extractedToken,
      newPassword: _passwordController.text,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _completed = true;
      });
    }
  }

  void _openLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            EmailLoginScreen(accountController: widget.accountController),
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
        final hasPrefilledToken =
            widget.initialToken != null &&
            widget.initialToken!.trim().isNotEmpty;

        return AuthScreenShell(
          appBarTitle: 'Reset Password',
          headline: _completed ? 'Password updated' : 'Choose a new password',
          subtitle: _completed
              ? 'All existing sessions have been signed out for your security.'
              : 'Enter a new passphrase (at least 12 characters). Your Nyaya Mitra account ID stays unchanged.',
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
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.antiqueGoldLight
                      : AppColors.legalNavy,
                  foregroundColor: isDark
                      ? AppColors.darkBackground
                      : AppColors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('Sign In with New Password'),
              ),
            ] else
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!hasPrefilledToken) ...[
                      TextFormField(
                        key: const Key('reset_token_input'),
                        controller: _tokenController,
                        enabled: !isBusy,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Reset Link or Token',
                          filled: true,
                          fillColor: surface,
                          prefixIcon: const Icon(Icons.key_outlined),
                        ),
                        validator: (value) {
                          final extracted = AuthValidation.extractOneTimeToken(
                            value ?? '',
                          );
                          if (extracted == null) {
                            return 'Please paste a valid reset link or token.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      key: const Key('reset_new_password_input'),
                      controller: _passwordController,
                      enabled: !isBusy,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'New Password',
                        helperText: 'Minimum 12 characters.',
                        filled: true,
                        fillColor: surface,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          key: const Key(
                            'reset_new_password_visibility_toggle',
                          ),
                          tooltip: _obscurePassword
                              ? 'Show new password'
                              : 'Hide new password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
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
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('reset_confirm_password_input'),
                      controller: _confirmController,
                      enabled: !isBusy,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => isBusy ? null : _submitReset(),
                      decoration: InputDecoration(
                        labelText: 'Confirm New Password',
                        filled: true,
                        fillColor: surface,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          key: const Key(
                            'reset_confirm_password_visibility_toggle',
                          ),
                          tooltip: _obscureConfirm
                              ? 'Show confirm password'
                              : 'Hide confirm password',
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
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
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark
                            ? AppColors.antiqueGoldLight
                            : AppColors.legalNavy,
                        foregroundColor: isDark
                            ? AppColors.darkBackground
                            : AppColors.white,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Reset Password'),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
