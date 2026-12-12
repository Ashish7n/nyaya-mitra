import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'email_login_screen.dart';
import 'email_verification_screen.dart';

/// Registration screen for creating a Nyaya Mitra email/password account.
///
/// Requires email verification (24h link) before session tokens are issued.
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Signed in as ${p.displayName} (${p.publicUserId})'),
          behavior: SnackBarBehavior.floating,
        ),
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
          headline: 'Create your Nyaya Mitra account',
          subtitle:
              'Register with email and a strong passphrase. Your bookmarks and reading history stay strictly on this device.',
          children: [
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('register_display_name_input'),
                    controller: _nameController,
                    enabled: !isBusy,
                    textInputAction: TextInputAction.next,
                    maxLength: AuthValidation.maxDisplayNameLength,
                    decoration: InputDecoration(
                      labelText: 'Display Name',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                    validator: AuthValidation.validateDisplayName,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('register_email_input'),
                    controller: _emailController,
                    enabled: !isBusy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Email Address',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                    validator: AuthValidation.validateEmail,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('register_password_input'),
                    controller: _passwordController,
                    enabled: !isBusy,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      helperText:
                          'Minimum 12 characters. Spaces and long passphrases are welcome.',
                      helperMaxLines: 2,
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key('register_password_visibility_toggle'),
                        tooltip: _obscurePassword
                            ? 'Show password'
                            : 'Hide password',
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
                    key: const Key('register_confirm_password_input'),
                    controller: _confirmController,
                    enabled: !isBusy,
                    obscureText: _obscureConfirm,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) =>
                        isBusy ? null : _submitRegistration(),
                    decoration: InputDecoration(
                      labelText: 'Confirm Password',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key(
                          'register_confirm_password_visibility_toggle',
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
                      key: const Key('register_error_banner'),
                      message: error,
                      isError: true,
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('register_submit_button'),
                    onPressed: isBusy ? null : _submitRegistration,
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
                        : const Text('Create Account'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style: TextStyle(fontSize: 13, color: sub),
                      ),
                      TextButton(
                        key: const Key('register_to_login_link'),
                        onPressed: isBusy ? null : _openLogin,
                        child: Text(
                          'Sign In',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  AuthGoogleOptionSection(
                    accountController: widget.accountController,
                    buttonKey: const Key('register_google_signin_button'),
                    onSignedIn: _onGoogleSignedIn,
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
