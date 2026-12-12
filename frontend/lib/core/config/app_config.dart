import 'package:flutter/foundation.dart';
import 'dart:io' as io;

/// Centralized, environment-aware API configuration for Nyaya Mitra.
///
/// ============================================================================
/// ARCHITECTURAL GUIDE FOR DEVELOPERS: NETWORKING & ENVIRONMENTS
/// ============================================================================
///
/// 1. WHY PHYSICAL ANDROID PHONES NEED THE COMPUTER'S LAN IP:
///    When testing on a physical phone connected over USB or ADB Wireless
///    Debugging, the phone is an independent device on your local Wi-Fi router.
///    The phone has its own network stack and IP address (e.g., 192.168.29.182).
///    To access the FastAPI backend running on your development computer, the
///    phone must send HTTP packets directly to your computer's LAN IPv4 address
///    (e.g., http://192.168.29.180:8000).
///
/// 2. WHY LOCALHOST IS INCORRECT FOR A PHYSICAL PHONE:
///    The identifier 'localhost' (or 127.0.0.1) always resolves to the *current
///    device's* local loopback interface. If the phone requests 'localhost:8000',
///    it attempts to connect to a service running on the mobile phone itself.
///    Because the FastAPI backend is running on your computer, the phone refuses
///    the connection with `SocketException: Connection refused (OS Error: errno = 111)`.
///
/// 3. WHY ANDROID EMULATORS USE 10.0.2.2:
///    The Android emulator runs inside a virtualized network environment (QEMU).
///    The emulator kernel sets up a virtual router where `10.0.2.2` is a hardwired
///    alias specifically routed to the development workstation's 127.0.0.1 loopback.
///    Physical Android devices do NOT have this virtual alias and cannot use 10.0.2.2.
///
/// 4. WHAT API_BASE_URL DOES & HOW IT ELIMINATES HARDCODED IPS:
///    Flutter provides `--dart-define=API_BASE_URL=<url>` to inject compile-time
///    constants from the command line into `const String.fromEnvironment('API_BASE_URL')`.
///    By reading `API_BASE_URL`, our Dart codebase never hardcodes personal or
///    ephemeral Wi-Fi IP addresses.
///
/// 5. HOW TO CHANGE NETWORKS WITHOUT EDITING SOURCE CODE:
///    Whenever you switch Wi-Fi routers (e.g., home vs office vs mobile hotspot),
///    your computer gets assigned a new local IP by DHCP. Instead of modifying
///    Dart files, run:
///      `.\run-phone.ps1`
///    The script automatically discovers your computer's new Wi-Fi IPv4 address,
///    validates that the backend is reachable, and passes it via `--dart-define`.
///
/// 6. HOW PRODUCTION USES HTTPS INSTEAD OF A LOCAL IP:
///    Production builds must connect to an authoritative, TLS-encrypted domain
///    (e.g., `https://api.example.com`). In release mode (`kReleaseMode`),
///    `AppConfig.production()` strictly verifies that:
///      a) An explicit HTTPS URL is provided via `API_BASE_URL`.
///      b) The URL does not use plain HTTP.
///      c) The URL is not an accidental localhost, 127.0.0.1, 10.0.2.2, or LAN IP.
///    If an unconfigured or development URL is supplied to a release build, the
///    configuration fails immediately with a descriptive error.
///
/// 7. WHAT TO DO WHEN AUTOMATIC DETECTION FAILS:
///    If automatic network interface detection fails (e.g. multiple virtual adapters
///    or complex VPN tunnels are active), you can explicitly provide your IP:
///      `.\run-phone.ps1 -IpOverride 192.168.29.180`
///    or pass `--dart-define=API_BASE_URL=http://<IP>:8000` directly to `flutter run`.
/// ============================================================================
class AppConfig {
  /// Public Google Web OAuth 2.0 Client ID used as `serverClientId` when
  /// requesting ID tokens for the Nyaya Mitra backend audience.
  static const String defaultGoogleServerClientId =
      '912467874318-pjs6rohq6c3t08u8hajke4a9v3lgj42g.apps.googleusercontent.com';

  /// Effective Google Web/Server Client ID from `--dart-define=GOOGLE_SERVER_CLIENT_ID`
  /// or [defaultGoogleServerClientId]. Public identifier only (no client secret).
  static String get googleServerClientId {
    const raw = String.fromEnvironment(
      'GOOGLE_SERVER_CLIENT_ID',
      defaultValue: defaultGoogleServerClientId,
    );
    return raw.trim();
  }

