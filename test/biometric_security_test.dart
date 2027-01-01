import 'package:chuka/security/biometric_security.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocalAuthentication extends LocalAuthentication {
  _FakeLocalAuthentication({
    required this.biometricHardware,
    required this.deviceCredential,
    this.authenticationResult = true,
    this.authenticationResults = const <bool>[],
    this.authenticationError,
  }) : _authenticationResults = List<bool>.of(authenticationResults);

  final bool biometricHardware;
  final bool deviceCredential;
  final bool authenticationResult;
  final List<bool> _authenticationResults;
  int authenticationCalls = 0;
  final Object? authenticationError;

  @override
  Future<bool> get canCheckBiometrics async => biometricHardware;

  @override
  Future<bool> isDeviceSupported() async => deviceCredential;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<dynamic> authMessages = const <dynamic>[],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    authenticationCalls++;
    if (authenticationError case final error?) throw error;
    if (_authenticationResults.isNotEmpty) {
      return _authenticationResults.removeAt(0);
    }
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


  group('SkyNest App Lock default dependency', () {
    testWidgets('uses the production biometric singleton when no test service is injected',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        MaterialApp(
          home: BiometricLockGate(
            child: const Text('SkyNest dashboard'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SkyNest dashboard'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SkyNest App Lock gate', () {
    testWidgets('failed authentication stays locked and a later retry unlocks',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'skynest_biometric_app_lock': true,
      });
      final platform = _FakeLocalAuthentication(
        biometricHardware: true,
        deviceCredential: true,
        authenticationResults: <bool>[false, true],
      );
      final biometrics = SkyNestBiometrics.forTesting(platform);

      await tester.pumpWidget(
        MaterialApp(
          home: BiometricLockGate(
            biometrics: biometrics,
            child: const Text('Private dashboard'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SkyNest is locked'), findsOneWidget);
      expect(find.text('Private dashboard'), findsNothing);
      expect(platform.authenticationCalls, 1);

      await tester.tap(find.text('Unlock SkyNest'));
      await tester.pumpAndSettle();

      expect(find.text('Private dashboard'), findsOneWidget);
      expect(find.text('SkyNest is locked'), findsNothing);
      expect(platform.authenticationCalls, 2);
    });
  });

  group('SkyNest App Lock preference persistence', () {
    test('enabling persists only after successful authentication', () async {
      SharedPreferences.setMockInitialValues({});
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: true,
        ),
      );

      expect(await biometrics.enable(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isTrue);
    });

    test('cancelled enable leaves App Lock disabled', () async {
      SharedPreferences.setMockInitialValues({});
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: false,
        ),
      );

      expect(await biometrics.enable(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isNull);
    });

    test('cancelled disable preserves the existing enabled setting', () async {
      SharedPreferences.setMockInitialValues({
        'skynest_biometric_app_lock': true,
      });
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: false,
        ),
      );

      await expectLater(biometrics.disable(), throwsA(isA<StateError>()));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isTrue);
    });

    test('successful disable clears the persisted App Lock setting', () async {
      SharedPreferences.setMockInitialValues({
        'skynest_biometric_app_lock': true,
      });
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationResult: true,
        ),
      );

      await biometrics.disable();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isFalse);
    });
    test('platform failure while enabling leaves App Lock disabled', () async {
      SharedPreferences.setMockInitialValues({});
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationError: StateError('Authentication service unavailable'),
        ),
      );

      expect(await biometrics.enable(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isNull);
    });

    test('platform failure while disabling preserves the enabled setting', () async {
      SharedPreferences.setMockInitialValues({
        'skynest_biometric_app_lock': true,
      });
      final biometrics = SkyNestBiometrics.forTesting(
        _FakeLocalAuthentication(
          biometricHardware: true,
          deviceCredential: true,
          authenticationError: StateError('Authentication service unavailable'),
        ),
      );

      await expectLater(biometrics.disable(), throwsA(isA<StateError>()));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('skynest_biometric_app_lock'), isTrue);
    });
  });
}
