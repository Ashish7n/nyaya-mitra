import 'package:flutter/material.dart';
import '../../../core/language/language_controller.dart';
import '../../../core/settings/reading_prefs.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/reveal.dart';
import 'about_screen.dart';

class SettingsScreen extends StatefulWidget {
  final ThemeController themeController;
  final LanguageController? languageController;

  const SettingsScreen({
    super.key,
    required this.themeController,
    this.languageController,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    ReadingPrefs.load();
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
            ReadingPrefs.scale,
          ]),
          builder: (context, _) {
            final mode = widget.themeController.themeMode;
            final lang =
                widget.languageController?.defaultLanguage ??
                LanguageController.english;
            final scale = ReadingPrefs.scale.value;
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
                        group(
                          1,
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
                          2,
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
                          3,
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
                          4,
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
                          5,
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
                          6,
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
