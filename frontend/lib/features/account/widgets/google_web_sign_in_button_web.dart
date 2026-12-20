import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';
import 'package:google_sign_in_web/web_only.dart' as web_only;

import '../../../core/theme/app_colors.dart';
import '../services/google_web_environment.dart';

/// Renders the official Google Identity Services (GIS) button on Flutter Web
/// after ensuring [GoogleSignIn.instance.initialize] completed with `clientId`.
///
/// In Chrome DevTools Device Mode (`mobile: true` + `devicePixelRatio > 1` on a
/// desktop browser), Chromium's Viz compositor clips wide cross-origin
/// `<iframe>` elements and shrinks their hit-test bounds. When that emulation
/// mode is detected, this renders the compact circular GIS `[G]` button sized
/// to escape Viz's clip inside a full-width pill that also invokes One Tap /
/// FedCM prompt when the label area is tapped.
Widget buildPlatformWebGoogleSignInButton({
  required Future<void> Function() ensureInitialized,
  required bool isDark,
  required double width,
  bool preferContinueLabel = true,
}) {
  return _WebGisButtonHost(
    ensureInitialized: ensureInitialized,
    isDark: isDark,
    width: width,
    preferContinueLabel: preferContinueLabel,
  );
}

@JS('window')
external _JsWindow get _jsWindow;

@JS('document')
external _JsDocument get _jsDocument;

@JS('MutationObserver')
extension type _JsMutationObserver._(JSObject _) implements JSObject {
  external factory _JsMutationObserver(JSFunction callback);
  external void observe(JSObject target, JSObject options);
  external void disconnect();
}

extension type _JsWindow._(JSObject _) implements JSObject {
  external double get devicePixelRatio;
  external int get innerWidth;
  external _JsNavigator get navigator;
  external _JsMediaQueryList matchMedia(String query);
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _JsNavigator._(JSObject _) implements JSObject {
  external String get userAgent;
  external String get vendor;
  external JSAny? get userAgentData;
}

extension type _JsMediaQueryList._(JSObject _) implements JSObject {
  external bool get matches;
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _JsDocument._(JSObject _) implements JSObject {
  external JSObject? get body;
  external _JsNodeList querySelectorAll(String selector);
}

extension type _JsNodeList._(JSObject _) implements JSObject {
  external int get length;
  external _JsElement? item(int index);
}

extension type _JsElement._(JSObject _) implements JSObject {
  external _JsStyle get style;
  external String? getAttribute(String name);
  external _JsNodeList querySelectorAll(String selector);
}

extension type _JsStyle._(JSObject _) implements JSObject {
  external String get display;
  external set display(String value);
  external String get width;
  external set width(String value);
  external String get minWidth;
  external set minWidth(String value);
  external String get height;
  external set height(String value);
  external String get minHeight;
  external set minHeight(String value);
  external String get flexShrink;
  external set flexShrink(String value);
  external String get overflow;
  external set overflow(String value);
  external String get borderRadius;
  external set borderRadius(String value);
  external String get justifyContent;
  external set justifyContent(String value);
  external String get alignContent;
  external set alignContent(String value);
  external String get alignItems;
  external set alignItems(String value);
}

bool _detectDevToolsEmulatedMobileClip() {
  try {
    final nav = _jsWindow.navigator;
    final coarseMq = _jsWindow.matchMedia('(pointer: coarse)');
    final fineMq = _jsWindow.matchMedia('(any-pointer: fine)');
    final uadAny = nav.userAgentData;
    final hasUserAgentData = uadAny != null && uadAny.isA<JSObject>();
    bool? uadMobile;
    if (hasUserAgentData) {
      final mobileProp = (uadAny as JSObject).getProperty('mobile'.toJS);
      if (mobileProp != null && mobileProp.isA<JSBoolean>()) {
        uadMobile = (mobileProp as JSBoolean).toDart;
      }
    }
    return shouldUseCompactWebGoogleFallback(
      devicePixelRatio: _jsWindow.devicePixelRatio,
      pointerCoarse: coarseMq.matches,
      anyPointerFine: fineMq.matches,
      userAgent: nav.userAgent,
      vendor: nav.vendor,
      hasUserAgentData: hasUserAgentData,
      userAgentDataMobile: uadMobile,
      viewportWidth: _jsWindow.innerWidth,
    );
  } catch (_) {
    return false;
  }
}

class _WebGisButtonHost extends StatefulWidget {
  final Future<void> Function() ensureInitialized;
  final bool isDark;
  final double width;
  final bool preferContinueLabel;

