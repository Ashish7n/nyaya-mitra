import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/providers/language_provider.dart';
import 'core/providers/reading_scale_provider.dart';
import 'core/providers/theme_provider.dart';
import 'features/account/providers/account_provider.dart';
import 'features/sections/services/approved_content.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();

  await Future.wait([
    container.read(themeProvider.notifier).initialize(),
    container.read(languageProvider.notifier).initialize(),
    container.read(readingScaleProvider.notifier).initialize(),
  ]);

  // Restore any stored session asynchronously so Guest startup is never blocked
  // by backend reachability.
  final accountController = container.read(accountControllerProvider);
  unawaited(accountController.initialize());
  unawaited(container.read(approvedContentProvider).start());

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const NyayaMitraApp(introDuration: Duration(milliseconds: 3900)),
    ),
  );
}
