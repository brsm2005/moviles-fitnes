import 'package:equatable/equatable.dart';

/// Tipo de actividad física detectada a partir del acelerómetro.
enum ActivityType {
  stationary,
  walking,
  running,
  fall;

  String get label {
    switch (this) {
      case ActivityType.stationary:
        return 'Quieto';
      case ActivityType.walking:
        return 'Caminando';
      case ActivityType.running:
        return 'Corriendo';
      case ActivityType.fall:
        return 'Caída';
    }
  }
}

/// Datos de conteo de pasos y clasificación de actividad física.
class StepData extends Equatable {
  final int stepCount;
  final ActivityType activityType;
  final double magnitude;
  final double estimatedCalories;

  const StepData({
    required this.stepCount,
    required this.activityType,
    this.magnitude = 0.0,
    double? estimatedCalories,
  }) : estimatedCalories = estimatedCalories ?? stepCount * 0.04;

  StepData copyWith({
    int? stepCount,
    ActivityType? activityType,
    double? magnitude,
    double? estimatedCalories,
  }) {
    final int nextSteps = stepCount ?? this.stepCount;
    return StepData(
      stepCount: nextSteps,
      activityType: activityType ?? this.activityType,
      magnitude: magnitude ?? this.magnitude,
      estimatedCalories: estimatedCalories ??
          (stepCount != null ? nextSteps * 0.04 : this.estimatedCalories),
    );
  }

  @override
  List<Object?> get props => [
        stepCount,
        activityType,
        magnitude,
        estimatedCalories,
      ];
}
