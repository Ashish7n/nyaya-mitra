import 'package:flutter/material.dart';

import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../sections/widgets/language_selector.dart';
import '../controllers/account_controller.dart';
import '../widgets/google_web_sign_in_button.dart';
import 'change_password_screen.dart';

/// Displays and updates the signed-in user's Nyaya Mitra profile (`NM` ID,
/// editable display name, preferred language, and read-only email).
class AccountProfileScreen extends StatefulWidget {
  final AccountController accountController;
  final LanguageController? languageController;

  const AccountProfileScreen({
    super.key,
    required this.accountController,
    this.languageController,
  });

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String _selectedLanguage;
  String? _seededUserId;

  @override
  void initState() {
    super.initState();
    final profile = widget.accountController.profile;
    _seededUserId = profile?.publicUserId;
    _nameController = TextEditingController(text: profile?.displayName ?? '');
    _selectedLanguage =
        profile?.preferredLanguage ??
        widget.languageController?.defaultLanguage ??
        LanguageController.english;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.accountController.isRegistered) {
        widget.accountController.refreshProfile();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await widget.accountController.updateProfile(
      displayName: _nameController.text.trim(),
      preferredLanguage: _selectedLanguage,
    );
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (ok) {
      await widget.languageController?.setDefaultLanguage(_selectedLanguage);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Profile updated.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.accountController.errorMessage ??
                'Failed to update profile.',
          ),
          backgroundColor: AppColors.statusError,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _switchGoogleAccount() async {
    final switched = await widget.accountController.switchAccount();
    _handleSwitchResult(switched);
  }

  void _handleSwitchResult(bool switched) {
    if (!mounted) return;

    final profile = widget.accountController.profile;
    if (switched && profile != null) {
      _seededUserId = profile.publicUserId;
      _nameController.text = profile.displayName;
      setState(() {
        _selectedLanguage = profile.preferredLanguage;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Switched to ${profile.displayName} (${profile.publicUserId}). Local bookmarks & history preserved.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account Profile'),
        foregroundColor: ink,
        iconTheme: IconThemeData(color: ink),
      ),
      body: ListenableBuilder(
        listenable: widget.accountController,
        builder: (context, _) {
          final profile = widget.accountController.profile;
          if (profile == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'No registered account is currently signed in.',
                      style: theme.textTheme.bodyLarge?.copyWith(color: ink),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Back to Settings'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (_seededUserId != profile.publicUserId) {
            _seededUserId = profile.publicUserId;
            _nameController.text = profile.displayName;
            _selectedLanguage = profile.preferredLanguage;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                    boxShadow: AppColors.editorialShadows(isDark),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.champagneTintDark
                                  : AppColors.champagneCreamPill,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: gold.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              profile.publicUserId,
                              key: const Key('profile_public_user_id'),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: isDark
                                    ? AppColors.antiqueGoldLight
                                    : AppColors.legalNavy,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.statusSuccess.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              profile.accountStatus.toUpperCase(),
                              key: const Key('profile_account_status'),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.statusSuccess,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (profile.isTestingAccount) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Staging Test Account',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: gold,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        'Email Address (Read-only)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: sub,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        profile.email,
                        key: const Key('profile_email_readonly'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Email changes require email verification and will remain locked until configured. Google profile edits never overwrite your Nyaya Mitra profile.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: sub,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'Edit Profile',
                  style: AppTypography.legislationHeadline(
                    context,
                    color: ink,
                  ).copyWith(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('profile_display_name_input'),
                        controller: _nameController,
                        maxLength: 100,
                        decoration: InputDecoration(
                          labelText: 'Display Name',
                          filled: true,
                          fillColor: surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Display name cannot be empty.';
                          }
                          if (trimmed.length > 100) {
                            return 'Display name must be 100 characters or fewer.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Account Preferred Reading Language',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LanguageSelector(
                        currentLanguage: _selectedLanguage,
                        isLoading: widget.accountController.isBusy,
                        onLanguageChanged: (code) {
                          setState(() {
                            _selectedLanguage = code;
                          });
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Available Telugu translations remain accessible to everyone regardless of sign-in status.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: sub,
                          height: 1.4,
                        ),
                      ),
                      if (widget.accountController.errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          widget.accountController.errorMessage!,
                          style: const TextStyle(
                            color: AppColors.statusError,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        key: const Key('profile_save_button'),
                        onPressed: widget.accountController.isBusy
                            ? null
                            : _saveChanges,
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? AppColors.antiqueGoldLight
                              : AppColors.legalNavy,
                          foregroundColor: isDark
                              ? AppColors.darkBackground
                              : AppColors.white,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: widget.accountController.isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save Changes'),
                      ),
                      const SizedBox(height: 14),
                      if (profile.hasPassword)
                        OutlinedButton.icon(
                          key: const Key('profile_change_password_button'),
                          onPressed: widget.accountController.isBusy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ChangePasswordScreen(
                                      accountController:
                                          widget.accountController,
                                    ),
                                  ),
                                ),
                          icon: const Icon(Icons.lock_reset_outlined),
                          label: const Text('Change Password'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                          ),
                        )
                      else if (profile.hasGoogle)
                        Container(
                          key: const Key('profile_google_only_password_notice'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: border),
                          ),
                          child: Text(
                            'Google Sign-In account: no local password is set. Adding an email/password login requires a separate password-setup flow.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: sub,
                              height: 1.4,
                            ),
                          ),
                        ),
                      if (profile.hasGoogle || !profile.hasPassword) ...[
                        const SizedBox(height: 14),
                        if (widget.accountController.usesWebSignInButton) ...[
                          Text(
                            'Switch Google Account',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          GoogleWebSignInButton(
                            accountController: widget.accountController,
                            busyLabel: 'Switching account...',
                            preferContinueLabel: false,
                            onIdToken: (idToken) async {
                              final switched = await widget.accountController
                                  .switchAccountWithWebIdToken(idToken);
                              _handleSwitchResult(switched);
                            },
                          ),
                        ] else
                          OutlinedButton.icon(
                            key: const Key('profile_switch_account_button'),
                            onPressed: widget.accountController.isBusy
                                ? null
                                : _switchGoogleAccount,
                            icon: const Icon(Icons.switch_account_outlined),
                            label: const Text('Switch Google Account'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                            ),
                          ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Your bookmarks and reading history remain stored strictly on this device.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: sub,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
