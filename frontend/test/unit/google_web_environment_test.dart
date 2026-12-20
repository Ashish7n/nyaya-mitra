import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/features/account/services/google_web_environment.dart';

void main() {
  group('shouldUseCompactWebGoogleFallback', () {
    test('returns false on normal desktop Chrome with fine pointer', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.0,
          pointerCoarse: false,
          anyPointerFine: true,
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isFalse,
      );
    });

    test('returns false when DevTools mobile uses 1.0 DPR (no Viz clip)', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 1.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isFalse,
      );
    });

    test('returns false on Windows laptop with both touch and trackpad', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 1.5,
          pointerCoarse: false,
          anyPointerFine: true,
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isFalse,
      );
    });

    test('returns false on real Android phone (userAgentData.mobile true)', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.625,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: true,
        ),
        isFalse,
      );
    });

    test('returns false on real iPhone WebKit (no userAgentData, Apple)', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 3.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
          vendor: 'Apple Computer, Inc.',
          hasUserAgentData: false,
          userAgentDataMobile: null,
        ),
        isFalse,
      );
    });

    test('returns true in DevTools Responsive Mobile on Windows desktop', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isTrue,
      );
    });

    test('returns true in DevTools Responsive Mobile on macOS / Linux', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isTrue,
      );
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isTrue,
      );
    });

    test('returns true in DevTools iPhone preset on desktop Chrome', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 3.0,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isTrue,
      );
    });

    test('returns true in DevTools Pixel/Android preset on desktop Chrome', () {
      expect(
        shouldUseCompactWebGoogleFallback(
          devicePixelRatio: 2.625,
          pointerCoarse: true,
          anyPointerFine: false,
          userAgent:
              'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/116.0.0.0 Mobile Safari/537.36',
          vendor: 'Google Inc.',
          hasUserAgentData: true,
          userAgentDataMobile: false,
        ),
        isTrue,
      );
    });

    test(
      'returns true in DevTools Responsive mobile width even with touch off',
      () {
        expect(
          shouldUseCompactWebGoogleFallback(
            devicePixelRatio: 2.0,
            pointerCoarse: false,
            anyPointerFine: true,
            viewportWidth: 390,
            userAgent:
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
            vendor: 'Google Inc.',
            hasUserAgentData: true,
            userAgentDataMobile: false,
          ),
          isTrue,
        );
      },
    );

    test(
      'returns false on desktop wide viewport with fine pointer and DPR > 1',
      () {
        expect(
          shouldUseCompactWebGoogleFallback(
            devicePixelRatio: 2.0,
            pointerCoarse: false,
            anyPointerFine: true,
            viewportWidth: 1280,
            userAgent:
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
            vendor: 'Google Inc.',
            hasUserAgentData: true,
            userAgentDataMobile: false,
          ),
          isFalse,
        );
      },
    );

    test(
      'returns false on real Android phone even at narrow viewport width',
      () {
        expect(
          shouldUseCompactWebGoogleFallback(
            devicePixelRatio: 2.625,
            pointerCoarse: true,
            anyPointerFine: false,
            viewportWidth: 412,
            userAgent:
                'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
            vendor: 'Google Inc.',
            hasUserAgentData: true,
            userAgentDataMobile: true,
          ),
          isFalse,
        );
      },
    );
  });
}
