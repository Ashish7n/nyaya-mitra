import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';

class SlidingNavItem {
  const SlidingNavItem(this.icon, this.selectedIcon, this.label, this.tooltip);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String tooltip;
}

/// Bottom navigation whose selection pill slides from one tab to the next.
class SlidingNavBar extends StatelessWidget {
  const SlidingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<SlidingNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final pill = isDark ? AppColors.champagneTintDark : AppColors.champagneTint;
    final reduced = AppMotion.reduced(context);
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 72,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / items.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: reduced ? Duration.zero : AppMotion.tab,
                  curve: Curves.easeInOutCubic,
                  left: selectedIndex * w + (w - 64) / 2,
                  top: 10,
                  width: 64,
                  height: 32,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: pill,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == selectedIndex,
                          label: items[i].tooltip,
                          child: InkResponse(
                            onTap: () => onSelected(i),
                            radius: 36,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Column(
                                children: [
                                  SizedBox(
                                    height: 32,
                                    child: AnimatedSwitcher(
                                      duration: AppMotion.icon,
                                      child: Icon(
                                        i == selectedIndex
                                            ? items[i].selectedIcon
                                            : items[i].icon,
                                        key: ValueKey(i == selectedIndex),
                                        size: 24,
                                        color: i == selectedIndex ? gold : ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  AnimatedDefaultTextStyle(
                                    duration: AppMotion.icon,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: i == selectedIndex
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: i == selectedIndex ? gold : ink,
                                    ),
                                    child: Text(items[i].label),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
