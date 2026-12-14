import '../../../shared/widgets/app_snack.dart';
import 'register_screen.dart';
import 'email_login_screen.dart';
import 'delete_account_screen.dart';
import 'active_sessions_screen.dart';
import '../../../shared/widgets/page_header.dart';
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

    if (ok) {
      await widget.languageController?.setDefaultLanguage(_selectedLanguage);
      if (!mounted) return;
      AppSnack.show(context, 'Profile updated.', kind: SnackKind.success);
    } else {
      AppSnack.show(
        context,
        widget.accountController.errorMessage ?? 'Failed to update profile.',
        kind: SnackKind.error,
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
      AppSnack.show(
      context,
      'Switched to ${profile.displayName} (${profile.publicUserId}). Local bookmarks & history preserved.',
      kind: SnackKind.success,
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
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageHeader(
              title: 'Profile',
              subtitle: widget.accountController.isRegistered
                  ? 'Your Nyaya Mitra account.'
                  : 'You are using Nyaya Mitra as a guest.',
              backdrop: false,
              horizontal: 16,
              leading: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: IconButton(
                  key: const Key('profile_back_button'),
                  tooltip: 'Back',
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  padding: EdgeInsets.zero,
                  icon: Text(
                    '\u2190',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(child: ListenableBuilder(
        listenable: widget.accountController,
        builder: (context, _) {
          final profile = widget.accountController.profile;
          if (profile == null) {
            if (_hadProfile) {
              // Signed out or account deleted: return to Settings.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              });
            }
            return _buildGuest(context, theme, isDark);
          }
          _hadProfile = true;
          if (_seededUserId != profile.publicUserId) {
            _seededUserId = profile.publicUserId;
            _nameController.text = profile.displayName;
            _selectedLanguage = profile.preferredLanguage;
          }

          return _buildRegistered(context, theme, isDark);
        },
      )),
          ],
        ),
      ),
    );
  }

  bool _hadProfile = false;

  Future<void> _googleSignIn() async {
    final ok = await widget.accountController.signInWithGoogle();
    if (!mounted) return;
    final error = widget.accountController.errorMessage;
    if (ok && widget.accountController.profile != null) {
      final p = widget.accountController.profile!;
      AppSnack.show(
        context,
        'Signed in as ${p.displayName} (${p.publicUserId})',
        kind: SnackKind.success,
      );
    } else if (error != null) {
      AppSnack.show(context, error, kind: SnackKind.error);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out of Nyaya Mitra?'),
        content: const Text(
          'You will return to Guest mode. Bookmarks and reading history stored on this device remain untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.accountController.logout();
  }

  Widget _buildGuest(BuildContext context, ThemeData theme, bool isDark) {
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final busy = widget.accountController.isBusy;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: gold,
                child: const Text(
                  'G',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.legalNavy,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Guest',
                    key: const Key('profile_guest_label'),
                    style: AppTypography.legislationHeadline(
                      context,
                      color: ink,
                    ).copyWith(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'GUEST ACCESS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: gold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Text(
              'Guest access lets you read every law, search and save bookmarks on this device. Creating an account is optional, and your bookmarks and reading history stay on this device.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: sub,
                height: 1.6,
              ),
            ),
          ),
          if (widget.accountController.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              widget.accountController.errorMessage!,
              key: const Key('settings_account_error'),
              style: const TextStyle(color: Color(0xFF9B3A32), fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('settings_register_button'),
            onPressed: busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RegisterScreen(
                        accountController: widget.accountController,
                      ),
                    ),
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: AppColors.legalNavy,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Create account',
              style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.accountController.usesWebSignInButton)
            GoogleWebSignInButton(
              accountController: widget.accountController,
              onIdToken: (idToken) async {
                await widget.accountController.signInWithWebIdToken(idToken);
              },
            )
          else
            OutlinedButton(
              key: const Key('settings_google_signin_button'),
              onPressed: busy ? null : _googleSignIn,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                widget.accountController.state == AccountAuthState.signingIn
                    ? 'Signing in...'
                    : 'Continue with Google',
              ),
            ),
          const SizedBox(height: 12),
          TextButton(
            key: const Key('settings_email_signin_button'),
            onPressed: busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EmailLoginScreen(
                        accountController: widget.accountController,
                      ),
                    ),
                  ),
            child: const Text('Login with Email'),
          ),
        ],
      ),
    );
  }

  Widget _buildRegistered(BuildContext context, ThemeData theme, bool isDark) {
    final profile = widget.accountController.profile!;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final busy = widget.accountController.isBusy;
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
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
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
        decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: danger ? const Color(0xFF9B3A32) : gold),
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
                  Text(body, style: TextStyle(fontSize: 13, height: 1.5, color: sub)),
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
                            border: Border.all(color: gold.withValues(alpha: 0.4)),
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
                row('Display name', Text(name, style: valueStyle(), textAlign: TextAlign.right), first: true),
                row('Account ID', Text(profile.publicUserId, style: valueStyle())),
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
                    verified ? AppColors.statusSuccess : const Color(0xFF9B3A32),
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
                    Text('Staging test account', style: valueStyle().copyWith(color: gold)),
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
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('profile_display_name_input'),
                    controller: _nameController,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Display Name'),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return 'Display name cannot be empty.';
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
                    currentLanguage: _selectedLanguage,
                    isLoading: busy,
                    onLanguageChanged: (code) {
                      setState(() => _selectedLanguage = code);
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Telugu text is available for BNS. BNSS and BSA are shown in English.',
                    style: theme.textTheme.bodySmall?.copyWith(color: sub, height: 1.4),
                  ),
                  if (widget.accountController.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      widget.accountController.errorMessage!,
                      style: const TextStyle(color: Color(0xFF9B3A32), fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('profile_save_button'),
                    onPressed: busy ? null : _saveChanges,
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
                                accountController: widget.accountController,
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
                      style: theme.textTheme.bodySmall?.copyWith(color: sub, height: 1.5),
                    ),
                  ),
                tile(
                  'Active sessions',
                  'Review signed-in devices or sign out remotely.',
                  const Key('settings_account_sessions_tile'),
                  () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ActiveSessionsScreen(
                        accountController: widget.accountController,
                      ),
                    ),
                  ),
                  icon: Icons.devices_other_outlined,
                ),
                tile(
                  'Sign out',
                  'Return to Guest mode while keeping local bookmarks and history.',
                  const Key('settings_account_signout_tile'),
                  busy ? null : _confirmSignOut,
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
                  if (widget.accountController.usesWebSignInButton)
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
                            accountController: widget.accountController,
                            busyLabel: 'Switching account...',
                            preferContinueLabel: false,
                            onIdToken: (idToken) async {
                              final switched = await widget.accountController
                                  .switchAccountWithWebIdToken(idToken);
                              _handleSwitchResult(switched);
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
                      busy ? null : _switchGoogleAccount,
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
                        accountController: widget.accountController,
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
