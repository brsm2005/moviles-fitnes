import 'package:equatable/equatable.dart';

/// Eventos soportados por [AuthBloc].
abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

/// Verifica si la autenticación biométrica está disponible en el dispositivo.
class CheckBiometricAvailability extends AuthEvent {
  const CheckBiometricAvailability();
}

/// Inicia el proceso de autenticación biométrica con huella.
class AuthenticateRequested extends AuthEvent {
  const AuthenticateRequested();
}

/// Cierra la sesión actual del usuario.
class LogoutRequested extends AuthEvent {
  const LogoutRequested();
}
