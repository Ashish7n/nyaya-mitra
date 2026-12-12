import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';
import 'reset_password_screen.dart';

/// Requests a single-use password reset link without disclosing account existence.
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
  bool _submitted = false;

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

    final ok = await widget.accountController.requestPasswordReset(
      email: _emailController.text,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _submitted = true;
      });
    }
  }

  void _openResetScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ResetPasswordScreen(accountController: widget.accountController),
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
          appBarTitle: 'Forgot Password',
          headline: 'Reset your password',
          subtitle:
              'Enter the email address for your Nyaya Mitra email/password account. Reset links expire after 1 hour.',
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
                  if (_submitted && notice != null) ...[
                    const SizedBox(height: 14),
                    AuthBannerMessage(
                      key: const Key('forgot_password_success_banner'),
                      message: notice,
                      isSuccess: true,
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    key: const Key('forgot_password_submit_button'),
                    onPressed: isBusy ? null : _submitRequest,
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
                        : const Text('Send Reset Link'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('forgot_to_reset_button'),
                    onPressed: isBusy ? null : _openResetScreen,
                    child: const Text('I already have a reset link or token'),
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
