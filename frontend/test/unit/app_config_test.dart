import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/config/app_config.dart';

void main() {
  group('AppConfig Environment-Based Configuration Unit Tests', () {
    test(
      'explicit overrideBaseUrl takes precedence in AppConfig.development',
      () {
        final config = AppConfig.development(
          overrideBaseUrl: 'http://192.168.29.180:8000',
        );
        expect(config.baseUrl, 'http://192.168.29.180:8000');
        expect(config.timeout, const Duration(seconds: 10));
      },
    );

    test('URL normalization trims whitespace and strips trailing slashes', () {
      expect(
        AppConfig.normalizeUrl('  http://192.168.29.180:8000/  '),
        'http://192.168.29.180:8000',
      );
      expect(
        AppConfig.normalizeUrl('http://192.168.29.180:8000///'),
        'http://192.168.29.180:8000',
      );
      expect(
        AppConfig.normalizeUrl('  https://api.example.com/api/v1/  '),
        'https://api.example.com/api/v1',
      );
    });

    test('buildUri formats endpoints and query parameters properly', () {
      const config = AppConfig(baseUrl: 'http://192.168.29.180:8000');

      // Prepends missing leading slash
      final uriWithoutSlash = config.buildUri('sections/1');
      expect(
        uriWithoutSlash.toString(),
        'http://192.168.29.180:8000/sections/1',
      );

      // Preserves existing leading slash
      final uriWithSlash = config.buildUri('/sections/1');
      expect(uriWithSlash.toString(), 'http://192.168.29.180:8000/sections/1');

      // Serializes query parameters, drops null entries
      final uriWithParams = config.buildUri('/sections/', {
        'act': 'bnss',
        'page': 1,
        'page_size': 50,
        'search': 'arrest',
        'ignored_param': null,
      });

      expect(uriWithParams.queryParameters, {
        'act': 'bnss',
        'page': '1',
        'page_size': '50',
        'search': 'arrest',
      });
      expect(
        uriWithParams.queryParameters.containsKey('ignored_param'),
        isFalse,
      );
    });

    test('AppConfig.physicalPhone constructs valid LAN backend URL', () {
      final config = AppConfig.physicalPhone(
        hostIp: '192.168.29.180',
        port: 8000,
      );
      expect(config.baseUrl, 'http://192.168.29.180:8000');
      expect(config.timeout, const Duration(seconds: 10));

      // Supports custom port
      final customPortConfig = AppConfig.physicalPhone(
        hostIp: ' 192.168.1.150 ',
        port: 8080,
      );
      expect(customPortConfig.baseUrl, 'http://192.168.1.150:8080');
    });

    test('AppConfig.emulator constructs standard 10.0.2.2 alias', () {
      final config = AppConfig.emulator();
      expect(config.baseUrl, 'http://10.0.2.2:8000');

      final customPortConfig = AppConfig.emulator(port: 9000);
      expect(customPortConfig.baseUrl, 'http://10.0.2.2:9000');
    });

    test(
      'AppConfig.development provides universal HTTPS default URL and timeout',
      () {
        final config = AppConfig.development();
        expect(config.baseUrl, AppConfig.defaultApiBaseUrl);
        expect(config.baseUrl.startsWith('https://'), isTrue);
        expect(config.timeout, const Duration(seconds: 10));
      },
    );

    test('AppConfig.production accepts valid HTTPS domain', () {
      final config = AppConfig.production(
        overrideBaseUrl: 'https://api.example.com',
      );
      expect(config.baseUrl, 'https://api.example.com');
    });

    test(
      'AppConfig.production defaults to hosted Production HTTPS backend when no override is provided',
      () {
        final config = AppConfig.production();
        expect(config.baseUrl, AppConfig.productionApiBaseUrl);
        expect(config.baseUrl, 'https://nyaya-mitra-dpho.onrender.com');
        expect(config.baseUrl.startsWith('https://'), isTrue);
        expect(config.baseUrl, isNot(AppConfig.defaultApiBaseUrl));
        expect(config.baseUrl, isNot(contains('preview')));
        expect(config.baseUrl, isNot(contains('localhost')));
        expect(config.baseUrl, isNot(contains('127.0.0.1')));
        expect(config.baseUrl, isNot(contains('10.0.2.2')));
      },
    );

    test(
      'AppConfig.development preserves Preview backend default separate from Production',
      () {
        expect(
          AppConfig.defaultApiBaseUrl,
          'https://nyaya-mitra-api-preview.onrender.com',
        );
        expect(
          AppConfig.fromEnvironment().baseUrl,
          AppConfig.defaultApiBaseUrl,
        );
        expect(
          AppConfig.productionApiBaseUrl,
          isNot(AppConfig.defaultApiBaseUrl),
        );
      },
    );

    test('AppConfig.production rejects insecure plain HTTP URLs', () {
      expect(
        () => AppConfig.production(overrideBaseUrl: 'http://api.example.com'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('Production API base URL must use HTTPS'),
          ),
        ),
      );
    });

    test('AppConfig.production rejects localhost and loopback addresses', () {
      expect(
        () => AppConfig.production(overrideBaseUrl: 'https://localhost:8000'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains(
              'Production API base URL cannot point to a local development address',
            ),
          ),
        ),
      );

      expect(
        () => AppConfig.production(overrideBaseUrl: 'https://127.0.0.1:8000'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains(
              'Production API base URL cannot point to a local development address',
            ),
          ),
        ),
      );
    });

    test(
      'AppConfig.production rejects emulator alias and RFC-1918 LAN IPs',
      () {
        // Emulator alias
        expect(
          () => AppConfig.production(overrideBaseUrl: 'https://10.0.2.2:8000'),
          throwsA(isA<ArgumentError>()),
        );

        // 192.168.x.x LAN IP
        expect(
          () => AppConfig.production(
            overrideBaseUrl: 'https://192.168.29.180:8000',
          ),
          throwsA(isA<ArgumentError>()),
        );

        // 10.x.x.x LAN IP
        expect(
          () => AppConfig.production(overrideBaseUrl: 'https://10.1.2.3:8000'),
          throwsA(isA<ArgumentError>()),
        );

        // 172.16-31.x.x LAN IP
        expect(
          () =>
              AppConfig.production(overrideBaseUrl: 'https://172.20.10.5:8000'),
          throwsA(isA<ArgumentError>()),
        );
      },
    );

    test('validateUrl rejects invalid or non-HTTP schemes', () {
      expect(
        () => AppConfig.validateUrl('ftp://api.example.com'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('Only "http" and "https" are supported'),
          ),
        ),
      );

      expect(
        () => AppConfig.validateUrl('invalid-url-without-scheme'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('Expected a valid URL with scheme and host'),
          ),
        ),
      );
    });
  });
}