  final String baseUrl;
  final Duration timeout;

  const AppConfig({
    required this.baseUrl,
    this.timeout = const Duration(seconds: 10),
  });

  /// True when an explicit `API_BASE_URL` compile-time value was provided.
  static bool get hasConfiguredEnvUrl =>
      const String.fromEnvironment('API_BASE_URL').trim().isNotEmpty;

  /// Optional environment configuration that returns `null` when no API URL
  /// was configured, letting offline-capable repositories use bundled assets
  /// without triggering production URL errors.
  static AppConfig? tryFromEnvironment({
    String? overrideBaseUrl,
    Duration timeout = const Duration(seconds: 10),
  }) {
    final hasOverride =
        overrideBaseUrl != null && overrideBaseUrl.trim().isNotEmpty;
    if (!hasOverride && !hasConfiguredEnvUrl) {
      return null;
    }
    return AppConfig.fromEnvironment(
      overrideBaseUrl: overrideBaseUrl,
      timeout: timeout,
    );
  }

  /// Primary environment-aware entry point for Nyaya Mitra.
  ///
  /// In release mode (`kReleaseMode`), delegates to [AppConfig.production] to
  /// guarantee that development addresses or missing HTTPS URLs never reach users.
  /// In debug or profile mode, delegates to [AppConfig.development].
  factory AppConfig.fromEnvironment({
    String? overrideBaseUrl,
    Duration timeout = const Duration(seconds: 10),
  }) {
    if (kReleaseMode) {
      return AppConfig.production(
        overrideBaseUrl: overrideBaseUrl,
        timeout: timeout,
      );
    }
    return AppConfig.development(
      overrideBaseUrl: overrideBaseUrl,
      timeout: timeout,
    );
  }

  /// Factory for local development environments (Physical Phone, Emulator, Web, Desktop).
  ///
  /// Resolution priority:
  /// 1. Explicit [overrideBaseUrl] (e.g. unit/widget test mock servers).
  /// 2. Compile-time `--dart-define=API_BASE_URL=...` (injected by `run-phone.ps1` or dev tools).
  /// 3. Platform-specific development fallback:
  ///    - Android Emulator: `http://10.0.2.2:8000`
  ///    - Web and Desktop: `http://127.0.0.1:8000`
  factory AppConfig.development({
    String? overrideBaseUrl,
    Duration timeout = const Duration(seconds: 10),
  }) {
    // 1. Explicit argument override
    if (overrideBaseUrl != null && overrideBaseUrl.trim().isNotEmpty) {
      final normalized = normalizeUrl(overrideBaseUrl);
      validateUrl(normalized, isProduction: false);
      return AppConfig(baseUrl: normalized, timeout: timeout);
    }

    // 2. Compile-time environment variable override
    const envBaseUrl = String.fromEnvironment('API_BASE_URL');
    if (envBaseUrl.isNotEmpty) {
      final normalized = normalizeUrl(envBaseUrl);
      validateUrl(normalized, isProduction: false);
      return AppConfig(baseUrl: normalized, timeout: timeout);
    }

    // 3. Platform-specific development defaults
    String defaultUrl = 'http://127.0.0.1:8000';
    if (!kIsWeb) {
      try {
        if (io.Platform.isAndroid) {
          // Default Android fallback targets the standard Android Emulator router alias.
          // Physical devices should always be launched with `--dart-define=API_BASE_URL=http://<PC-IP>:8000`.
          defaultUrl = 'http://10.0.2.2:8000';
        }
      } catch (_) {
        defaultUrl = 'http://127.0.0.1:8000';
      }
    }

    return AppConfig(baseUrl: defaultUrl, timeout: timeout);
  }

  /// Named factory explicitly configured for Android Emulator development.
  factory AppConfig.emulator({
    int port = 8000,
    Duration timeout = const Duration(seconds: 10),
  }) {
    return AppConfig(baseUrl: 'http://10.0.2.2:$port', timeout: timeout);
  }

  /// Named factory explicitly configured for physical phone development over LAN.
  factory AppConfig.physicalPhone({
    required String hostIp,
    int port = 8000,
    Duration timeout = const Duration(seconds: 10),
  }) {
    final cleanIp = hostIp.trim();
    final url = 'http://$cleanIp:$port';
    final normalized = normalizeUrl(url);
    validateUrl(normalized, isProduction: false);
    return AppConfig(baseUrl: normalized, timeout: timeout);
  }

