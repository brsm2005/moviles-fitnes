import 'package:equatable/equatable.dart';

import '../../domain/entities/workout_session.dart';

/// Eventos del BLoC de historial de sesiones deportivas.
abstract class HistoryEvent extends Equatable {
  const HistoryEvent();

  @override
  List<Object?> get props => [];
}

/// Carga todas las sesiones ordenadas por fecha descendente.
class LoadWorkoutHistory extends HistoryEvent {
  const LoadWorkoutHistory();
}

/// Crea y guarda una nueva sesión de entrenamiento en Supabase.
class CreateWorkoutSession extends HistoryEvent {
  final WorkoutSession session;

  const CreateWorkoutSession(this.session);

  @override
  List<Object?> get props => [session];
}

/// Actualiza el tipo de actividad y/o la nota de una sesión guardada.
class UpdateWorkoutSession extends HistoryEvent {
  final String id;
  final WorkoutActivityType activityType;
  final String? notes;

  const UpdateWorkoutSession({
    required this.id,
    required this.activityType,
    this.notes,
  });

  @override
  List<Object?> get props => [id, activityType, notes];
}

/// Elimina una sesión del historial en Supabase.
class DeleteWorkoutSession extends HistoryEvent {
  final String id;

  const DeleteWorkoutSession(this.id);

  @override
  List<Object?> get props => [id];
}

/// Limpia mensajes transitorios de éxito o error después de mostrarlos en UI.
class ClearHistoryFeedback extends HistoryEvent {
  const ClearHistoryFeedback();
}
