import 'package:equatable/equatable.dart';

/// Resultado de un intento de autenticación biométrica o de usuario.
class AuthResult extends Equatable {
  final bool success;
  final String message;

  const AuthResult({
    required this.success,
    this.message = '',
  });

  AuthResult copyWith({
    bool? success,
    String? message,
  }) {
    return AuthResult(
      success: success ?? this.success,
      message: message ?? this.message,
    );
  }

  @override
  List<Object?> get props => [success, message];
}