  const _WebGisButtonHost({
    required this.ensureInitialized,
    required this.isDark,
    required this.width,
    required this.preferContinueLabel,
  });

  @override
  State<_WebGisButtonHost> createState() => _WebGisButtonHostState();
}

class _WebGisButtonHostState extends State<_WebGisButtonHost> {
  static const String _iconBackingSizeCss = '220px';
  static const String _iconSlotSizeCss = '40px';

  late Future<void> _initFuture;
  web_only.GSIButtonConfiguration? _cachedStandardConfig;
  web_only.GSIButtonConfiguration? _cachedIconConfig;
  double? _cachedWidth;
  bool? _cachedIsDark;
  bool? _cachedPreferContinue;

  bool _useCompactFallback = false;
  bool _highlightIcon = false;

  _JsMediaQueryList? _coarseMq;
  _JsMediaQueryList? _fineMq;
  JSFunction? _mediaListener;
  _JsMutationObserver? _domObserver;
  Timer? _promptFallbackTimer;
  Timer? _highlightResetTimer;
  final List<Timer> _syncTimers = <Timer>[];

  @override
  void initState() {
    super.initState();
    _initFuture = widget.ensureInitialized();
    _useCompactFallback = _detectDevToolsEmulatedMobileClip();
    _attachViewportListeners();
    if (_useCompactFallback) {
      _startIconUnclipObserver();
    }
  }

  @override
  void dispose() {
    _detachViewportListeners();
    _stopIconUnclipObserver();
    _promptFallbackTimer?.cancel();
    _highlightResetTimer?.cancel();
    super.dispose();
  }

  void _attachViewportListeners() {
    try {
      _coarseMq = _jsWindow.matchMedia('(pointer: coarse)');
      _fineMq = _jsWindow.matchMedia('(any-pointer: fine)');
      _mediaListener = ((JSAny? _) => _handleEnvironmentChanged()).toJS;
      _coarseMq!.addEventListener('change', _mediaListener!);
      _fineMq!.addEventListener('change', _mediaListener!);
      _jsWindow.addEventListener('resize', _mediaListener!);
    } catch (_) {
      // Ignore if host environment omits media listeners.
    }
  }

  void _detachViewportListeners() {
    try {
      if (_mediaListener != null) {
        _coarseMq?.removeEventListener('change', _mediaListener!);
        _fineMq?.removeEventListener('change', _mediaListener!);
        _jsWindow.removeEventListener('resize', _mediaListener!);
      }
    } catch (_) {
      // Ignore cleanup errors during teardown.
    }
    _mediaListener = null;
  }

  void _handleEnvironmentChanged() {
    if (!mounted) return;
    final next = _detectDevToolsEmulatedMobileClip();
    if (next == _useCompactFallback) return;
    setState(() {
      _useCompactFallback = next;
      _highlightIcon = false;
    });
    if (next) {
      _startIconUnclipObserver();
    } else {
      _stopIconUnclipObserver();
    }
  }

  void _startIconUnclipObserver() {
    _stopIconUnclipObserver();
    try {
      final body = _jsDocument.body;
      if (body != null) {
        _domObserver = _JsMutationObserver(
          ((JSAny? _) => _syncIconIframeSizing()).toJS,
        );
        final options = <String, Object?>{
          'childList': true,
          'subtree': true,
          'attributes': true,
          'attributeFilter': <String>['style'],
        }.jsify();
        if (options != null && options.isA<JSObject>()) {
          _domObserver!.observe(body, options as JSObject);
        }
      }
    } catch (_) {
      // Fallback timers still run below.
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _useCompactFallback) {
        _syncIconIframeSizing();
      }
    });
    for (final delayMs in <int>[60, 220, 600, 1400]) {
      _syncTimers.add(
        Timer(Duration(milliseconds: delayMs), () {
          if (mounted && _useCompactFallback) {
            _syncIconIframeSizing();
          }
        }),
      );
    }
  }

  void _stopIconUnclipObserver() {
    _domObserver?.disconnect();
    _domObserver = null;
    for (final timer in _syncTimers) {
      timer.cancel();
    }
    _syncTimers.clear();
  }

