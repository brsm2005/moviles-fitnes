import 'package:equatable/equatable.dart';

import '../../../history/domain/entities/workout_session.dart';
import '../../domain/entities/step_data.dart';

/// Estado reactivo del módulo de sensores, clasificación de actividad y caídas.
class ActivityState extends Equatable {
  final bool isMonitoring;
  final StepData stepData;
  final ActivityType lastConfirmedActivity;
  final bool fallAlertActive;
  final bool fallAlertUrgent;
  final int fallsDetected;
  final bool hasWalked;
  final bool hasRun;
  final DateTime? sessionStartedAt;
  final String? errorMessage;

  const ActivityState({
    this.isMonitoring = false,
    this.stepData = const StepData(
      stepCount: 0,
      activityType: ActivityType.stationary,
      magnitude: 0.0,
    ),
    this.lastConfirmedActivity = ActivityType.stationary,
    this.fallAlertActive = false,
    this.fallAlertUrgent = false,
    this.fallsDetected = 0,
    this.hasWalked = false,
    this.hasRun = false,
    this.sessionStartedAt,
    this.errorMessage,
  });

  /// Clasifica el tipo global de sesión acumulada según las actividades detectadas.
  WorkoutActivityType get inferredWorkoutActivityType {
    if (hasWalked && hasRun) return WorkoutActivityType.mixed;
    if (hasRun || lastConfirmedActivity == ActivityType.running) {
      return WorkoutActivityType.running;
    }
    return WorkoutActivityType.walking;
  }

  ActivityState copyWith({
    bool? isMonitoring,
    StepData? stepData,
    ActivityType? lastConfirmedActivity,
    bool? fallAlertActive,
    bool? fallAlertUrgent,
    int? fallsDetected,
    bool? hasWalked,
    bool? hasRun,
    DateTime? sessionStartedAt,
    bool clearSessionStartedAt = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ActivityState(
      isMonitoring: isMonitoring ?? this.isMonitoring,
      stepData: stepData ?? this.stepData,
      lastConfirmedActivity:
          lastConfirmedActivity ?? this.lastConfirmedActivity,
      fallAlertActive: fallAlertActive ?? this.fallAlertActive,
      fallAlertUrgent: fallAlertUrgent ?? this.fallAlertUrgent,
      fallsDetected: fallsDetected ?? this.fallsDetected,
      hasWalked: hasWalked ?? this.hasWalked,
      hasRun: hasRun ?? this.hasRun,
      sessionStartedAt: clearSessionStartedAt
          ? null
          : (sessionStartedAt ?? this.sessionStartedAt),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isMonitoring,
        stepData,
        lastConfirmedActivity,
        fallAlertActive,
        fallAlertUrgent,
        fallsDetected,
        hasWalked,
        hasRun,
        sessionStartedAt,
        errorMessage,
      ];
}
