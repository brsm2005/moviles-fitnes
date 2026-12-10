import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/authenticate_user.dart';
import 'auth_event.dart';
import 'auth_state.dart';

/// BLoC responsable de gestionar el estado de autenticación biométrica.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthenticateUser authenticateUser;
  bool _canAuthenticate = true;

  AuthBloc({required this.authenticateUser}) : super(const AuthInitial()) {
    on<CheckBiometricAvailability>(_onCheckBiometricAvailability);
    on<AuthenticateRequested>(_onAuthenticateRequested);
    on<LogoutRequested>(_onLogoutRequested);
  }

  Future<void> _onCheckBiometricAvailability(
    CheckBiometricAvailability event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      _canAuthenticate = await authenticateUser.canAuthenticate();
      emit(
        AuthUnauthenticated(
          canAuthenticate: _canAuthenticate,
          message: _canAuthenticate
              ? null
              : 'La autenticación biométrica no está configurada o disponible en este dispositivo.',
        ),
      );
    } catch (e) {
      _canAuthenticate = false;
      emit(
        AuthError(
          message: 'No se pudo verificar la disponibilidad biométrica: $e',
          canAuthenticate: false,
        ),
      );
    }
  }

  Future<void> _onAuthenticateRequested(
    AuthenticateRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final result = await authenticateUser();
      if (result.success) {
        emit(AuthAuthenticated(result: result));
      } else {
        emit(
          AuthError(
            message: result.message.isNotEmpty
                ? result.message
                : 'No se pudo completar la autenticación biométrica.',
            canAuthenticate: _canAuthenticate,
          ),
        );
      }
    } catch (e) {
      emit(
        AuthError(
          message: 'Error inesperado al autenticar: $e',
          canAuthenticate: _canAuthenticate,
        ),
      );
    }
  }

  void _onLogoutRequested(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) {
    emit(
      AuthUnauthenticated(
        canAuthenticate: _canAuthenticate,
        message: 'Sesión cerrada.',
      ),
    );
  }
}
