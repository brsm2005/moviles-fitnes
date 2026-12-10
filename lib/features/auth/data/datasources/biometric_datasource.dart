import 'package:flutter/services.dart';

import '../../../../core/platform/biometric_api.g.dart';
import '../../domain/entities/auth_result.dart';

/// Contrato para la fuente de datos de autenticación biométrica nativa.
abstract class BiometricDataSource {
  /// Indica si el dispositivo soporta y tiene configurada autenticación biométrica.
  Future<bool> canAuthenticate();

  /// Ejecuta el flujo de autenticación biométrica nativo.
  Future<AuthResult> authenticate();
}

/// Implementación que delega en la API generada por Pigeon ([BiometricHostApi]).
class BiometricDataSourceImpl implements BiometricDataSource {
  final BiometricHostApi _api;

  BiometricDataSourceImpl({BiometricHostApi? api})
      : _api = api ?? BiometricHostApi();

  @override
  Future<bool> canAuthenticate() async {
    try {
      return await _api.canAuthenticate();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<AuthResult> authenticate() async {
    try {
      final BiometricAuthResult result = await _api.authenticate();
      final String message = (result.message != null && result.message!.isNotEmpty)
          ? result.message!
          : (result.success
              ? 'Autenticación biométrica exitosa.'
              : 'No se pudo completar la autenticación biométrica.');
      return AuthResult(
        success: result.success,
        message: message,
      );
    } on PlatformException catch (e) {
      return AuthResult(
        success: false,
        message: e.message ?? 'Error al comunicarse con el sensor biométrico.',
      );
    } catch (e) {
      return AuthResult(
        success: false,
        message: 'Error inesperado durante la autenticación: $e',
      );
    }
  }
}
