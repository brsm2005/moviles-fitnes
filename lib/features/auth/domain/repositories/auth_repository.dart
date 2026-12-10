import '../entities/auth_result.dart';

/// Contrato del repositorio de autenticación en la capa de dominio.
abstract class AuthRepository {
  /// Verifica si la autenticación biométrica está disponible en el dispositivo.
  Future<bool> canAuthenticate();

  /// Solicita la autenticación biométrica del usuario.
  Future<AuthResult> authenticate();
}
