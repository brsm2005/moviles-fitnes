import '../entities/workout_session.dart';

/// Repositorio de dominio para gestionar el historial de sesiones deportivas.
abstract class WorkoutHistoryRepository {
  Future<WorkoutSession> createSession(WorkoutSession session);

  Future<List<WorkoutSession>> getSessions();

  Future<WorkoutSession> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  });

  Future<void> deleteSession(String id);
}
