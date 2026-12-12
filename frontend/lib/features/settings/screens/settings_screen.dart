import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/settings/reading_prefs.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/reveal.dart';
import '../../account/controllers/account_controller.dart';
import '../../account/screens/account_profile_screen.dart';
import '../../account/screens/active_sessions_screen.dart';
import '../../account/screens/delete_account_screen.dart';
import '../../account/screens/email_login_screen.dart';
import '../../account/screens/register_screen.dart';
import '../../account/widgets/google_web_sign_in_button.dart';
import 'about_screen.dart';

class SettingsScreen extends StatefulWidget {
  final ThemeController themeController;
  final LanguageController? languageController;
  final AccountController? accountController;

  const SettingsScreen({
    super.key,
    required this.themeController,
    this.languageController,
    this.accountController,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AccountController _accountController;
  bool _ownsAccountController = false;

  @override
  void initState() {
    super.initState();
    ReadingPrefs.load();
    if (widget.accountController != null) {
      _accountController = widget.accountController!;
      _ownsAccountController = false;
    } else {
      _accountController = AccountController(
        onLanguageSynced: (lang) =>
            widget.languageController?.setDefaultLanguage(lang),
      );
      _ownsAccountController = true;
    }
  }

  @override
  void dispose() {
    if (_ownsAccountController) {
      _accountController.dispose();
    }
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    final ok = await _accountController.signInWithGoogle();
    _showSignInOutcome(ok);
  }

  void _showSignInOutcome(bool ok) {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (ok && _accountController.profile != null) {
      final p = _accountController.profile!;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Signed in as ${p.displayName} (${p.publicUserId})'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else if (_accountController.errorMessage != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_accountController.errorMessage!),
          backgroundColor: AppColors.statusError,
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    await _accountController.logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final line = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    Widget group(int order, String title, Widget child, {String? note}) =>
        Reveal(
          order: order,
          child: Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.legislationHeadline(
                    context,
                    color: ink,
                  ).copyWith(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                if (note != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: sub,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                child,
              ],
            ),
          ),
        );

    Widget option(Key key, String label, bool on, VoidCallback onTap) =>
        InkWell(
          key: key,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      color: ink,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: AppMotion.icon,
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? gold : Colors.transparent,
                    border: Border.all(color: on ? gold : line, width: 2),
                  ),
                ),
              ],
            ),
          ),
        );

    Widget info(
      String title,
      String body, {
      Key? key,
      VoidCallback? onTap,
      bool chevron = false,
    }) => InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: sub,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            if (chevron) Icon(Icons.arrow_forward_ios, size: 14, color: sub),
          ],
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.themeController,
            if (widget.languageController != null) widget.languageController!,
            _accountController,
            ReadingPrefs.scale,
          ]),
          builder: (context, _) {
            final mode = widget.themeController.themeMode;
            final lang =
                widget.languageController?.defaultLanguage ??
                LanguageController.english;
            final scale = ReadingPrefs.scale.value;
            final profile = _accountController.profile;
            final surface = isDark
                ? AppColors.darkSurface
                : AppColors.lightSurface;
            final cardBorder = isDark
                ? AppColors.darkBorder
                : AppColors.lightBorder;
            final accountWidget =
                _accountController.isRegistered && profile != null
                ? Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.champagneTintDark
                                        : AppColors.champagneCreamPill,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    profile.publicUserId,
                                    key: const Key(
                                      'settings_account_public_id',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: gold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    profile.displayName,
                                    key: const Key(
                                      'settings_account_display_name',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              profile.email,
                              key: const Key('settings_account_email'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: sub,
                              ),
                            ),
                            if (_accountController.statusNotice != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _accountController.statusNotice!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: gold,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      info(
                        'Profile',
                        'Edit display name, language preference, or switch Google account.',
                        key: const Key('settings_account_profile_tile'),
                        chevron: true,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AccountProfileScreen(
                              accountController: _accountController,
                              languageController: widget.languageController,
                            ),
                          ),
                        ),
                      ),
                      info(
                        'Active Sessions',
                        'Review signed-in devices or sign out remotely.',
                        key: const Key('settings_account_sessions_tile'),
                        chevron: true,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ActiveSessionsScreen(
                              accountController: _accountController,
                            ),
                          ),
                        ),
                      ),
                      info(
                        'Sign Out',
                        'Return to Guest mode while keeping local bookmarks & history.',
                        key: const Key('settings_account_signout_tile'),
                        onTap: _accountController.isBusy
                            ? null
                            : _confirmSignOut,
                      ),
                      info(
                        'Delete Account',
                        'Permanently close your registered Nyaya Mitra account.',
                        key: const Key('settings_account_delete_tile'),
                        chevron: true,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => DeleteAccountScreen(
                              accountController: _accountController,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkSurfaceVariant
                                    : AppColors.lightSurfaceVariant,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _accountController.state ==
                                        AccountAuthState.sessionExpired
                                    ? 'Session Expired'
                                    : 'Guest',
                                key: const Key('settings_account_status_label'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _accountController.statusNotice ??
                              'Browsing as Guest. English & available Telugu laws, bookmarks, and reading history work on this device without signing in.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: sub,
                            height: 1.45,
                          ),
                        ),
                        if (_accountController.errorMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _accountController.errorMessage!,
                            key: const Key('settings_account_error'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.statusError,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (_accountController.usesWebSignInButton)
                          GoogleWebSignInButton(
                            accountController: _accountController,
                            onIdToken: (idToken) async {
                              final ok = await _accountController
                                  .signInWithWebIdToken(idToken);
                              _showSignInOutcome(ok);
                            },
                          )
                        else
                          FilledButton.icon(
                            key: const Key('settings_google_signin_button'),
                            onPressed: _accountController.isBusy
                                ? null
                                : _handleGoogleSignIn,
                            style: FilledButton.styleFrom(
                              backgroundColor: isDark
                                  ? AppColors.antiqueGoldLight
                                  : AppColors.legalNavy,
                              foregroundColor: isDark
                                  ? AppColors.darkBackground
                                  : AppColors.white,
                              minimumSize: const Size.fromHeight(46),
                            ),
                            icon: _accountController.isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.login_rounded, size: 18),
                            label: Text(
                              _accountController.state ==
                                      AccountAuthState.signingIn
                                  ? 'Signing in...'
                                  : 'Continue with Google',
                            ),
                          ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final emailBtn = OutlinedButton.icon(
                              key: const Key('settings_email_signin_button'),
                              onPressed: _accountController.isBusy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => EmailLoginScreen(
                                          accountController: _accountController,
                                        ),
                                      ),
                                    ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              icon: const Icon(Icons.email_outlined, size: 17),
                              label: const Text('Email Sign In'),
                            );
                            final registerBtn = OutlinedButton(
                              key: const Key('settings_register_button'),
                              onPressed: _accountController.isBusy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => RegisterScreen(
                                          accountController: _accountController,
                                        ),
                                      ),
                                    ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              child: const Text('Create Account'),
                            );
                            if (constraints.maxWidth >= 280) {
                              return Row(
                                children: [
                                  Expanded(child: emailBtn),
                                  const SizedBox(width: 8),
                                  Expanded(child: registerBtn),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                emailBtn,
                                const SizedBox(height: 8),
                                registerBtn,
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  );
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader(
                    title: 'Settings',
                    subtitle: 'Personalise your Nyaya Mitra experience.',
                    backdrop: false,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        group(1, 'Account', accountWidget),
                        group(
                          2,
                          'Appearance',
                          Column(
                            children: [
                              option(
                                const Key('theme_radio_light'),
                                'Light',
                                mode == ThemeMode.light,
                                () => widget.themeController.setThemeMode(
                                  ThemeMode.light,
                                ),
                              ),
                              option(
                                const Key('theme_radio_dark'),
                                'Dark',
                                mode == ThemeMode.dark,
                                () => widget.themeController.setThemeMode(
                                  ThemeMode.dark,
                                ),
                              ),
                              option(
                                const Key('theme_radio_system'),
                                'System Default',
                                mode == ThemeMode.system,
                                () => widget.themeController.setThemeMode(
                                  ThemeMode.system,
                                ),
                              ),
                            ],
                          ),
                        ),
                        group(
                          3,
                          'Language',
                          Column(
                            children: [
                              option(
                                const Key('language_radio_en'),
                                'English',
                                lang == LanguageController.english,
                                () => widget.languageController
                                    ?.setDefaultLanguage(
                                      LanguageController.english,
                                    ),
                              ),
                              option(
                                const Key('language_radio_te'),
                                'తెలుగు (Telugu)',
                                lang == LanguageController.telugu,
                                () => widget.languageController
                                    ?.setDefaultLanguage(
                                      LanguageController.telugu,
                                    ),
                              ),
                            ],
                          ),
                          note:
                              'Default language for reading statutes. The app interface stays in English, and each section can override this.',
                        ),
                        group(
                          4,
                          'Reading Experience',
                          Row(
                            children: [
                              for (final e in ReadingPrefs.levels.entries)
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: e.key == 'Large' ? 0 : 8,
                                    ),
                                    child: GestureDetector(
                                      key: Key(
                                        'text_size_${e.key.toLowerCase()}',
                                      ),
                                      onTap: () => ReadingPrefs.set(e.value),
                                      child: AnimatedContainer(
                                        duration: AppMotion.tab,
                                        curve: AppMotion.move,
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: scale == e.value
                                              ? gold
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: scale == e.value
                                                ? gold
                                                : line,
                                          ),
                                        ),
                                        child: Text(
                                          e.key,
                                          style: TextStyle(
                                            fontWeight: scale == e.value
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: scale == e.value
                                                ? (isDark
                                                      ? AppColors.darkBackground
                                                      : AppColors.legalNavy)
                                                : ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          note: 'Text size for statutory text.',
                        ),
                        group(
                          5,
                          'Data & Privacy',
                          Column(
                            children: [
                              info('Bookmarks', 'Saved on this device.'),
                              info(
                                'Reading history',
                                'Recently opened provisions are saved on this device.',
                              ),
                            ],
                          ),
                        ),
                        group(
                          6,
                          'Legal',
                          Column(
                            children: [
                              info(
                                'Legal disclaimer',
                                'Informational reference only, not legal advice.',
                                key: const Key('settings_disclaimer_tile'),
                                chevron: true,
                                onTap: () => showDialog(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text(
                                      'Legal Information Disclaimer',
                                    ),
                                    content: const SingleChildScrollView(
                                      child: Text(
                                        'Nyaya Mitra is an independent legal-information reference tool. It does not constitute legal advice or formal representation.\n\nTelugu translations have been prepared independently by Nyaya Mitra and may contain errors. Always consult the official Gazette of India or a qualified advocate for authoritative interpretation.',
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(),
                                        child: const Text('Understood'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              info(
                                'Statutory source',
                                'Based on the original source document used by the app.',
                              ),
                              info(
                                'Translation notice',
                                'Telugu translation is independently prepared by Nyaya Mitra.',
                              ),
                            ],
                          ),
                        ),
                        group(
                          7,
                          'About Nyaya Mitra',
                          info(
                            'About',
                            'Version, source attribution and translation notices',
                            key: const Key('settings_about_tile'),
                            chevron: true,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const AboutScreen(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
