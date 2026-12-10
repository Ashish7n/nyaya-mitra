import 'package:flutter/widgets.dart';

/// Tells a tab's subtree whether it is the visible tab. Entrance animations
/// wait for this, because IndexedStack builds every tab at app start.
class TabActive extends InheritedWidget {
  const TabActive({super.key, required this.active, required super.child});
  final bool active;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabActive>()?.active ?? true;

  @override
  bool updateShouldNotify(TabActive old) => old.active != active;
}
