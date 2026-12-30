import 'package:flutter/material.dart';
import '../../admin/admin_widgets.dart';
import '../services/admin_navigation.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snack.dart';
import '../controllers/account_controller.dart';
import '../models/account_models.dart' show titleCaseName;
import '../screens/active_sessions_screen.dart';
import '../screens/change_password_screen.dart';
import '../screens/delete_account_screen.dart';
import '../screens/edit_profile_screen.dart';
import 'google_web_sign_in_button.dart';
import '../../../core/theme/app_motion.dart';

export '../models/account_models.dart' show titleCaseName;

/// Profile of a signed-in account, as in the approved design:
/// identity block, flat Account information rows, an Edit profile button
/// (opens the Edit profile screen), Security rows, Logout and Delete account.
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
  final Future<bool> Function() onSaveChanges;
  final VoidCallback onSwitchGoogleAccount;
  final ValueChanged<bool> onHandleSwitchResult;
  final VoidCallback onConfirmSignOut;

  static const Color _brick = Color(0xFF9B3A32);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = accountController.profile!;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final goldText = isDark
        ? AppColors.antiqueGoldLight
        : AppColors.champagneGoldText;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final busy = accountController.isBusy;
    final name = titleCaseName(profile.displayName);
    final verified = profile.emailVerified;
    final language = profile.preferredLanguage == 'te'
        ? '\u0c24\u0c46\u0c32\u0c41\u0c17\u0c41'
        : 'English';

    Widget pill(String text, Color color, {Key? key}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        key: key,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );

    Widget idPill() => InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: profile.publicUserId));
        if (context.mounted) {
          AppSnack.show(context, 'Account ID copied', kind: SnackKind.success);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ID ',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: sub,
              ),
            ),
            Text(
              profile.publicUserId,
              key: const Key('profile_public_user_id'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: ink,
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.copy_rounded, size: 12, color: goldText),
          ],
        ),
      ),
    );

    // 18px heading with a hairline under it.
    Widget heading(String t) => Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Text(
        t,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink),
      ),
    );

    Widget row(String label, Widget value, {Key? key, VoidCallback? onTap}) =>
        InkWell(
          key: key,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                value,
              ],
            ),
          ),
        );
    TextStyle valueStyle() =>
        TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: sub);
    Widget goldLink(String t) => Text(
      t,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: goldText,
      ),
    );

    Widget outlined(
      String label,
      VoidCallback? onTap, {
      required Key key,
      Color? borderColor,
      Color? fill,
      Color? textColor,
      double height = 48,
    }) => OutlinedButton(
      key: key,
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: Size.fromHeight(height),
        backgroundColor: fill,
        side: BorderSide(color: borderColor ?? border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w900,
          color: textColor ?? ink,
        ),
      ),
    );

    Future<void> openEdit() => Navigator.of(context).push(
      SmoothPageRoute(
        builder: (_) => EditProfileScreen(
          accountController: accountController,
          formKey: formKey,
          nameController: nameController,
          initialLanguage: selectedLanguage,
          onLanguageChanged: onLanguageChanged,
          onSave: onSaveChanges,
        ),
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Identity
              Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: gold,
                    child: Text(
                      name.isEmpty ? 'N' : name[0],
                      style: const TextStyle(
                        fontSize: 28,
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
                          name.isEmpty ? 'Nyaya Mitra User' : name,
                          key: const Key('profile_header_name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profile.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: sub),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            idPill(),
                            pill(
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
              const SizedBox(height: 24),

              // Account information
              heading('Account information'),
              row('Display name', Text(name, style: valueStyle())),
              row(
                'Email',
                Flexible(
                  child: SelectableText(
                    profile.email,
                    key: const Key('profile_email_readonly'),
                    textAlign: TextAlign.right,
                    style: valueStyle(),
                  ),
                ),
              ),
              row(
                'Verification',
                pill(
                  verified ? 'Verified' : 'Not verified',
                  verified ? AppColors.statusSuccess : _brick,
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
                    'Test account',
                    style: valueStyle().copyWith(color: goldText),
                  ),
                ),
              const SizedBox(height: 12),
              outlined(
                'Edit profile',
                busy ? null : openEdit,
                key: const Key('profile_edit_button'),
                borderColor: gold,
                textColor: goldText,
                height: 46,
              ),
              const SizedBox(height: 24),

              // Security
              if (canEditContent(profile.role))
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: AdminCard(
                    onTap: () => openAdminPanel(context),
                    child: Row(
                      children: [
                        Icon(
                          Icons.admin_panel_settings_outlined,
                          color: goldText,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Admin panel',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                profile.role == 'admin'
                                    ? 'Review requests and manage access'
                                    : 'Track your content requests',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward, color: goldText, size: 20),
                      ],
                    ),
                  ),
                ),
              heading('Security'),
              if (profile.hasPassword)
                row(
                  'Change password',
                  goldLink('Open'),
                  key: const Key('profile_change_password_button'),
                  onTap: busy
                      ? null
                      : () => Navigator.of(context).push(
                          SmoothPageRoute(
                            builder: (_) => ChangePasswordScreen(
                              accountController: accountController,
                            ),
                          ),
                        ),
                )
              else if (profile.hasGoogle)
                Container(
                  key: const Key('profile_google_only_password_notice'),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: border)),
                  ),
                  child: Text(
                    'Google Sign-In account: no local password is set, so there is nothing to change here.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: sub),
                  ),
                ),
              row(
                'Active sessions',
                goldLink('View'),
                key: const Key('settings_account_sessions_tile'),
                onTap: () => Navigator.of(context).push(
                  SmoothPageRoute(
                    builder: (_) => ActiveSessionsScreen(
                      accountController: accountController,
                    ),
                  ),
                ),
              ),
              if (profile.hasGoogle || !profile.hasPassword)
                if (accountController.usesWebSignInButton)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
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
                  row(
                    'Switch Google account',
                    goldLink('Open'),
                    key: const Key('profile_switch_account_button'),
                    onTap: busy ? null : onSwitchGoogleAccount,
                  ),
              const SizedBox(height: 24),

              outlined(
                'Logout',
                busy ? null : onConfirmSignOut,
                key: const Key('settings_account_signout_tile'),
                fill: surface,
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('settings_account_delete_tile'),
                onPressed: () => Navigator.of(context).push(
                  SmoothPageRoute(
                    builder: (_) => DeleteAccountScreen(
                      accountController: accountController,
                    ),
                  ),
                ),
                child: const Text(
                  'Delete account',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _brick,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Your bookmarks and reading history remain stored on this device.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.4, color: sub),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
