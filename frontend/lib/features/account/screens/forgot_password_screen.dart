import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'reset_otp_screen.dart';

/// Requests a 6-digit password reset OTP without disclosing account existence.
class ForgotPasswordScreen extends StatefulWidget {
  final AccountController accountController;
  final String? initialEmail;

  const ForgotPasswordScreen({
    super.key,
    required this.accountController,
    this.initialEmail,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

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
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalizedEmail = AuthValidation.normalizeEmail(
      _emailController.text,
    );
    final ok = await widget.accountController.requestPasswordReset(
      email: normalizedEmail,
    );
    if (!mounted) return;
    if (ok) {
      _openResetOtpScreen(email: normalizedEmail);
    }
  }

  void _openResetOtpScreen({String? email}) {
    final targetEmail =
        email ?? AuthValidation.normalizeEmail(_emailController.text);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResetOtpScreen(
          accountController: widget.accountController,
          initialEmail: targetEmail.isEmpty ? null : targetEmail,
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

        return AuthScreenShell(
          appBarTitle: 'Forgot Password',
          headline: 'Reset your password',
          subtitle:
              'Enter the email address for your Nyaya Mitra email/password account. We will send a 6-digit verification code valid for 5 minutes.',
          children: [
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('forgot_password_email_input'),
                    controller: _emailController,
                    enabled: !isBusy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    onFieldSubmitted: (_) => isBusy ? null : _submitRequest(),
                    decoration: InputDecoration(
                      labelText: 'Email Address',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                    validator: AuthValidation.validateEmail,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    AuthBannerMessage(
                      key: const Key('forgot_password_error_banner'),
                      message: error,
                      isError: true,
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    key: const Key('forgot_password_submit_button'),
                    onPressed: isBusy ? null : _submitRequest,
                    child: isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Send Reset Code'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('forgot_to_reset_otp_button'),
                    onPressed: isBusy ? null : () => _openResetOtpScreen(),
                    child: const Text('I already have a reset code'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('forgot_back_to_login_button'),
                    onPressed: isBusy
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Back to Sign In'),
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
