import '../../domain/entities/workout_session.dart';
import '../../domain/repositories/workout_history_repository.dart';
import '../datasources/workout_history_datasource.dart';
import '../models/workout_session_model.dart';

/// Implementación de [WorkoutHistoryRepository] respaldada por [WorkoutHistoryDataSource].
class WorkoutHistoryRepositoryImpl implements WorkoutHistoryRepository {
  final WorkoutHistoryDataSource _dataSource;

  const WorkoutHistoryRepositoryImpl({
    required this._dataSource,
  });

  @override
  Future<WorkoutSession> createSession(WorkoutSession session) {
    return _dataSource.createSession(WorkoutSessionModel.fromEntity(session));
  }

  @override
  Future<List<WorkoutSession>> getSessions() {
    return _dataSource.getSessions();
  }

  @override
  Future<WorkoutSession> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  }) {
    return _dataSource.updateSession(
      id: id,
      activityType: activityType,
      notes: notes,
    );
  }

  @override
  Future<void> deleteSession(String id) {
    return _dataSource.deleteSession(id);
  }
}
