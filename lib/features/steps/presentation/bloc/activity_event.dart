import 'package:equatable/equatable.dart';

import '../../domain/entities/step_data.dart';

/// Eventos del BLoC de monitoreo de sensores y actividad física.
abstract class ActivityEvent extends Equatable {
  const ActivityEvent();

  @override
  List<Object?> get props => [];
}

/// Inicia la escucha del acelerómetro y el servicio TTS.
class StartActivityMonitoring extends ActivityEvent {
  const StartActivityMonitoring();
}

/// Detiene la escucha del acelerómetro y cualquier locución activa.
class StopActivityMonitoring extends ActivityEvent {
  const StopActivityMonitoring();
}

/// Reinicia contadores y estado de sesión manteniendo el monitoreo detenido.
class ResetActivitySession extends ActivityEvent {
  const ResetActivitySession();
}

/// Confirma que el usuario está bien y cierra la alerta de caída activa.
class FallAcknowledged extends ActivityEvent {
  const FallAcknowledged();
}

/// Registra que la alerta de caída escaló a estado urgente tras 15 segundos sin respuesta.
class FallAlertEscalated extends ActivityEvent {
  const FallAlertEscalated();
}

/// Actualiza la cuenta regresiva inicial de 15 segundos ante una caída.
class FallCountdownTicked extends ActivityEvent {
  final int remainingSeconds;

  const FallCountdownTicked(this.remainingSeconds);

  @override
  List<Object?> get props => [remainingSeconds];
}

/// Actualiza la cuenta regresiva extra de 10 segundos antes de enviar SMS y abrir 911.
class FallDialerCountdownTicked extends ActivityEvent {
  final int remainingSeconds;

  const FallDialerCountdownTicked(this.remainingSeconds);

  @override
  List<Object?> get props => [remainingSeconds];
}

/// Ejecuta las acciones de emergencia (SMS automático SOS + marcador 911) tras 15s + 10s.
class FallEmergencyExecutionRequested extends ActivityEvent {
  const FallEmergencyExecutionRequested();
}

/// Evento exclusivo de depuración para simular una caída desde la UI de pruebas.
class SimulateFallRequested extends ActivityEvent {
  const SimulateFallRequested();
}

/// Evento interno emitido cuando llega una lectura procesada del acelerómetro.
class StepDataReceived extends ActivityEvent {
  final StepData stepData;

  const StepDataReceived(this.stepData);

  @override
  List<Object?> get props => [stepData];
}

/// Evento interno emitido ante un error en el stream de sensores.
class SensorErrorOccurred extends ActivityEvent {
  final String message;

  const SensorErrorOccurred(this.message);

  @override
  List<Object?> get props => [message];
}