  /// Named factory for production builds.
  ///
  /// Guarantees:
  /// - An explicit HTTPS URL is provided (via [overrideBaseUrl] or `API_BASE_URL`).
  /// - Never silently falls back to localhost, 127.0.0.1, 10.0.2.2, or LAN IPs.
  /// - Throws a descriptive [StateError] if no URL is provided.
  /// - Throws an [ArgumentError] if the provided URL is insecure (non-HTTPS) or points to local/LAN addresses.
  factory AppConfig.production({
    String? overrideBaseUrl,
    Duration timeout = const Duration(seconds: 10),
  }) {
    final rawUrl =
        (overrideBaseUrl != null && overrideBaseUrl.trim().isNotEmpty)
        ? overrideBaseUrl
        : const String.fromEnvironment('API_BASE_URL');

    if (rawUrl.isEmpty) {
      throw StateError(
        'Production API base URL is not configured. Production builds require an explicit '
        'HTTPS backend URL supplied via --dart-define=API_BASE_URL=https://<api-domain>. '
        'Production builds will never silently fall back to local development or emulator addresses.',
      );
    }

    final normalized = normalizeUrl(rawUrl);
    validateUrl(normalized, isProduction: true);
    return AppConfig(baseUrl: normalized, timeout: timeout);
  }

  /// Strips leading and trailing whitespace and removes all trailing slashes.
  static String normalizeUrl(String url) {
    var trimmed = url.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Validates the format and security requirements of an API base URL.
  ///
  /// If [isProduction] is true:
  /// - Must use the `https` scheme.
  /// - Must not use loopback (localhost, 127.0.0.1), emulator (10.0.2.2), or RFC-1918 private LAN addresses.
  static void validateUrl(String url, {bool isProduction = false}) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(
        url,
        'baseUrl',
        'Invalid API base URL. Expected a valid URL with scheme and host (e.g., http://192.168.29.180:8000 or https://api.example.com).',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw ArgumentError.value(
        url,
        'baseUrl',
        'Invalid API base URL scheme "$scheme". Only "http" and "https" are supported.',
      );
    }

    if (isProduction) {
      if (scheme != 'https') {
        throw ArgumentError.value(
          url,
          'baseUrl',
          'Production API base URL must use HTTPS. Insecure HTTP is not permitted in production builds: $url',
        );
      }

      final host = uri.host.toLowerCase();
      if (_isLocalOrLanHost(host)) {
        throw ArgumentError.value(
          url,
          'baseUrl',
          'Production API base URL cannot point to a local development address ($host). '
              'Please specify the authoritative production domain (e.g. https://api.example.com).',
        );
      }
    }
  }

  /// Returns true if [host] represents a loopback, emulator alias, or private LAN address.
  static bool _isLocalOrLanHost(String host) {
    if (host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' ||
        host == '0.0.0.0' ||
        host.endsWith('.local')) {
      return true;
    }

    // Check RFC-1918 Private IPv4 address blocks:
    // - 10.0.0.0/8
    // - 172.16.0.0/12 (172.16.x.x - 172.31.x.x)
    // - 192.168.0.0/16
    // - 169.254.0.0/16 (APIPA link-local)
    if (host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        host.startsWith('169.254.')) {
      return true;
    }

    if (host.startsWith('172.')) {
      final parts = host.split('.');
      if (parts.length >= 2) {
        final secondOctet = int.tryParse(parts[1]);
        if (secondOctet != null && secondOctet >= 16 && secondOctet <= 31) {
          return true;
        }
      }
    }

    return false;
  }

  /// Builds a fully resolved API URI for an [endpoint] and optional [queryParameters].
  ///
  /// Guarantees:
  /// - Missing leading slash on [endpoint] is safely prepended.
  /// - Non-null query parameters are serialized to strings.
  /// - Null query parameters are omitted.
  Uri buildUri(String endpoint, [Map<String, dynamic>? queryParameters]) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final fullUrl = '$baseUrl$cleanEndpoint';

    Map<String, String>? stringParams;
    if (queryParameters != null && queryParameters.isNotEmpty) {
      stringParams = {};
      queryParameters.forEach((key, value) {
        if (value != null) {
          stringParams![key] = value.toString();
        }
      });
    }

    final uri = Uri.parse(fullUrl);
    if (stringParams != null && stringParams.isNotEmpty) {
      return uri.replace(queryParameters: stringParams);
    }
    return uri;
  }
}
