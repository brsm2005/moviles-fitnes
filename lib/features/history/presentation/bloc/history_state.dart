import 'package:equatable/equatable.dart';

import '../../domain/entities/workout_session.dart';

/// Estado de carga/mutación del módulo de historial.
enum HistoryStatus {
  initial,
  loading,
  loaded,
  submitting,
  error,
}

/// Estado reactivo de [HistoryBloc].
class HistoryState extends Equatable {
  final HistoryStatus status;
  final List<WorkoutSession> sessions;
  final WorkoutSession? lastCreatedSession;
  final String? successMessage;
  final String? errorMessage;

  const HistoryState({
    this.status = HistoryStatus.initial,
    this.sessions = const <WorkoutSession>[],
    this.lastCreatedSession,
    this.successMessage,
    this.errorMessage,
  });

  bool get isLoading => status == HistoryStatus.loading;

  bool get isSubmitting => status == HistoryStatus.submitting;

  int get totalSteps =>
      sessions.fold<int>(0, (int sum, WorkoutSession s) => sum + s.steps);

  double get totalDistanceKm =>
      sessions.fold<double>(0.0, (double sum, WorkoutSession s) => sum + s.distanceKm);

  double get totalCalories =>
      sessions.fold<double>(0.0, (double sum, WorkoutSession s) => sum + s.calories);

  HistoryState copyWith({
    HistoryStatus? status,
    List<WorkoutSession>? sessions,
    WorkoutSession? lastCreatedSession,
    bool clearLastCreated = false,
    String? successMessage,
    bool clearSuccess = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      status: status ?? this.status,
      sessions: sessions ?? this.sessions,
      lastCreatedSession: clearLastCreated
          ? null
          : (lastCreatedSession ?? this.lastCreatedSession),
      successMessage:
          clearSuccess ? null : (successMessage ?? this.successMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        sessions,
        lastCreatedSession,
        successMessage,
        errorMessage,
      ];
}
