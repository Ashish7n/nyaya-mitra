import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/language_provider.dart';
import '../controllers/account_controller.dart';

/// Non-autoDisposed Riverpod 3 bridge provider for [AccountController].
///
/// Injects shared infrastructure providers (`accountRepositoryProvider`,
/// `googleAuthServiceProvider`, `tokenStorageProvider`) and forwards language
/// synchronization updates to [languageProvider].
///
/// Keeping this provider alive for the app lifetime preserves:
/// - Single-flight refresh token deduplication (`_refreshInFlight`)
/// - Concurrent sign-in deduplication (`_signInInFlight`)
/// - Web Google Sign-In broadcast stream lifetime
/// - Strict token isolation inside [TokenStorage] (never exposed in state)
final accountControllerProvider = ChangeNotifierProvider<AccountController>((
  ref,
) {
  return AccountController(
    repository: ref.watch(accountRepositoryProvider),
    googleAuthService: ref.watch(googleAuthServiceProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    onLanguageSynced: (lang) {
      ref.read(languageProvider.notifier).setDefaultLanguage(lang);
    },
  );
});
