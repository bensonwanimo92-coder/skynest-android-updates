import 'package:chuka/security/biometric_security.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

class _FakeLocalAuthentication extends LocalAuthentication {
  _FakeLocalAuthentication({
    required this.biometricHardware,
    required this.deviceCredential,
    this.authenticationResult = true,
    this.authenticationError,
  });

  final bool biometricHardware;
  final bool deviceCredential;
  final bool authenticationResult;
  final Object? authenticationError;

  @override
  Future<bool> get canCheckBiometrics async => biometricHardware;

  @override
  Future<bool> isDeviceSupported() async => deviceCredential;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<AuthMessages> authMessages = const <AuthMessages>[],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    if (authenticationError case final error?) throw error;
    return authenticationResult;
  }
}

class _UnavailableLocalAuthentication extends LocalAuthentication {
  @override
  Future<bool> get canCheckBiometrics async {
    throw StateError('Biometric service unavailable');
  }
}

void main() {
  group('SkyNest App Lock capability detection', () {
    test('supports a biometric-capable device', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: false,
        ),
      );

      expect(await biometrics.supported, isTrue);
    });

    test('supports a secure device-credential-only device', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: false,
          deviceCredential: true,
        ),
      );

      expect(await biometrics.supported, isTrue);
    });

    test('rejects devices with neither authentication method', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: false,
          deviceCredential: false,
        ),
      );

      expect(await biometrics.supported, isFalse);
    });

    test('fails closed when the platform capability check throws', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _UnavailableLocalAuthentication(),
      );

      expect(await biometrics.supported, isFalse);
    });
  });

  group('SkyNest App Lock authentication result', () {
    test('returns true only when the platform authenticates successfully', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: true,
        ),
      );

      expect(await biometrics.authenticate(), isTrue);
    });

    test('returns false when the user cancels or authentication is unsuccessful', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: false,
        ),
      );

      expect(await biometrics.authenticate(), isFalse);
    });

    test('fails closed when the platform authentication call throws', () async {
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationError: StateError('Authentication service unavailable'),
        ),
      );

      expect(await biometrics.authenticate(), isFalse);
    });
  });
}