  void _syncIconIframeSizing() {
    try {
      final hosts = _jsDocument.querySelectorAll('div[id^="sign_in_button_"]');
      for (var i = 0; i < hosts.length; i++) {
        final host = hosts.item(i);
        if (host == null) continue;
        final iframes = host.querySelectorAll('iframe');
        for (var j = 0; j < iframes.length; j++) {
          final iframe = iframes.item(j);
          if (iframe == null) continue;
          final src = iframe.getAttribute('src') ?? '';
          if (!src.contains('accounts.google.com/gsi/button') ||
              !src.contains('type=icon')) {
            continue;
          }

          final hostStyle = host.style;
          if (hostStyle.display != 'block') hostStyle.display = 'block';
          if (hostStyle.overflow != 'hidden') hostStyle.overflow = 'hidden';
          if (hostStyle.width != _iconSlotSizeCss) {
            hostStyle.width = _iconSlotSizeCss;
          }
          if (hostStyle.height != _iconSlotSizeCss) {
            hostStyle.height = _iconSlotSizeCss;
          }
          if (hostStyle.borderRadius != '20px') {
            hostStyle.borderRadius = '20px';
          }

          final childWrappers = host.querySelectorAll('div');
          for (var k = 0; k < childWrappers.length; k++) {
            final wrapper = childWrappers.item(k);
            if (wrapper == null) continue;
            if (wrapper.style.flexShrink != '0') {
              wrapper.style.flexShrink = '0';
            }
          }

          final frameStyle = iframe.style;
          if (frameStyle.flexShrink != '0') frameStyle.flexShrink = '0';
          if (frameStyle.width != _iconBackingSizeCss) {
            frameStyle.width = _iconBackingSizeCss;
          }
          if (frameStyle.minWidth != _iconBackingSizeCss) {
            frameStyle.minWidth = _iconBackingSizeCss;
          }
          if (frameStyle.height != _iconBackingSizeCss) {
            frameStyle.height = _iconBackingSizeCss;
          }
          if (frameStyle.minHeight != _iconBackingSizeCss) {
            frameStyle.minHeight = _iconBackingSizeCss;
          }
        }
      }
    } catch (_) {
      // Ignore DOM sync errors if element is mid-teardown.
    }
  }

  void _retryInit() {
    setState(() {
      _initFuture = widget.ensureInitialized();
    });
  }

  web_only.GSIButtonConfiguration _configurationForWidth(double width) {
    // google_sign_in_web keys its FutureBuilder by config.hashCode (identity).
    // Reuse the same instance while theme, label, and quantized width match so
    // parent rebuilds do not tear down and reload the GIS iframe.
    if (_cachedStandardConfig != null &&
        _cachedWidth == width &&
        _cachedIsDark == widget.isDark &&
        _cachedPreferContinue == widget.preferContinueLabel) {
      return _cachedStandardConfig!;
    }
    _cachedWidth = width;
    _cachedIsDark = widget.isDark;
    _cachedPreferContinue = widget.preferContinueLabel;
    return _cachedStandardConfig = web_only.GSIButtonConfiguration(
      theme: widget.isDark
          ? web_only.GSIButtonTheme.filledBlack
          : web_only.GSIButtonTheme.outline,
      size: web_only.GSIButtonSize.large,
      shape: web_only.GSIButtonShape.pill,
      text: widget.preferContinueLabel
          ? web_only.GSIButtonText.continueWith
          : web_only.GSIButtonText.signinWith,
      minimumWidth: width,
    );
  }

  web_only.GSIButtonConfiguration _iconConfiguration() {
    if (_cachedIconConfig != null && _cachedIsDark == widget.isDark) {
      return _cachedIconConfig!;
    }
    _cachedIsDark = widget.isDark;
    return _cachedIconConfig = web_only.GSIButtonConfiguration(
      type: web_only.GSIButtonType.icon,
      theme: widget.isDark
          ? web_only.GSIButtonTheme.filledBlack
          : web_only.GSIButtonTheme.outline,
      size: web_only.GSIButtonSize.large,
      shape: web_only.GSIButtonShape.pill,
    );
  }

