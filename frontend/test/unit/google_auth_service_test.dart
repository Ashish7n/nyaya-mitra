import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:nyaya_mitra/features/account/services/google_auth_service.dart';

void main() {
  group('PluginGoogleAuthService Android error classification', () {
    test('treats normal user sheet dismissal as cancellation', () {
      final mapped = PluginGoogleAuthService.mapAuthenticateException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'activity is cancelled by the user.',
        ),
        isWeb: false,
        elapsedMs: 1200,
      );
      expect(mapped, isA<GoogleSignInCancelledException>());
    });

    test(
      'surfaces Credential Manager [28444] developer-console error disguised as canceled',
      () {
        final mapped = PluginGoogleAuthService.mapAuthenticateException(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description: '[28444] Developer console is not set up correctly.',
          ),
          isWeb: false,
          elapsedMs: 1500,
        );
        expect(
          mapped,
          isA<GoogleSignInAuthException>().having(
            (e) => e.message,
            'message',
            allOf(contains('28444'), contains('SHA-1')),
          ),
        );
      },
    );

    test(
      'surfaces fast Android cancellation (<600ms) with diagnostic hint instead of silent failure',
      () {
        final mapped = PluginGoogleAuthService.mapAuthenticateException(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description: 'Caller not whitelisted',
          ),
          isWeb: false,
          elapsedMs: 180,
        );
        expect(
          mapped,
          isA<GoogleSignInAuthException>().having(
            (e) => e.message,
            'message',
            contains('Caller not whitelisted'),
          ),
        );
      },
    );

    test(
      'preserves diagnostic details for providerConfigurationError and maps NoCredential',
      () {
        final providerErr = PluginGoogleAuthService.mapAuthenticateException(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.providerConfigurationError,
            description: 'Credential Manager not supported',
          ),
          isWeb: false,
        );
        expect(
          providerErr,
          isA<GoogleSignInAuthException>().having(
            (e) => e.message,
            'message',
            contains('Credential Manager not supported'),
          ),
        );

        final noCred = PluginGoogleAuthService.mapAuthenticateException(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
            description: 'No credential available: No credentials available',
          ),
          isWeb: false,
        );
        expect(
          noCred,
          isA<GoogleSignInAuthException>().having(
            (e) => e.message,
            'message',
            contains('release SHA-1 in Google Cloud Console'),
          ),
        );
      },
    );
  });
}
