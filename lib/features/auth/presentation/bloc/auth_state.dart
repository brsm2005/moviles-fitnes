import 'package:equatable/equatable.dart';

import '../../domain/entities/auth_result.dart';

/// Estados emitidos por [AuthBloc].
abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

/// Estado inicial antes de comprobar disponibilidad biométrica.
class AuthInitial extends AuthState {
  const AuthInitial();
}

/// Estado mientras se verifica o ejecuta la autenticación biométrica.
class AuthLoading extends AuthState {
  const AuthLoading();
}

/// Estado cuando el usuario completó la autenticación exitosamente.
class AuthAuthenticated extends AuthState {
  final AuthResult result;

  const AuthAuthenticated({required this.result});

  @override
  List<Object?> get props => [result];
}

/// Estado cuando el usuario no está autenticado.
class AuthUnauthenticated extends AuthState {
  final bool canAuthenticate;
  final String? message;

  const AuthUnauthenticated({
    required this.canAuthenticate,
    this.message,
  });

  @override
  List<Object?> get props => [canAuthenticate, message];
}

/// Estado cuando ocurre un error o la autenticación biométrica falla/se cancela.
class AuthError extends AuthState {
  final String message;
  final bool canAuthenticate;

  const AuthError({
    required this.message,
    this.canAuthenticate = true,
  });

  @override
  List<Object?> get props => [message, canAuthenticate];
}
