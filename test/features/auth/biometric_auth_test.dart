import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/core/platform/biometric_api.g.dart';
import 'package:fitness_tracker/features/auth/data/datasources/biometric_datasource.dart';
import 'package:fitness_tracker/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:fitness_tracker/features/auth/domain/usecases/authenticate_user.dart';
import 'package:fitness_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:fitness_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:fitness_tracker/features/auth/presentation/bloc/auth_state.dart';

class _FakeBiometricHostApi extends BiometricHostApi {
  bool canAuthenticateResponse;
  BiometricAuthResult authenticateResponse;
  PlatformException? errorToThrow;

  _FakeBiometricHostApi({
    this.canAuthenticateResponse = true,
    BiometricAuthResult? authenticateResponse,
    this.errorToThrow,
  }) : authenticateResponse = authenticateResponse ??
            BiometricAuthResult(
              success: true,
              message: 'Autenticación biométrica exitosa.',
            );

  @override
  Future<bool> canAuthenticate() async {
    if (errorToThrow != null) throw errorToThrow!;
    return canAuthenticateResponse;
  }

  @override
  Future<BiometricAuthResult> authenticate() async {
    if (errorToThrow != null) throw errorToThrow!;
    return authenticateResponse;
  }
}

void main() {
  group('BiometricDataSourceImpl', () {
    test('returns true when Pigeon canAuthenticate succeeds', () async {
      final api = _FakeBiometricHostApi(canAuthenticateResponse: true);
      final dataSource = BiometricDataSourceImpl(api: api);

      expect(await dataSource.canAuthenticate(), isTrue);
    });

    test('returns false when Pigeon canAuthenticate throws PlatformException', () async {
      final api = _FakeBiometricHostApi(
        errorToThrow: PlatformException(code: 'ERR', message: 'No sensor'),
      );
      final dataSource = BiometricDataSourceImpl(api: api);

      expect(await dataSource.canAuthenticate(), isFalse);
    });

    test('maps BiometricAuthResult from Pigeon to domain AuthResult', () async {
      final api = _FakeBiometricHostApi(
        authenticateResponse: BiometricAuthResult(
          success: true,
          message: 'Autenticación biométrica exitosa.',
        ),
      );
      final dataSource = BiometricDataSourceImpl(api: api);

      final result = await dataSource.authenticate();
      expect(result.success, isTrue);
      expect(result.message, 'Autenticación biométrica exitosa.');
    });

    test('handles PlatformException gracefully on authenticate', () async {
      final api = _FakeBiometricHostApi(
        errorToThrow: PlatformException(
          code: 'BIOMETRIC_ERROR',
          message: 'Sensor no disponible',
        ),
      );
      final dataSource = BiometricDataSourceImpl(api: api);

      final result = await dataSource.authenticate();
      expect(result.success, isFalse);
      expect(result.message, 'Sensor no disponible');
    });
  });

  group('AuthenticateUser & AuthBloc', () {
    test('emits AuthLoading then AuthAuthenticated on successful auth', () async {
      final api = _FakeBiometricHostApi(
        authenticateResponse: BiometricAuthResult(
          success: true,
          message: 'OK',
        ),
      );
      final repository = AuthRepositoryImpl(
        biometricDataSource: BiometricDataSourceImpl(api: api),
      );
      final useCase = AuthenticateUser(repository);
      final bloc = AuthBloc(authenticateUser: useCase);

      final statesFuture = expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthAuthenticated>()
              .having((s) => s.result.success, 'success', isTrue)
              .having((s) => s.result.message, 'message', 'OK'),
        ]),
      );

      bloc.add(const AuthenticateRequested());
      await statesFuture;
      await bloc.close();
    });

    test('emits AuthLoading then AuthError when authentication fails', () async {
      final api = _FakeBiometricHostApi(
        authenticateResponse: BiometricAuthResult(
          success: false,
          message: 'Autenticación cancelada por el usuario.',
        ),
      );
      final repository = AuthRepositoryImpl(
        biometricDataSource: BiometricDataSourceImpl(api: api),
      );
      final useCase = AuthenticateUser(repository);
      final bloc = AuthBloc(authenticateUser: useCase);

      final statesFuture = expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthError>().having(
            (s) => s.message,
            'message',
            'Autenticación cancelada por el usuario.',
          ),
        ]),
      );

      bloc.add(const AuthenticateRequested());
      await statesFuture;
      await bloc.close();
    });

    test('CheckBiometricAvailability emits AuthUnauthenticated with availability flag', () async {
      final api = _FakeBiometricHostApi(canAuthenticateResponse: false);
      final repository = AuthRepositoryImpl(
        biometricDataSource: BiometricDataSourceImpl(api: api),
      );
      final bloc = AuthBloc(authenticateUser: AuthenticateUser(repository));

      final statesFuture = expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthUnauthenticated>()
              .having((s) => s.canAuthenticate, 'canAuthenticate', isFalse),
        ]),
      );

      bloc.add(const CheckBiometricAvailability());
      await statesFuture;
      await bloc.close();
    });
  });
}
