import 'package:equatable/equatable.dart';

/// Tipo de actividad física registrada en una sesión de entrenamiento.
enum WorkoutActivityType {
  walking('Caminata'),
  running('Carrera'),
  mixed('Mixta');

  final String label;

  const WorkoutActivityType(this.label);

  /// Convierte un texto proveniente de Supabase o de la UI en [WorkoutActivityType].
  static WorkoutActivityType fromValue(String? value) {
    final String normalized = (value ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'carrera':
      case 'running':
      case 'corriendo':
        return WorkoutActivityType.running;
      case 'mixta':
      case 'mixed':
        return WorkoutActivityType.mixed;
      case 'caminata':
      case 'walking':
      case 'caminando':
      default:
        return WorkoutActivityType.walking;
    }
  }
}

/// Entidad de dominio que representa una sesión histórica de actividad física.
class WorkoutSession extends Equatable {
  final String? id;
  final WorkoutActivityType activityType;
  final int steps;
  final double distanceKm;
  final int durationSeconds;
  final double calories;
  final int fallsDetected;
  final String? notes;
  final DateTime createdAt;

  const WorkoutSession({
    this.id,
    required this.activityType,
    required this.steps,
    required this.distanceKm,
    required this.durationSeconds,
    required this.calories,
    required this.fallsDetected,
    this.notes,
    required this.createdAt,
  });

  /// Duración como objeto [Duration].
  Duration get duration => Duration(seconds: durationSeconds < 0 ? 0 : durationSeconds);

  /// Duración formateada como `HH:MM:SS` o `MM:SS`.
  String get formattedDuration {
    final int safeSeconds = durationSeconds < 0 ? 0 : durationSeconds;
    final int hours = safeSeconds ~/ 3600;
    final int minutes = (safeSeconds % 3600) ~/ 60;
    final int seconds = safeSeconds % 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  /// Velocidad promedio de la sesión en km/h.
  double get averageSpeedKmh {
    if (durationSeconds <= 0 || distanceKm <= 0) return 0.0;
    return distanceKm / (durationSeconds / 3600.0);
  }

  WorkoutSession copyWith({
    String? id,
    WorkoutActivityType? activityType,
    int? steps,
    double? distanceKm,
    int? durationSeconds,
    double? calories,
    int? fallsDetected,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
  }) {
    return WorkoutSession(
      id: id ?? this.id,
      activityType: activityType ?? this.activityType,
      steps: steps ?? this.steps,
      distanceKm: distanceKm ?? this.distanceKm,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      calories: calories ?? this.calories,
      fallsDetected: fallsDetected ?? this.fallsDetected,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        activityType,
        steps,
        distanceKm,
        durationSeconds,
        calories,
        fallsDetected,
        notes,
        createdAt,
      ];
}
