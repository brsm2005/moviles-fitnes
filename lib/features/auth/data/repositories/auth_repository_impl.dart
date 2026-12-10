import '../../domain/entities/auth_result.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/biometric_datasource.dart';

/// Implementación del repositorio de autenticación respaldada por [BiometricDataSource].
class AuthRepositoryImpl implements AuthRepository {
  final BiometricDataSource biometricDataSource;

  const AuthRepositoryImpl({required this.biometricDataSource});

  @override
  Future<bool> canAuthenticate() {
    return biometricDataSource.canAuthenticate();
  }

  @override
  Future<AuthResult> authenticate() {
    return biometricDataSource.authenticate();
  }
}
