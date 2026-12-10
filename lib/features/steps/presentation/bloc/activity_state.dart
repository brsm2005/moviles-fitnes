import 'package:equatable/equatable.dart';

import '../../domain/entities/step_data.dart';

/// Estado reactivo del módulo de sensores, clasificación de actividad y caídas.
class ActivityState extends Equatable {
  final bool isMonitoring;
  final StepData stepData;
  final ActivityType lastConfirmedActivity;
  final bool fallAlertActive;
  final bool fallAlertUrgent;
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
    this.errorMessage,
  });

  ActivityState copyWith({
    bool? isMonitoring,
    StepData? stepData,
    ActivityType? lastConfirmedActivity,
    bool? fallAlertActive,
    bool? fallAlertUrgent,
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
        errorMessage,
      ];
}
