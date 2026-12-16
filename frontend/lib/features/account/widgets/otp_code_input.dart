import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../services/auth_validation.dart';
import 'auth_theme.dart';

/// Responsive 6-digit OTP input with paste distribution, keyboard navigation
/// (Backspace / ArrowLeft / ArrowRight), and OS one-time-code autofill.
class OtpCodeInput extends StatefulWidget {
  final TextEditingController controller;
  final String keyPrefix;
  final bool enabled;
  final bool hasError;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onCompleted;
  final VoidCallback? onSubmitted;

  const OtpCodeInput({
    super.key,
    required this.controller,
    this.keyPrefix = 'otp',
    this.enabled = true,
    this.hasError = false,
    this.onChanged,
    this.onCompleted,
    this.onSubmitted,
  });

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput> {
  static const int _length = AuthValidation.otpLength;

  late final List<TextEditingController> _boxControllers;
  late final List<FocusNode> _focusNodes;
  late final List<String> _boxValues;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _boxValues = List<String>.filled(_length, '');
    _boxControllers = List<TextEditingController>.generate(
      _length,
      (_) => TextEditingController(),
    );
    _focusNodes = List<FocusNode>.generate(
      _length,
      (index) =>
          FocusNode(onKeyEvent: (node, event) => _handleKeyEvent(index, event)),
    );
    _syncFromExternalController();
    widget.controller.addListener(_syncFromExternalController);
  }

  @override
  void didUpdateWidget(covariant OtpCodeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncFromExternalController);
      widget.controller.addListener(_syncFromExternalController);
      _syncFromExternalController();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromExternalController);
    for (final c in _boxControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _syncFromExternalController() {
    if (_isSyncing) return;
    final digits = widget.controller.text.replaceAll(RegExp(r'\D'), '');
    final clamped = digits.length > _length
        ? digits.substring(0, _length)
        : digits;
    for (var i = 0; i < _length; i++) {
      final ch = i < clamped.length ? clamped[i] : '';
      if (_boxControllers[i].text != ch) {
        _boxControllers[i].value = TextEditingValue(
          text: ch,
          selection: TextSelection.collapsed(offset: ch.length),
        );
      }
      _boxValues[i] = ch;
    }
  }

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (!widget.enabled || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        _boxControllers[index].text.isEmpty &&
        index > 0) {
      _setBoxText(index - 1, '');
      _focusNodes[index - 1].requestFocus();
      _emitCombinedValue();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft && index > 0) {
      _focusNodes[index - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
        index < _length - 1) {
      _focusNodes[index + 1].requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _setBoxText(int index, String char) {
    _boxValues[index] = char;
    _boxControllers[index].value = TextEditingValue(
      text: char,
      selection: TextSelection.collapsed(offset: char.length),
    );
  }

  String _combinedDigits() => _boxValues.join();

  void _emitCombinedValue({bool triggerCompleted = false}) {
    final code = _combinedDigits();
    _isSyncing = true;
    widget.controller.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _isSyncing = false;
    widget.onChanged?.call(code);
    if (triggerCompleted && code.length == _length) {
      widget.onCompleted?.call(code);
    }
  }

  void _handleBoxChanged(int index, String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');

    if (digits.isEmpty) {
      _setBoxText(index, '');
      _emitCombinedValue();
      return;
    }

    if (digits.length == 1) {
      _setBoxText(index, digits);
      if (index < _length - 1) {
        _focusNodes[index + 1].requestFocus();
      }
      _emitCombinedValue(triggerCompleted: true);
      return;
    }

    // Multiple digits entered at once: either user pasted >=2 digits or typed
    // over a non-empty box without text replacement.
    final prev = _boxValues[index];
    if (digits.length == 2 && prev.isNotEmpty && digits.contains(prev)) {
      final nextDigit = digits.startsWith(prev) ? digits[1] : digits[0];
      _setBoxText(index, nextDigit);
      if (index < _length - 1) {
        _focusNodes[index + 1].requestFocus();
      }
      _emitCombinedValue(triggerCompleted: true);
      return;
    }

    final cleanPaste = digits.length >= _length
        ? digits.substring(0, _length)
        : digits;
    final startIndex = digits.length >= _length ? 0 : index;
    var lastWritten = startIndex;
    for (
      var offset = 0;
      offset < cleanPaste.length && startIndex + offset < _length;
      offset++
    ) {
      lastWritten = startIndex + offset;
      _setBoxText(lastWritten, cleanPaste[offset]);
    }

    final targetFocus = (lastWritten + 1 < _length)
        ? lastWritten + 1
        : _length - 1;
    _focusNodes[targetFocus].requestFocus();
    _emitCombinedValue(triggerCompleted: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final baseBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final errorColor = isDark ? AuthTheme.errorDark : AuthTheme.error;

    return AutofillGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
          final gap = maxW < 340 ? 6.0 : (maxW < 420 ? 8.0 : 10.0);
          final boxWidth = ((maxW - gap * (_length - 1)) / _length).clamp(
            36.0,
            52.0,
          );
          final boxHeight = (boxWidth * 1.15).clamp(48.0, 56.0);
          final fontSize = boxWidth < 42 ? 18.0 : 20.0;

          return Row(
            key: Key('${widget.keyPrefix}_container'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(_length, (index) {
              return Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : gap),
                child: SizedBox(
                  width: boxWidth,
                  height: boxHeight,
                  child: Semantics(
                    label: 'Verification code digit ${index + 1} of $_length',
                    textField: true,
                    child: TextField(
                      key: Key('${widget.keyPrefix}_box_$index'),
                      controller: _boxControllers[index],
                      focusNode: _focusNodes[index],
                      enabled: widget.enabled,
                      keyboardType: TextInputType.number,
                      textInputAction: index == _length - 1
                          ? TextInputAction.done
                          : TextInputAction.next,
                      autofillHints: index == 0
                          ? const [AutofillHints.oneTimeCode]
                          : null,
                      textAlign: TextAlign.center,
                      textAlignVertical: TextAlignVertical.center,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: fontSize,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        filled: true,
                        fillColor: surface,
                        contentPadding: EdgeInsets.zero,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: widget.hasError
                                ? errorColor
                                : (_boxValues[index].isNotEmpty
                                      ? gold.withValues(alpha: 0.75)
                                      : baseBorder),
                            width: widget.hasError ? 1.5 : 1.1,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: widget.hasError ? errorColor : gold,
                            width: 1.8,
                          ),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: baseBorder.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      onChanged: (value) => _handleBoxChanged(index, value),
                      onSubmitted: (_) {
                        if (index == _length - 1) {
                          widget.onSubmitted?.call();
                        } else {
                          _focusNodes[index + 1].requestFocus();
                        }
                      },
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
