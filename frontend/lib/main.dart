import 'dart:async';

import 'package:flutter/material.dart';
import 'app.dart';
import 'core/language/language_controller.dart';
import 'core/theme/theme_controller.dart';
import 'features/account/controllers/account_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = ThemeController();
  final languageController = LanguageController();
  final accountController = AccountController(
    onLanguageSynced: (lang) => languageController.setDefaultLanguage(lang),
  );

  await Future.wait([
    themeController.initialize(),
    languageController.initialize(),
  ]);

  // Restore any stored session asynchronously so Guest startup is never blocked
  // by backend reachability.
  unawaited(accountController.initialize());

  runApp(
    NyayaMitraApp(
      introDuration: const Duration(milliseconds: 3900),
      themeController: themeController,
      languageController: languageController,
      accountController: accountController,
    ),
  );
}
