import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../widgets/auth_form_widgets.dart';
import '../widgets/profile_registered_view.dart' show titleCaseName;

/// Edit profile: grouped sections (personal details, preferences, read-only
/// account details), then Save and Cancel.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.accountController,
    required this.formKey,
    required this.nameController,
    required this.initialLanguage,
    required this.onLanguageChanged,
    required this.onSave,
  });

  final AccountController accountController;
  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final String initialLanguage;
  final ValueChanged<String> onLanguageChanged;

  /// Saves the profile and returns true on success.
  final Future<bool> Function() onSave;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late String _language = widget.initialLanguage;

  void _setLanguage(String code) {
    setState(() => _language = code);
    widget.onLanguageChanged(code);
  }

  Future<void> _save() async {
    final ok = await widget.onSave();
    if (ok && mounted) Navigator.of(context).pop();
  }

  void _cancel() {
    final profile = widget.accountController.profile;
    if (profile != null) {
      widget.nameController.text = profile.displayName;
      widget.onLanguageChanged(profile.preferredLanguage);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    const brick = Color(0xFF9B3A32);

    Widget group(String t) => Text(
      t,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.3,
        color: goldText,
      ),
    );
    Widget helper(String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(t, style: TextStyle(fontSize: 12, height: 1.4, color: sub)),
    );
    Widget readOnly(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: sub)),
          Flexible(
            child: Text(
              value,
              key: key,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: sub),
            ),
          ),
        ],
      ),
    );
    InputBorder fieldBorder(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: w),
    );
    Widget segment(String code, String label) {
      final selected = _language == code;
      return Expanded(
        child: InkWell(
          key: Key('profile_language_$code'),
          onTap: () => _setLanguage(code),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : ink,
              ),
              child: Text(label),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      body: SafeArea(
        child: Column(
          children: [
            const AuthHeader(
              backKey: Key('edit_profile_back_button'),
              title: 'Edit profile',
              subtitle: 'Update how your name appears.',
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.accountController,
                builder: (context, _) {
                  final profile = widget.accountController.profile;
                  if (profile == null) return const SizedBox.shrink();
                  final busy = widget.accountController.isBusy;
                  final error = widget.accountController.errorMessage;
                  final name = titleCaseName(profile.displayName);
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 26,
                                  backgroundColor: gold,
                                  child: Text(
                                    name.isEmpty ? 'N' : name[0],
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.legalNavy,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    'Your avatar uses the first letter of your name.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.5,
                                      color: sub,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: border),
                              ),
                              child: Form(
                                key: widget.formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    group('PERSONAL DETAILS'),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Display name',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextFormField(
                                      key: const Key(
                                        'profile_display_name_input',
                                      ),
                                      controller: widget.nameController,
                                      enabled: !busy,
                                      maxLength: 100,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: ink,
                                      ),
                                      decoration: InputDecoration(
                                        counterText: '',
                                        filled: true,
                                        fillColor: isDark
                                            ? AppColors.darkSurfaceVariant
                                            : AppColors.lightBackground,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 15,
                                              vertical: 16,
                                            ),
                                        border: fieldBorder(border),
                                        enabledBorder: fieldBorder(border),
                                        focusedBorder: fieldBorder(gold, 1.5),
                                        errorBorder: fieldBorder(brick),
                                        focusedErrorBorder: fieldBorder(
                                          brick,
                                          1.5,
                                        ),
                                        errorStyle: const TextStyle(
                                          color: brick,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      validator: (value) {
                                        final t = value?.trim() ?? '';
                                        if (t.isEmpty) {
                                          return 'Display name cannot be empty.';
                                        }
                                        if (t.length > 100) {
                                          return 'Display name must be 100 characters or fewer.';
                                        }
                                        return null;
                                      },
                                    ),
                                    helper(
                                      'Shown on your profile. First letters are capitalised automatically.',
                                    ),
                                    const SizedBox(height: 20),
                                    group('PREFERENCES'),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Reading language',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          border: Border.all(color: border),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: SizedBox(
                                          height: 46,
                                          child: LayoutBuilder(
                                            builder: (context, box) {
                                              final half = box.maxWidth / 2;
                                              return Stack(
                                                children: [
                                                  // The bar slides between the two choices.
                                                  AnimatedPositioned(
                                                    duration: const Duration(
                                                      milliseconds: 280,
                                                    ),
                                                    curve: Curves.easeOutCubic,
                                                    left: _language == 'te'
                                                        ? half
                                                        : 0,
                                                    top: 0,
                                                    bottom: 0,
                                                    width: half,
                                                    child: const ColoredBox(
                                                      color:
                                                          AppColors.legalNavy,
                                                    ),
                                                  ),
                                                  Row(
                                                    children: [
                                                      segment('en', 'English'),
                                                      segment(
                                                        'te',
                                                        '\u0c24\u0c46\u0c32\u0c41\u0c17\u0c41',
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                    helper(
                                      'Telugu text is available for BNS. BNSS and BSA are shown in English.',
                                    ),
                                    const SizedBox(height: 20),
                                    group('ACCOUNT (READ ONLY)'),
                                    const SizedBox(height: 8),
                                    readOnly('Email', profile.email),
                                    readOnly(
                                      'Account ID',
                                      profile.publicUserId,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (error != null) ...[
                              AuthBannerMessage(
                                key: const Key('profile_error_message'),
                                message: error,
                                isError: true,
                              ),
                              const SizedBox(height: 16),
                            ],
                            FilledButton(
                              key: const Key('profile_save_button'),
                              onPressed: busy ? null : _save,
                              style: FilledButton.styleFrom(
                                backgroundColor: gold,
                                foregroundColor: AppColors.legalNavy,
                                minimumSize: const Size.fromHeight(52),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Save changes',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                              key: const Key('profile_cancel_button'),
                              onPressed: busy ? null : _cancel,
                              child: Text(
                                'Cancel',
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