  void _handleCompactLabelTap() {
    _syncIconIframeSizing();
    _promptFallbackTimer?.cancel();

    _promptFallbackTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) {
        _showIconTapGuidance();
      }
    });

    try {
      final googleProp = globalContext.getProperty('google'.toJS);
      if (googleProp == null || !googleProp.isA<JSObject>()) {
        _promptFallbackTimer?.cancel();
        _showIconTapGuidance();
        return;
      }
      final accountsProp = (googleProp as JSObject).getProperty('accounts'.toJS);
      if (accountsProp == null || !accountsProp.isA<JSObject>()) {
        _promptFallbackTimer?.cancel();
        _showIconTapGuidance();
        return;
      }
      final idProp = (accountsProp as JSObject).getProperty('id'.toJS);
      if (idProp == null || !idProp.isA<JSObject>()) {
        _promptFallbackTimer?.cancel();
        _showIconTapGuidance();
        return;
      }

      final onMoment = ((JSAny? notification) {
        if (!mounted) return;
        if (notification == null || !notification.isA<JSObject>()) {
          _promptFallbackTimer?.cancel();
          _showIconTapGuidance();
          return;
        }
        final obj = notification as JSObject;
        final notDisplayed = _callBoolMethod(obj, 'isNotDisplayed');
        final skipped = _callBoolMethod(obj, 'isSkippedMoment');
        final dismissed = _callBoolMethod(obj, 'isDismissedMoment');
        final dismissedReason = dismissed
            ? _callStringMethod(obj, 'getDismissedReason')
            : '';
        if (dismissed && dismissedReason == 'credential_returned') {
          _promptFallbackTimer?.cancel();
          return;
        }
        if (notDisplayed || skipped || dismissed) {
          _promptFallbackTimer?.cancel();
          _showIconTapGuidance();
        }
      }).toJS;

      (idProp as JSObject).callMethod('prompt'.toJS, onMoment);
    } catch (_) {
      _promptFallbackTimer?.cancel();
      _showIconTapGuidance();
    }
  }

  bool _callBoolMethod(JSObject target, String name) {
    try {
      if (!target.hasProperty(name.toJS).toDart) return false;
      final res = target.callMethod(name.toJS);
      return res != null && res.isA<JSBoolean>() && (res as JSBoolean).toDart;
    } catch (_) {
      return false;
    }
  }

  String _callStringMethod(JSObject target, String name) {
    try {
      if (!target.hasProperty(name.toJS).toDart) return '';
      final res = target.callMethod(name.toJS);
      return res != null && res.isA<JSString>()
          ? (res as JSString).toDart
          : '';
    } catch (_) {
      return '';
    }
  }

  void _showIconTapGuidance() {
    if (!mounted) return;
    _highlightResetTimer?.cancel();
    setState(() => _highlightIcon = true);
    _highlightResetTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _highlightIcon = false);
      }
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Tap the Google (G) icon on the left to open the sign-in popup.',
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Widget _buildDevToolsCompactPill() {
    final pillFill = widget.isDark ? const Color(0xFF131314) : Colors.white;
    final pillBorder = widget.isDark
        ? const Color(0xFF8E918F)
        : const Color(0xFFDADCE0);
    final labelColor = widget.isDark
        ? const Color(0xFFE3E3E3)
        : const Color(0xFF1F1F1F);
    final highlightColor = widget.isDark
        ? AppColors.champagneGoldBright
        : AppColors.champagneGoldSolid;
    final labelText = widget.preferContinueLabel
        ? 'Continue with Google'
        : 'Sign in with Google';

    return Center(
      child: SizedBox(
        width: widget.width,
        height: 44,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: pillFill,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _highlightIcon ? highlightColor : pillBorder,
              width: _highlightIcon ? 1.75 : 1,
            ),
            boxShadow: _highlightIcon
                ? [
                    BoxShadow(
                      color: highlightColor.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              const SizedBox(width: 2),
              SizedBox(
                width: 40,
                height: 40,
                child: web_only.renderButton(
                  configuration: _iconConfiguration(),
                ),
              ),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(22),
                    ),
                    onTap: _handleCompactLabelTap,
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.only(right: 28, left: 6),
                      child: Text(
                        labelText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: labelColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.statusError.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Unable to initialize Google Sign-In on Web: ${snapshot.error}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.statusError,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _retryInit,
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return Center(
            child: Container(
              height: 44,
              width: widget.width,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Preparing Google Sign-In...',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        }

        if (_useCompactFallback) {
          return _buildDevToolsCompactPill();
        }

        return Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          child: web_only.renderButton(
            configuration: _configurationForWidth(widget.width),
          ),
        );
      },
    );
  }
}
