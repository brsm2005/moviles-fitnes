import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitness_tracker/core/di/injection_container.dart';
import 'package:fitness_tracker/core/platform/biometric_api.g.dart';
import 'package:fitness_tracker/features/auth/data/datasources/biometric_datasource.dart';
import 'package:fitness_tracker/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:fitness_tracker/features/auth/domain/usecases/authenticate_user.dart';
import 'package:fitness_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:fitness_tracker/features/auth/presentation/pages/login_page.dart';
import 'package:fitness_tracker/features/home/presentation/pages/home_page.dart';
import 'package:fitness_tracker/main.dart';

class _FakeBiometricHostApi extends BiometricHostApi {
  final bool canAuth;
  final BiometricAuthResult authResult;

  _FakeBiometricHostApi({
    this.canAuth = true,
    required this.authResult,
  });

  @override
  Future<bool> canAuthenticate() async => canAuth;

  @override
  Future<BiometricAuthResult> authenticate() async => authResult;
}

void main() {
  setUpAll(() async {
    await initDependencies();
  });

  testWidgets(
    'LoginPage renders button "Autenticar con Huella" and transitions to home on success',
    (WidgetTester tester) async {
      final api = _FakeBiometricHostApi(
        canAuth: true,
        authResult: BiometricAuthResult(
          success: true,
          message: 'Autenticación biométrica exitosa.',
        ),
      );
      final authBloc = AuthBloc(
        authenticateUser: AuthenticateUser(
          AuthRepositoryImpl(
            biometricDataSource: BiometricDataSourceImpl(api: api),
          ),
        ),
      );

      await tester.pumpWidget(FitnessTrackerApp(authBloc: authBloc));
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Fitness Tracker'), findsOneWidget);
      expect(find.text('Autenticar con Huella'), findsOneWidget);

      await tester.tap(find.text('Autenticar con Huella'));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.text('Actividad'), findsOneWidget);
      expect(find.text('Historial'), findsOneWidget);
      expect(find.text('Finalizar y Guardar Sesión'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.logout));
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Autenticar con Huella'), findsOneWidget);
    },
  );
}
