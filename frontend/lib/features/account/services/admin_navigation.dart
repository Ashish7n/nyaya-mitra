import 'package:flutter/material.dart';
import '../../admin/admin_panel_screen.dart';
import '../../admin/content_editor_screen.dart';

bool canEditContent(String? role) => role == 'admin' || role == 'content_admin';

Future<void> openAdminPanel(
  BuildContext context, {
  String? act,
  String? section,
  String? language,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => section == null
          ? const AdminPanelScreen()
          : ContentEditorScreen(
              act: act!,
              section: section,
              language: language!,
            ),
    ),
  );
}
