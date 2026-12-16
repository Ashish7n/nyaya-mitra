import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../sections/widgets/language_selector.dart';
import '../controllers/account_controller.dart';
import '../screens/active_sessions_screen.dart';
import '../screens/change_password_screen.dart';
import '../screens/delete_account_screen.dart';
import 'google_web_sign_in_button.dart';

/// Profile view shown when the user is signed in to a Nyaya Mitra account.
class ProfileRegisteredView extends StatelessWidget {
  const ProfileRegisteredView({
    super.key,
    required this.accountController,
    required this.formKey,
    required this.nameController,
    required this.selectedLanguage,
    required this.onLanguageChanged,
    required this.onSaveChanges,
    required this.onSwitchGoogleAccount,
    required this.onHandleSwitchResult,
    required this.onConfirmSignOut,
  });

  final AccountController accountController;
  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final String selectedLanguage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onSaveChanges;
  final VoidCallback onSwitchGoogleAccount;
  final ValueChanged<bool> onHandleSwitchResult;
  final VoidCallback onConfirmSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final profile = accountController.profile!;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final busy = accountController.isBusy;
    final name = profile.displayName.trim();
    final initial = name.isEmpty ? 'N' : name[0].toUpperCase();
    final verified = profile.emailVerified;
    final language = profile.preferredLanguage == 'te'
        ? '\u0c24\u0c46\u0c32\u0c41\u0c17\u0c41 (Telugu)'
        : 'English';

    Widget chip(String text, Color color, {Key? key}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        key: key,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );

    Widget row(String label, Widget value, {bool first = false}) => Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: sub,
              ),
            ),
          ),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );

    TextStyle valueStyle() =>
        TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink);

    Widget sectionTitle(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: AppTypography.legislationHeadline(
          context,
          color: ink,
        ).copyWith(fontSize: 19, fontWeight: FontWeight.w900),
      ),
    );

    Widget tile(
      String label,
      String body,
      Key key,
      VoidCallback? onTap, {
      bool danger = false,
      bool chevron = true,
      IconData? icon,
    }) => InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: border)),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 20,
                color: danger ? const Color(0xFF9B3A32) : gold,
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: danger ? const Color(0xFF9B3A32) : ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(fontSize: 13, height: 1.5, color: sub),
                  ),
                ],
              ),
            ),
            if (chevron) Icon(Icons.arrow_forward_ios, size: 14, color: sub),
          ],
        ),
      ),
    );

    BoxDecoration card() => BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: avatar, name, account ID and status
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: gold,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.legalNavy,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Nyaya Mitra user' : name,
                      key: const Key('profile_header_name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.legislationHeadline(
                        context,
                        color: ink,
                      ).copyWith(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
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
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: isDark
                                  ? AppColors.antiqueGoldLight
                                  : AppColors.legalNavy,
                            ),
                          ),
                        ),
                        chip(
                          profile.accountStatus.toUpperCase(),
                          AppColors.statusSuccess,
                          key: const Key('profile_account_status'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Account information (row based)
          sectionTitle('Account information'),
          Container(
            decoration: card(),
            child: Column(
              children: [
                row(
                  'Display name',
                  Text(name, style: valueStyle(), textAlign: TextAlign.right),
                  first: true,
                ),
                row(
                  'Account ID',
                  Text(profile.publicUserId, style: valueStyle()),
                ),
                row(
                  'Email',
                  SelectableText(
                    profile.email,
                    key: const Key('profile_email_readonly'),
                    textAlign: TextAlign.right,
                    style: valueStyle(),
                  ),
                ),
                row(
                  'Verification',
                  chip(
                    verified ? 'VERIFIED' : 'NOT VERIFIED',
                    verified
                        ? AppColors.statusSuccess
                        : const Color(0xFF9B3A32),
                    key: const Key('profile_verification_status'),
                  ),
                ),
                row(
                  'Reading language',
                  Text(
                    language,
                    key: const Key('profile_language_value'),
                    style: valueStyle(),
                  ),
                ),
                if (profile.isTestingAccount)
                  row(
                    'Account type',
                    Text(
                      'Staging test account',
                      style: valueStyle().copyWith(color: gold),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Email changes require email verification and will remain locked until configured.',
            style: theme.textTheme.bodySmall?.copyWith(color: sub, height: 1.4),
          ),
          const SizedBox(height: 24),

          // Edit profile
          sectionTitle('Edit profile'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: card(),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('profile_display_name_input'),
                    controller: nameController,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Display Name',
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
                    'Preferred reading language',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LanguageSelector(
                    currentLanguage: selectedLanguage,
                    isLoading: busy,
                    onLanguageChanged: (code) => onLanguageChanged(code),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Telugu text is available for BNS. BNSS and BSA are shown in English.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: sub,
                      height: 1.4,
                    ),
                  ),
                  if (accountController.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      accountController.errorMessage!,
                      style: const TextStyle(
                        color: Color(0xFF9B3A32),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('profile_save_button'),
                    onPressed: busy ? null : onSaveChanges,
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: AppColors.legalNavy,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Save Changes',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Security
          sectionTitle('Security'),
          Container(
            decoration: card(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (profile.hasPassword)
                  tile(
                    'Change password',
                    'Update the password for your account.',
                    const Key('profile_change_password_button'),
                    busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChangePasswordScreen(
                                accountController: accountController,
                              ),
                            ),
                          ),
                    icon: Icons.lock_reset_outlined,
                  )
                else if (profile.hasGoogle)
                  Container(
                    key: const Key('profile_google_only_password_notice'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Google Sign-In account: no local password is set, so there is nothing to change here.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: sub,
                        height: 1.5,
                      ),
                    ),
                  ),
                tile(
                  'Active sessions',
                  'Review signed-in devices or sign out remotely.',
                  const Key('settings_account_sessions_tile'),
                  () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ActiveSessionsScreen(
                        accountController: accountController,
                      ),
                    ),
                  ),
                  icon: Icons.devices_other_outlined,
                ),
                tile(
                  'Sign out',
                  'Return to Guest mode while keeping local bookmarks and history.',
                  const Key('settings_account_signout_tile'),
                  busy ? null : onConfirmSignOut,
                  icon: Icons.logout_rounded,
                  chevron: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Account actions
          sectionTitle('Account actions'),
          Container(
            decoration: card(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (profile.hasGoogle || !profile.hasPassword) ...[
                  if (accountController.usesWebSignInButton)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Text(
                            'Switch Google Account',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          GoogleWebSignInButton(
                            accountController: accountController,
                            busyLabel: 'Switching account...',
                            preferContinueLabel: false,
                            onIdToken: (idToken) async {
                              final switched = await accountController
                                  .switchAccountWithWebIdToken(idToken);
                              onHandleSwitchResult(switched);
                            },
                          ),
                        ],
                      ),
                    )
                  else
                    tile(
                      'Switch Google account',
                      'Sign in with a different Google account.',
                      const Key('profile_switch_account_button'),
                      busy ? null : onSwitchGoogleAccount,
                      icon: Icons.switch_account_outlined,
                    ),
                ],
                tile(
                  'Delete account',
                  'Permanently close your registered Nyaya Mitra account.',
                  const Key('settings_account_delete_tile'),
                  () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DeleteAccountScreen(
                        accountController: accountController,
                      ),
                    ),
                  ),
                  danger: true,
                  icon: Icons.delete_outline_rounded,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Your bookmarks and reading history remain stored on this device.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: sub, height: 1.4),
          ),
        ],
      ),
    );
  }
}
