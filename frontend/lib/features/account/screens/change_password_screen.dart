import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../services/auth_validation.dart';
import '../widgets/auth_form_widgets.dart';

/// Authenticated password update screen for email/password accounts.
///
/// Preserves the active session safely while revoking all other sessions.
class ChangePasswordScreen extends StatefulWidget {
  final AccountController accountController;

  const ChangePasswordScreen({super.key, required this.accountController});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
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
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitChange() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await widget.accountController.changePassword(
      currentPassword: _currentPasswordController.text,
      newPassword: _newPasswordController.text,
    );
    if (!mounted) return;

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.accountController.statusNotice ??
                'Password updated. Other active sessions were signed out.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    }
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
        final profile = widget.accountController.profile;

        if (profile != null && !profile.hasPassword) {
          return const AuthScreenShell(
            appBarTitle: 'Change Password',
            headline: 'Google Sign-In Account',
            subtitle: 'This account does not have a local password configured.',
            children: [
              AuthBannerMessage(
                key: Key('change_password_google_only_notice'),
                message:
                    'Your account signs in with Google. Setting up a local password requires a dedicated password-setup flow and will never be created silently.',
              ),
            ],
          );
        }

        return AuthScreenShell(
          appBarTitle: 'Change Password',
          headline: 'Change your password',
          subtitle:
              'Changing your password keeps this device signed in and signs out all other active device sessions.',
          children: [
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('change_current_password_input'),
                    controller: _currentPasswordController,
                    enabled: !isBusy,
                    obscureText: _obscureCurrent,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Current Password',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key(
                          'change_current_password_visibility_toggle',
                        ),
                        tooltip: _obscureCurrent
                            ? 'Show current password'
                            : 'Hide current password',
                        icon: Icon(
                          _obscureCurrent
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureCurrent = !_obscureCurrent;
                          });
                        },
                      ),
                    ),
                    validator: AuthValidation.validateLoginPassword,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('change_new_password_input'),
                    controller: _newPasswordController,
                    enabled: !isBusy,
                    obscureText: _obscureNew,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'New Password',
                      helperText: 'Minimum 12 characters.',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key('change_new_password_visibility_toggle'),
                        tooltip: _obscureNew
                            ? 'Show new password'
                            : 'Hide new password',
                        icon: Icon(
                          _obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureNew = !_obscureNew;
                          });
                        },
                      ),
                    ),
                    validator: AuthValidation.validateNewPassword,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const Key('change_confirm_password_input'),
                    controller: _confirmController,
                    enabled: !isBusy,
                    obscureText: _obscureConfirm,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => isBusy ? null : _submitChange(),
                    decoration: InputDecoration(
                      labelText: 'Confirm New Password',
                      filled: true,
                      fillColor: surface,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        key: const Key(
                          'change_confirm_password_visibility_toggle',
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
                          _newPasswordController.text,
                        ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    AuthBannerMessage(
                      key: const Key('change_password_error_banner'),
                      message: error,
                      isError: true,
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('change_password_submit_button'),
                    onPressed: isBusy ? null : _submitChange,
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
                        : const Text('Update Password'),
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
