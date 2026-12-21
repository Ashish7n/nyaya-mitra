import '../../../shared/widgets/app_snack.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import '../widgets/profile_registered_view.dart' show titleCaseName;
import 'email_login_screen.dart';
import 'forgot_password_screen.dart';
import 'email_verification_screen.dart';

/// Registration screen for creating a Nyaya Mitra email/password account.
///
/// Requires 6-digit email OTP verification (valid for 5 minutes) before
/// session tokens are issued.
class RegisterScreen extends StatefulWidget {
  final AccountController accountController;

  const RegisterScreen({super.key, required this.accountController});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.accountController.clearMessages();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitRegistration() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalizedEmail = AuthValidation.normalizeEmail(
      _emailController.text,
    );
    final ok = await widget.accountController.registerWithEmail(
      displayName: _nameController.text.trim(),
      email: normalizedEmail,
      password: _passwordController.text,
    );
    if (!mounted) return;

    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => EmailVerificationScreen(
            accountController: widget.accountController,
            email: normalizedEmail,
          ),
        ),
      );
    }
  }

  bool _isExistingEmail(String error) {
    final e = error.toLowerCase();
    return e.contains('already') || e.contains('exists');
  }

  void _openForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ForgotPasswordScreen(accountController: widget.accountController),
      ),
    );
  }

  void _openLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            EmailLoginScreen(accountController: widget.accountController),
      ),
    );
  }

  void _onGoogleSignedIn() {
    if (!mounted) return;
    final p = widget.accountController.profile;
    if (p != null) {
      AppSnack.show(
        context,
        'Signed in as ${titleCaseName(p.displayName)} (${p.publicUserId})',
        kind: SnackKind.success,
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return ListenableBuilder(
      listenable: widget.accountController,
      builder: (context, _) {
        final isBusy = widget.accountController.isBusy;
        final error = widget.accountController.errorMessage;

        return AuthScreenShell(
          appBarTitle: 'Create Account',
          headline: 'Create account',
          subtitle: 'Save your details with a Nyaya Mitra account.',
          children: [
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthLabeledField(
                    label: 'Display name',
                    child: TextFormField(
                      key: const Key('register_display_name_input'),
                      controller: _nameController,
                      enabled: !isBusy,
                      textInputAction: TextInputAction.next,
                      maxLength: AuthValidation.maxDisplayNameLength,
                      decoration: InputDecoration(
                        hintText: 'Your name',
                        filled: true,
                        fillColor: surface,
                      ),
                      validator: AuthValidation.validateDisplayName,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AuthLabeledField(
                    label: 'Email address',
                    child: TextFormField(
                      key: const Key('register_email_input'),
                      controller: _emailController,
                      enabled: !isBusy,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: InputDecoration(
                        hintText: 'name@example.com',
                        filled: true,
                        fillColor: surface,
                      ),
                      validator: AuthValidation.validateEmail,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AuthLabeledField(
                    label: 'Password',
                    child: TextFormField(
                      key: const Key('register_password_input'),
                      controller: _passwordController,
                      enabled: !isBusy,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: 'At least 12 characters',
                        helperMaxLines: 2,
                        filled: true,
                        fillColor: surface,
                        suffixIcon: IconButton(
                          key: const Key('register_password_visibility_toggle'),
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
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
                    label: 'Confirm password',
                    child: TextFormField(
                      key: const Key('register_confirm_password_input'),
                      controller: _confirmController,
                      enabled: !isBusy,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) =>
                          isBusy ? null : _submitRegistration(),
                      decoration: InputDecoration(
                        hintText: 'Re-enter password',
                        filled: true,
                        fillColor: surface,
                        suffixIcon: IconButton(
                          key: const Key(
                            'register_confirm_password_visibility_toggle',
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
                      key: const Key('register_error_banner'),
                      message: error,
                      isError: true,
                      detail: _isExistingEmail(error)
                          ? 'Log in, or reset your password.'
                          : null,
                      action: _isExistingEmail(error)
                          ? Wrap(
                              spacing: 18,
                              children: [
                                AuthMessageLink(
                                  label: 'Login',
                                  onTap: _openLogin,
                                ),
                                AuthMessageLink(
                                  label: 'Reset password',
                                  onTap: _openForgotPassword,
                                ),
                              ],
                            )
                          : null,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkSurfaceVariant
                          : AppColors.lightBorder.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'We will email you a 6-digit code. Verify it to finish setting up your account.',
                      style: TextStyle(fontSize: 13, height: 1.5, color: sub),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('register_submit_button'),
                    onPressed: isBusy ? null : _submitRegistration,
                    child: isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Create account'),
                  ),
                  const SizedBox(height: 12),
                  AuthGoogleOptionSection(
                    accountController: widget.accountController,
                    buttonKey: const Key('register_google_signin_button'),
                    onSignedIn: _onGoogleSignedIn,
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      TextButton(
                        key: const Key('register_to_login_link'),
                        onPressed: isBusy ? null : _openLogin,
                        child: Text(
                          'Login',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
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
