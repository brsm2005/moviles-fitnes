import '../entities/auth_result.dart';
import '../repositories/auth_repository.dart';

/// Caso de uso encargado de autenticar al usuario mediante biometría.
class AuthenticateUser {
  final AuthRepository _repository;

  const AuthenticateUser(this._repository);

  /// Verifica si el dispositivo cuenta con biometría disponible.
  Future<bool> canAuthenticate() {
    return _repository.canAuthenticate();
  }

  /// Ejecuta la autenticación biométrica del usuario.
  Future<AuthResult> call() {
    return _repository.authenticate();
  }
}
