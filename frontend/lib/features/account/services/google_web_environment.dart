/// Pure browser-signal classification helpers for Web Google Sign-In.
///
/// Kept free of `dart:js_interop` so the detection rules can be thoroughly
/// unit-tested on all platforms (`flutter test` VM + Web).
bool shouldUseCompactWebGoogleFallback({
  required double devicePixelRatio,
  required bool pointerCoarse,
  required bool anyPointerFine,
  required String userAgent,
  required String vendor,
  required bool hasUserAgentData,
  required bool? userAgentDataMobile,
  int? viewportWidth,
}) {
  // Chromium's DevTools OOPIF clipping bug only manifests when device metrics
  // emulate mobile with a DPR different from the desktop host compositor.
  if (devicePixelRatio <= 1.05) {
    return false;
  }

  final isCoarseOnlyPointer = pointerCoarse && !anyPointerFine;
  final isMobileSizedViewport = viewportWidth != null && viewportWidth <= 600;

  // Trigger on desktop Chromium whenever either touch-only emulation is active
  // OR the viewport is sized like a mobile screen (covers DevTools Responsive
  // mode even when touch is off or the host still reports any-pointer: fine).
  if (!isCoarseOnlyPointer && !isMobileSizedViewport) {
    return false;
  }

  final normalizedUa = userAgent.toLowerCase();
  final normalizedVendor = vendor.toLowerCase();

  // Desktop UA with coarse-only pointer & DPR > 1 (e.g. Responsive -> Mobile).
  final isDesktopUa =
      normalizedUa.contains('windows nt') ||
      normalizedUa.contains('macintosh') ||
      normalizedUa.contains('cros') ||
      (normalizedUa.contains('linux') && !normalizedUa.contains('android'));
  if (isDesktopUa) {
    return true;
  }

  // iOS UA: Real iOS WebKit (Safari / Chrome on iOS) never exposes
  // navigator.userAgentData and reports Apple vendor, whereas Chrome DevTools
  // iPhone/iPad presets still run on desktop Blink.
  final isIosUa =
      normalizedUa.contains('iphone') ||
      normalizedUa.contains('ipad') ||
      normalizedUa.contains('ipod');
  if (isIosUa) {
    return hasUserAgentData || !normalizedVendor.contains('apple');
  }

  // Android UA: Real Android Chromium reports navigator.userAgentData.mobile
  // == true, whereas Chrome DevTools Android presets report mobile == false.
  if (normalizedUa.contains('android')) {
    return hasUserAgentData && userAgentDataMobile == false;
  }

  return false;
}
