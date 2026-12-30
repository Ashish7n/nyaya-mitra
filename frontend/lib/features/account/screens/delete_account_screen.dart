import '../../../shared/widgets/app_snack.dart';
import '../widgets/auth_form_widgets.dart';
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
      AppSnack.show(
        context,
        'Account ${result.retiredPublicUserId} permanently deleted. Local bookmarks & history preserved.',
        kind: SnackKind.success,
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
    const danger = AppColors.danger;

    Widget heading(String t) => Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 8),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Text(
        t,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink),
      ),
    );

    Widget consequence(String text, {required bool keeps}) {
      final c = keeps ? AppColors.statusSuccess : danger;
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 20,
              height: 20,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: c, width: 1.5),
              ),
              child: Icon(
                keeps ? Icons.check_rounded : Icons.close_rounded,
                size: 12,
                color: c,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 14, height: 1.5, color: ink),
              ),
            ),
          ],
        ),
      );
    }

    ButtonStyle dangerStyle() => FilledButton.styleFrom(
      backgroundColor: danger,
      foregroundColor: AppColors.white,
      disabledBackgroundColor: danger.withValues(alpha: 0.45),
      disabledForegroundColor: AppColors.white,
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );

    Widget busySpinner() => const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
    );

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      body: SafeArea(
        child: Column(
          children: [
            const AuthHeader(
              backKey: Key('delete_account_back_button'),
              title: 'Delete account',
              subtitle: 'This permanently closes your Nyaya Mitra account.',
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  widget.accountController,
                  _confirmationController,
                  _passwordController,
                ]),
                builder: (context, _) {
                  final profile = widget.accountController.profile;
                  final isBusy = widget.accountController.isBusy;
                  final error = widget.accountController.errorMessage;
                  final usePasswordReauth =
                      profile != null &&
                      profile.hasPassword &&
                      !profile.hasGoogle;

                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const AuthBannerMessage(
                              message: 'This cannot be undone.',
                              detail: 'Read what happens before you continue.',
                              isError: true,
                            ),
                            if (profile != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Account',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: sub,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            titleCaseName(profile.displayName),
                                            key: const Key(
                                              'delete_account_name',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: ink,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(color: border),
                                      ),
                                      child: Text(
                                        'ID ${profile.publicUserId}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.4,
                                          color: sub,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            heading('What will happen'),
                            consequence(
                              'Your account and public ID are permanently deactivated and never reused.',
                              keeps: false,
                            ),
                            consequence(
                              'Your Google sign-in link is removed and your profile details are anonymized.',
                              keeps: false,
                            ),
                            consequence(
                              'All device sessions are signed out immediately.',
                              keeps: false,
                            ),
                            const SizedBox(height: 6),
                            heading('What you keep'),
                            consequence(
                              'Bookmarks and reading history on this device stay available in Guest mode.',
                              keeps: true,
                            ),
                            const SizedBox(height: 6),
                            heading('Confirm deletion'),
                            const SizedBox(height: 10),
                            Text(
                              usePasswordReauth
                                  ? 'Type $requiredConfirmation and enter your current password to confirm.'
                                  : 'Type $requiredConfirmation and verify with your Google account to confirm.',
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: sub,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (error != null) ...[
                              AuthBannerMessage(
                                key: const Key('delete_account_error'),
                                message: error,
                                isError: true,
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (usePasswordReauth) ...[
                              AuthLabeledField(
                                label: 'Current password',
                                child: TextField(
                                  key: const Key(
                                    'delete_account_password_input',
                                  ),
                                  controller: _passwordController,
                                  enabled: !isBusy,
                                  obscureText: _obscurePassword,
                                  autofillHints: const [AutofillHints.password],
                                  decoration: InputDecoration(
                                    hintText: 'Current password',
                                    suffixIcon: IconButton(
                                      icon: PasswordVisibilityIcon(
                                        obscured: _obscurePassword,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            AuthLabeledField(
                              label: 'Type $requiredConfirmation',
                              child: TextField(
                                key: const Key(
                                  'delete_account_confirmation_input',
                                ),
                                controller: _confirmationController,
                                enabled: !isBusy,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  hintText: requiredConfirmation,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            AuthLabeledField(
                              label: 'Reason (optional)',
                              child: TextField(
                                key: const Key('delete_account_reason_input'),
                                controller: _reasonController,
                                enabled: !isBusy,
                                maxLength: 255,
                                decoration: const InputDecoration(
                                  hintText: 'Tell us why you are leaving',
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (usePasswordReauth)
                              FilledButton(
                                key: const Key('delete_account_submit_button'),
                                onPressed:
                                    (_isPhraseValid &&
                                        _passwordController.text.isNotEmpty &&
                                        !isBusy)
                                    ? _submitPasswordDeletion
                                    : null,
                                style: dangerStyle(),
                                child: isBusy
                                    ? busySpinner()
                                    : const Text('Delete account'),
                              )
                            else if (widget
                                .accountController
                                .usesWebSignInButton) ...[
                              if (_isPhraseValid &&
                                  !isBusy &&
                                  profile != null) ...[
                                const Text(
                                  'Verify with Google below to permanently delete your account.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: danger,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                GoogleWebSignInButton(
                                  accountController: widget.accountController,
                                  busyLabel: 'Verifying & Deleting...',
                                  onIdToken: (idToken) async {
                                    final result = await widget
                                        .accountController
                                        .deleteAccountWithWebIdToken(
                                          idToken: idToken,
                                          confirmation: _confirmationController
                                              .text
                                              .trim(),
                                          reason:
                                              _reasonController.text
                                                  .trim()
                                                  .isEmpty
                                              ? null
                                              : _reasonController.text.trim(),
                                        );
                                    _handleDeletionResult(result);
                                  },
                                ),
                              ] else
                                FilledButton(
                                  key: const Key(
                                    'delete_account_submit_button',
                                  ),
                                  onPressed: null,
                                  style: dangerStyle(),
                                  child: isBusy
                                      ? busySpinner()
                                      : const Text(
                                          'Verify with Google and delete account',
                                        ),
                                ),
                            ] else
                              FilledButton(
                                key: const Key('delete_account_submit_button'),
                                onPressed:
                                    (_isPhraseValid &&
                                        !isBusy &&
                                        profile != null)
                                    ? _submitDeletion
                                    : null,
                                style: dangerStyle(),
                                child: isBusy
                                    ? busySpinner()
                                    : const Text(
                                        'Verify with Google and delete account',
                                      ),
                              ),
                            const SizedBox(height: 6),
                            TextButton(
                              key: const Key('delete_account_cancel_button'),
                              onPressed: isBusy
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                              child: Text(
                                'Keep my account',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
