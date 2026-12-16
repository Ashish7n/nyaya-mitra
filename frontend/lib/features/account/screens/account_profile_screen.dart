import '../../../shared/widgets/app_snack.dart';
import '../../../shared/widgets/page_header.dart';
import 'package:flutter/material.dart';

import '../../../core/language/language_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../widgets/profile_guest_view.dart';
import '../widgets/profile_registered_view.dart';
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
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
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
            Expanded(
              child: ListenableBuilder(
                listenable: widget.accountController,
                builder: (context, _) {
                  final profile = widget.accountController.profile;
                  if (profile == null) {
                    if (_hadProfile) {
                      // Signed out or account deleted: return to Settings.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted &&
                            (ModalRoute.of(context)?.isCurrent ?? false) &&
                            Navigator.of(context).canPop()) {
                          ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
                          Navigator.of(context).pop();
                        }
                      });
                    }
                    return ProfileGuestView(
                    accountController: widget.accountController,
                    onGoogleSignIn: _googleSignIn,
                  );
                  }
                  _hadProfile = true;
                  if (_seededUserId != profile.publicUserId) {
                    _seededUserId = profile.publicUserId;
                    _nameController.text = profile.displayName;
                    _selectedLanguage = profile.preferredLanguage;
                  }

                  return ProfileRegisteredView(
                    accountController: widget.accountController,
                    formKey: _formKey,
                    nameController: _nameController,
                    selectedLanguage: _selectedLanguage,
                    onLanguageChanged: (lang) =>
                        setState(() => _selectedLanguage = lang),
                    onSaveChanges: _saveChanges,
                    onSwitchGoogleAccount: _switchGoogleAccount,
                    onHandleSwitchResult: _handleSwitchResult,
                    onConfirmSignOut: _confirmSignOut,
                  );
                },
              ),
            ),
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
          'You will return to the Welcome screen. Bookmarks and reading history stored on this device remain untouched.',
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
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

}
