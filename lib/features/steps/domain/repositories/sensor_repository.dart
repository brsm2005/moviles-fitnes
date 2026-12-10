import '../entities/step_data.dart';

/// Contrato del repositorio de sensores en la capa de dominio.
abstract class SensorRepository {
  /// Emite lecturas procesadas del acelerómetro ([StepData]) en tiempo real.
  Stream<StepData> watchStepData();

  /// Reinicia el estado interno de los sensores y contadores de sesión.
  void resetSensors();

  /// Confirma que el usuario atendió la alerta de caída para reanudar la detección.
  void acknowledgeFall();
}
