import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../models/account_models.dart';
import '../widgets/google_web_sign_in_button.dart';

/// Guides the registered user through permanent account deletion:
/// consequences disclosure -> explicit `DELETE MY ACCOUNT` phrase -> fresh
/// Google reauthentication -> backend deletion -> return to Guest mode
/// preserving all local bookmarks and reading history.
class DeleteAccountScreen extends StatefulWidget {
  final AccountController accountController;

  const DeleteAccountScreen({super.key, required this.accountController});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const String requiredConfirmation = 'DELETE MY ACCOUNT';

  final _confirmationController = TextEditingController();
  final _reasonController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _confirmationController.dispose();
    _reasonController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _isPhraseValid =>
      _confirmationController.text.trim() == requiredConfirmation;

  Future<void> _submitDeletion() async {
    if (!_isPhraseValid) return;

    final result = await widget.accountController.deleteAccount(
      confirmation: _confirmationController.text.trim(),
      reason: _reasonController.text.trim().isEmpty
          ? null
          : _reasonController.text.trim(),
    );
    _handleDeletionResult(result);
  }

  Future<void> _submitPasswordDeletion() async {
    if (!_isPhraseValid || _passwordController.text.isEmpty) return;

    final result = await widget.accountController.deleteAccountWithPassword(
      password: _passwordController.text,
      confirmation: _confirmationController.text.trim(),
      reason: _reasonController.text.trim().isEmpty
          ? null
          : _reasonController.text.trim(),
    );
    _handleDeletionResult(result);
  }

  void _handleDeletionResult(AccountDeletionResult? result) {
    if (!mounted) return;

    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Account ${result.retiredPublicUserId} permanently deleted. Local bookmarks & history preserved.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Delete Account'),
        foregroundColor: ink,
        iconTheme: IconThemeData(color: ink),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.accountController,
          _confirmationController,
          _passwordController,
        ]),
        builder: (context, _) {
          final profile = widget.accountController.profile;
          final isBusy = widget.accountController.isBusy;
          final usePasswordReauth =
              profile != null && profile.hasPassword && !profile.hasGoogle;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.statusError.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.statusError.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.statusError,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Permanent Account Deletion',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (profile != null)
                        Text(
                          'Account: ${profile.displayName} (${profile.publicUserId})',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        '• Your Nyaya Mitra account and public ID will be permanently deactivated and never reused.\n'
                        '• Your Google sign-in link will be removed and your profile details anonymized.\n'
                        '• All active device sessions will be revoked immediately.\n'
                        '• Bookmarks and reading history stored on this device remain untouched and available in Guest mode.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: sub,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  usePasswordReauth
                      ? 'To confirm deletion, type $requiredConfirmation and enter your current password below.'
                      : 'To confirm deletion, type $requiredConfirmation below and verify with your Google account.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ink,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                if (usePasswordReauth) ...[
                  TextField(
                    key: const Key('delete_account_password_input'),
                    controller: _passwordController,
                    enabled: !isBusy,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Current Password',
                      filled: true,
                      fillColor: surface,
                      suffixIcon: IconButton(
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
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const Key('delete_account_confirmation_input'),
                  controller: _confirmationController,
                  enabled: !isBusy,
                  decoration: InputDecoration(
                    labelText: 'Type $requiredConfirmation',
                    filled: true,
                    fillColor: surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: border),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('delete_account_reason_input'),
                  controller: _reasonController,
                  enabled: !isBusy,
                  maxLength: 255,
                  decoration: InputDecoration(
                    labelText: 'Reason (optional)',
                    filled: true,
                    fillColor: surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: border),
                    ),
                  ),
                ),
                if (widget.accountController.errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    widget.accountController.errorMessage!,
                    key: const Key('delete_account_error'),
                    style: const TextStyle(
                      color: AppColors.statusError,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (usePasswordReauth)
                  FilledButton(
                    key: const Key('delete_account_submit_button'),
                    onPressed:
                        (_isPhraseValid &&
                            _passwordController.text.isNotEmpty &&
                            !isBusy)
                        ? _submitPasswordDeletion
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.statusError,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Text('Verify Password & Delete Account'),
                  )
                else if (widget.accountController.usesWebSignInButton) ...[
                  if (_isPhraseValid && !isBusy && profile != null) ...[
                    Text(
                      'Click below to verify with Google and permanently delete your account:',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.statusError,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    GoogleWebSignInButton(
                      accountController: widget.accountController,
                      busyLabel: 'Verifying & Deleting...',
                      onIdToken: (idToken) async {
                        final result = await widget.accountController
                            .deleteAccountWithWebIdToken(
                              idToken: idToken,
                              confirmation: _confirmationController.text.trim(),
                              reason: _reasonController.text.trim().isEmpty
                                  ? null
                                  : _reasonController.text.trim(),
                            );
                        _handleDeletionResult(result);
                      },
                    ),
                  ] else
                    FilledButton(
                      key: const Key('delete_account_submit_button'),
                      onPressed: null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.statusError,
                        foregroundColor: AppColors.white,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      child: isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Text(
                              'Type DELETE MY ACCOUNT to verify with Google',
                            ),
                    ),
                ] else
                  FilledButton(
                    key: const Key('delete_account_submit_button'),
                    onPressed: (_isPhraseValid && !isBusy && profile != null)
                        ? _submitDeletion
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.statusError,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Text('Verify with Google & Delete Account'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
