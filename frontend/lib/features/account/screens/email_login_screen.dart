import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'email_verification_screen.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Email & password sign-in screen supporting verified Nyaya Mitra accounts.
class EmailLoginScreen extends StatefulWidget {
  final AccountController accountController;
  final String? initialEmail;

  const EmailLoginScreen({
    super.key,
    required this.accountController,
    this.initialEmail,
  });

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null) {
      _emailController.text = widget.initialEmail!.trim().toLowerCase();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.accountController.clearMessages();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await widget.accountController.loginWithEmail(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted) return;

    if (ok) {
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
  }

  void _openForgotPassword() {
    final email = AuthValidation.normalizeEmail(_emailController.text);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          accountController: widget.accountController,
          initialEmail: email.isEmpty ? null : email,
        ),
      ),
    );
  }

  void _openRegister() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            RegisterScreen(accountController: widget.accountController),
      ),
    );
  }

  void _openVerification() {
    final email = AuthValidation.normalizeEmail(_emailController.text);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmailVerificationScreen(
          accountController: widget.accountController,
          email: email.isEmpty ? null : email,
        ),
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
        final needsVerify =
            widget.accountController.lastLoginRequiresVerification;

        return AuthScreenShell(
          appBarTitle: 'Sign In',
          headline: 'Sign in with email',
          subtitle:
              'Access your Nyaya Mitra account. Reading legal provisions and Telugu content stays free and available as Guest anytime.',
          children: [
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('login_email_input'),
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
                    key: const Key('login_password_input'),
                    controller: _passwordController,
                    enabled: !isBusy,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => isBusy ? null : _submitLogin(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key('login_password_visibility_toggle'),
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
                    validator: AuthValidation.validateLoginPassword,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const Key('login_forgot_password_link'),
                      onPressed: isBusy ? null : _openForgotPassword,
                      child: const Text('Forgot Password?'),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 6),
                    AuthBannerMessage(
                      key: const Key('login_error_banner'),
                      message: error,
                      isError: true,
                      action: needsVerify
                          ? TextButton.icon(
                              key: const Key('login_verify_email_button'),
                              onPressed: isBusy ? null : _openVerification,
                              icon: const Icon(
                                Icons.mark_email_unread_outlined,
                                size: 18,
                              ),
                              label: const Text('Verify Email / Resend Link'),
                            )
                          : null,
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('login_submit_button'),
                    onPressed: isBusy ? null : _submitLogin,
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
                        : const Text('Sign In'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Need an account?',
                        style: TextStyle(fontSize: 13, color: sub),
                      ),
                      TextButton(
                        key: const Key('login_to_register_link'),
                        onPressed: isBusy ? null : _openRegister,
                        child: Text(
                          'Create Account',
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
                    buttonKey: const Key('login_google_signin_button'),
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
