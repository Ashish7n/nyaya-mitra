import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/providers/language_provider.dart';
import '../../../core/providers/reading_scale_provider.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/reveal.dart';
import '../../account/controllers/account_controller.dart';
import '../../account/providers/account_provider.dart';
import '../../account/screens/account_profile_screen.dart';
import '../../account/screens/email_login_screen.dart';
import '../../account/screens/register_screen.dart';
import '../../account/widgets/profile_registered_view.dart' show titleCaseName;
import 'about_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final ThemeController? themeController;
  final LanguageController? languageController;
  final AccountController? accountController;

  const SettingsScreen({
    super.key,
    this.themeController,
    this.languageController,
    this.accountController,
  });

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final AccountController _accountController;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(readingScaleProvider.notifier).initialize();
      }
    });
    _accountController =
        widget.accountController ?? ref.read(accountControllerProvider);
  }

  @override
  void dispose() {
    super.dispose();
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
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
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

    final riverpodTheme = ref.watch(themeProvider);
    final riverpodLang = ref.watch(languageProvider);
    final scale = ref.watch(readingScaleProvider);

    void setThemeMode(ThemeMode next) {
      final legacy = widget.themeController;
      if (legacy != null) {
        legacy.setThemeMode(next);
      } else {
        ref.read(themeProvider.notifier).setThemeMode(next);
      }
    }

    void setLanguage(String next) {
      final legacy = widget.languageController;
      if (legacy != null) {
        legacy.setDefaultLanguage(next);
      } else {
        ref.read(languageProvider.notifier).setDefaultLanguage(next);
      }
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            if (widget.themeController != null) widget.themeController!,
            if (widget.languageController != null) widget.languageController!,
            _accountController,
          ]),
          builder: (context, _) {
            final mode = widget.themeController?.themeMode ?? riverpodTheme;
            final lang =
                widget.languageController?.defaultLanguage ?? riverpodLang;
            final profile = _accountController.profile;
            final surface = isDark
                ? AppColors.darkSurface
                : AppColors.lightSurface;
            final cardBorder = isDark
                ? AppColors.darkBorder
                : AppColors.lightBorder;
            final name = profile == null
                ? ''
                : titleCaseName(profile.displayName);
            final initial = name.isNotEmpty ? name[0] : 'G';
            final goldText = isDark
                ? AppColors.antiqueGoldLight
                : AppColors.champagneGoldText;

            void openProfile() => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AccountProfileScreen(
                  accountController: _accountController,
                  languageController: widget.languageController,
                ),
              ),
            );

            Widget badge(String text, Color color, {Key? key}) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                text,
                key: key,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            );

            // The whole card opens the profile; no extra "view" row needed.
            final signedInCard = InkWell(
              key: const Key('settings_account_profile_tile'),
              borderRadius: BorderRadius.circular(10),
              onTap: openProfile,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cardBorder),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: gold,
                      child: Text(
                        initial,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: AppColors.legalNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            key: const Key('settings_account_display_name'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            profile?.email ?? '',
                            key: const Key('settings_account_email'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: sub),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: cardBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'ID ',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.4,
                                        color: sub,
                                      ),
                                    ),
                                    Text(
                                      profile?.publicUserId ?? '',
                                      key: const Key(
                                        'settings_account_public_id',
                                      ),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.4,
                                        color: ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (profile?.emailVerified ?? false)
                                badge('Verified', AppColors.statusSuccess),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 22, color: sub),
                  ],
                ),
              ),
            );

            final guestCard = Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    key: const Key('settings_account_profile_tile'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: openProfile,
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: gold, width: 1.5),
                          ),
                          child: Icon(
                            Icons.person_outline_rounded,
                            size: 26,
                            color: goldText,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'You are a guest',
                                key: const Key('settings_account_status_label'),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Create an account or log in to save your profile.',
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.45,
                                  color: sub,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          key: const Key('settings_guest_create_button'),
                          onPressed: _accountController.isBusy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => RegisterScreen(
                                      accountController: _accountController,
                                    ),
                                  ),
                                ),
                          style: FilledButton.styleFrom(
                            backgroundColor: gold,
                            foregroundColor: AppColors.legalNavy,
                            minimumSize: const Size.fromHeight(44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Create account',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('settings_guest_login_button'),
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
                            minimumSize: const Size.fromHeight(44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            side: BorderSide(color: gold),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Login',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: goldText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );

            final accountWidget = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                profile != null ? signedInCard : guestCard,
                if (profile == null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    key: const Key('settings_guest_logout_button'),
                    onPressed: _accountController.isBusy
                        ? null
                        : () => _accountController.exitGuestMode(),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: surface,
                      foregroundColor: ink,
                      minimumSize: const Size.fromHeight(44),
                      side: BorderSide(
                        color: isDark
                            ? AppColors.antiqueGoldLight.withValues(alpha: 0.45)
                            : AppColors.legalNavy.withValues(alpha: 0.28),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'Logout',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ],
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
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        group(1, 'Profile', accountWidget),
                        group(
                          2,
                          'Appearance',
                          Column(
                            children: [
                              option(
                                const Key('theme_radio_light'),
                                'Light',
                                mode == ThemeMode.light,
                                () => setThemeMode(ThemeMode.light),
                              ),
                              option(
                                const Key('theme_radio_dark'),
                                'Dark',
                                mode == ThemeMode.dark,
                                () => setThemeMode(ThemeMode.dark),
                              ),
                              option(
                                const Key('theme_radio_system'),
                                'System Default',
                                mode == ThemeMode.system,
                                () => setThemeMode(ThemeMode.system),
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
                                lang == LanguageNotifier.english,
                                () => setLanguage(LanguageNotifier.english),
                              ),
                              option(
                                const Key('language_radio_te'),
                                'తెలుగు (Telugu)',
                                lang == LanguageNotifier.telugu,
                                () => setLanguage(LanguageNotifier.telugu),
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
                              for (final e
                                  in ReadingScaleNotifier.levels.entries)
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: e.key == 'Large' ? 0 : 8,
                                    ),
                                    child: GestureDetector(
                                      key: Key(
                                        'text_size_${e.key.toLowerCase()}',
                                      ),
                                      onTap: () => ref
                                          .read(readingScaleProvider.notifier)
                                          .setScale(e.value),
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
