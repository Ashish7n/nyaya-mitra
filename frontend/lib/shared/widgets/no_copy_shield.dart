import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Blocks the keyboard copy and cut shortcuts app-wide (web and desktop).
/// Text can still be selected. Touch platforms show no copy menu where
/// `SelectionArea.contextMenuBuilder` is set to an empty widget.
class NoCopyShield extends StatelessWidget {
  const NoCopyShield({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.keyC, control: true):
            const DoNothingIntent(),
        const SingleActivator(LogicalKeyboardKey.keyC, meta: true):
            const DoNothingIntent(),
        const SingleActivator(LogicalKeyboardKey.keyX, control: true):
            const DoNothingIntent(),
        const SingleActivator(LogicalKeyboardKey.keyX, meta: true):
            const DoNothingIntent(),
        const SingleActivator(LogicalKeyboardKey.insert, control: true):
            const DoNothingIntent(),
      },
      child: child,
    );
  }
}
