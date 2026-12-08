import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Shared rounded search field with subtle gold focus border and reactive clear action.
class EditorialSearchField extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final Key? clearButtonKey;
  final EdgeInsetsGeometry margin;

  const EditorialSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    this.clearButtonKey,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  @override
  State<EditorialSearchField> createState() => _EditorialSearchFieldState();
}

class _EditorialSearchFieldState extends State<EditorialSearchField> {
  late final FocusNode _focusNode;
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()
      ..addListener(() {
        if (mounted && _hasFocus != _focusNode.hasFocus) {
          setState(() => _hasFocus = _focusNode.hasFocus);
        }
      });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final borderColor = _hasFocus
        ? (isDark ? AppColors.antiqueGoldLight : AppColors.champagneGoldSolid)
        : (isDark ? AppColors.darkBorder : AppColors.subtleOutlineLight);

    final fillColor = _hasFocus
        ? (isDark ? AppColors.darkSurface : AppColors.white)
        : (isDark ? AppColors.darkSurfaceVariant : AppColors.lightSurface);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: widget.margin,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: borderColor,
          width: _hasFocus ? 1.3 : 0.9,
        ),
        boxShadow: isDark
            ? const []
            : [
                BoxShadow(
                  color: Color(_hasFocus ? 0x16916722 : 0x0A14243B),
                  blurRadius: _hasFocus ? 12 : 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) {
          return TextField(
            controller: widget.controller,
            focusNode: _focusNode,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            textInputAction: TextInputAction.search,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13.8,
              color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              filled: false,
              isDense: true,
              hintText: widget.hintText,
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextMuted,
              ),
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _hasFocus
                      ? (isDark
                          ? AppColors.antiqueGoldLight
                          : AppColors.champagneGoldSolid)
                      : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.legalNavy.withValues(alpha: 0.78)),
                ),
              ),
              suffixIcon: value.text.isNotEmpty
                  ? IconButton(
                      key: widget.clearButtonKey,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                      tooltip: 'Clear search',
                      onPressed: widget.onClear,
                    )
                  : null,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
            ),
          );
        },
      ),
    );
  }
}
