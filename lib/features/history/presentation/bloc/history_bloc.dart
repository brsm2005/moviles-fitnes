import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/datasources/workout_history_datasource.dart';
import '../../domain/entities/workout_session.dart';
import '../../domain/repositories/workout_history_repository.dart';
import 'history_event.dart';
import 'history_state.dart';

/// BLoC encargado del CRUD completo del historial de actividad física en Supabase.
class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  final WorkoutHistoryRepository _repository;

  HistoryBloc({
    required this._repository,
  }) : super(const HistoryState()) {
    on<LoadWorkoutHistory>(_onLoadHistory);
    on<CreateWorkoutSession>(_onCreateSession);
    on<UpdateWorkoutSession>(_onUpdateSession);
    on<DeleteWorkoutSession>(_onDeleteSession);
    on<ClearHistoryFeedback>(_onClearFeedback);
  }

  Future<void> _onLoadHistory(
    LoadWorkoutHistory event,
    Emitter<HistoryState> emit,
  ) async {
    emit(
      state.copyWith(
        status: HistoryStatus.loading,
        clearError: true,
        clearSuccess: true,
      ),
    );

    try {
      final List<WorkoutSession> sessions = await _repository.getSessions();
      emit(
        state.copyWith(
          status: HistoryStatus.loaded,
          sessions: _sortDescending(sessions),
          clearError: true,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HistoryStatus.error,
          errorMessage: _formatError(error),
        ),
      );
    }
  }

  Future<void> _onCreateSession(
    CreateWorkoutSession event,
    Emitter<HistoryState> emit,
  ) async {
    emit(
      state.copyWith(
        status: HistoryStatus.submitting,
        clearError: true,
        clearSuccess: true,
        clearLastCreated: true,
      ),
    );

    try {
      final WorkoutSession created = await _repository.createSession(event.session);
      final List<WorkoutSession> updated = _sortDescending(
        <WorkoutSession>[created, ...state.sessions],
      );

      emit(
        state.copyWith(
          status: HistoryStatus.loaded,
          sessions: updated,
          lastCreatedSession: created,
          successMessage: 'Sesión guardada en el historial.',
          clearError: true,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HistoryStatus.error,
          errorMessage: _formatError(error),
        ),
      );
    }
  }

  Future<void> _onUpdateSession(
    UpdateWorkoutSession event,
    Emitter<HistoryState> emit,
  ) async {
    emit(
      state.copyWith(
        status: HistoryStatus.submitting,
        clearError: true,
        clearSuccess: true,
      ),
    );

    try {
      final WorkoutSession updatedSession = await _repository.updateSession(
        id: event.id,
        activityType: event.activityType,
        notes: event.notes,
      );

      final List<WorkoutSession> updatedList = state.sessions
          .map(
            (WorkoutSession item) =>
                item.id == updatedSession.id ? updatedSession : item,
          )
          .toList();

      emit(
        state.copyWith(
          status: HistoryStatus.loaded,
          sessions: _sortDescending(updatedList),
          successMessage: 'Sesión actualizada correctamente.',
          clearError: true,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HistoryStatus.error,
          errorMessage: _formatError(error),
        ),
      );
    }
  }

  Future<void> _onDeleteSession(
    DeleteWorkoutSession event,
    Emitter<HistoryState> emit,
  ) async {
    emit(
      state.copyWith(
        status: HistoryStatus.submitting,
        clearError: true,
        clearSuccess: true,
      ),
    );

    try {
      await _repository.deleteSession(event.id);
      final List<WorkoutSession> remaining = state.sessions
          .where((WorkoutSession item) => item.id != event.id)
          .toList();

      emit(
        state.copyWith(
          status: HistoryStatus.loaded,
          sessions: remaining,
          successMessage: 'Sesión eliminada del historial.',
          clearError: true,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HistoryStatus.error,
          errorMessage: _formatError(error),
        ),
      );
    }
  }

  void _onClearFeedback(
    ClearHistoryFeedback event,
    Emitter<HistoryState> emit,
  ) {
    emit(
      state.copyWith(
        status: state.status == HistoryStatus.error && state.sessions.isNotEmpty
            ? HistoryStatus.loaded
            : state.status,
        clearError: true,
        clearSuccess: true,
      ),
    );
  }

  List<WorkoutSession> _sortDescending(List<WorkoutSession> items) {
    final List<WorkoutSession> copy = List<WorkoutSession>.from(items);
    copy.sort(
      (WorkoutSession a, WorkoutSession b) => b.createdAt.compareTo(a.createdAt),
    );
    return copy;
  }

  String _formatError(Object error) {
    if (error is WorkoutHistoryException) {
      return error.message;
    }
    return 'Ocurrió un error al sincronizar el historial: $error';
  }
}
