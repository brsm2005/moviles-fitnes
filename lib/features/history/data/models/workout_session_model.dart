import '../../domain/entities/workout_session.dart';

/// Modelo serializable de [WorkoutSession] para la tabla `workout_sessions` en Supabase.
class WorkoutSessionModel extends WorkoutSession {
  const WorkoutSessionModel({
    super.id,
    required super.activityType,
    required super.steps,
    required super.distanceKm,
    required super.durationSeconds,
    required super.calories,
    required super.fallsDetected,
    super.notes,
    required super.createdAt,
  });

  factory WorkoutSessionModel.fromEntity(WorkoutSession entity) {
    return WorkoutSessionModel(
      id: entity.id,
      activityType: entity.activityType,
      steps: entity.steps,
      distanceKm: entity.distanceKm,
      durationSeconds: entity.durationSeconds,
      calories: entity.calories,
      fallsDetected: entity.fallsDetected,
      notes: entity.notes,
      createdAt: entity.createdAt,
    );
  }

  factory WorkoutSessionModel.fromJson(Map<String, dynamic> json) {
    final dynamic rawCreatedAt = json['created_at'];
    DateTime parsedCreatedAt;
    if (rawCreatedAt is DateTime) {
      parsedCreatedAt = rawCreatedAt.toLocal();
    } else if (rawCreatedAt is String && rawCreatedAt.isNotEmpty) {
      parsedCreatedAt = DateTime.tryParse(rawCreatedAt)?.toLocal() ?? DateTime.now();
    } else {
      parsedCreatedAt = DateTime.now();
    }

    final String? rawNotes = json['notes'] as String?;

    return WorkoutSessionModel(
      id: json['id']?.toString(),
      activityType: WorkoutActivityType.fromValue(json['activity_type']?.toString()),
      steps: (json['steps'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      calories: (json['calories'] as num?)?.toDouble() ?? 0.0,
      fallsDetected: (json['falls_detected'] as num?)?.toInt() ?? 0,
      notes: (rawNotes != null && rawNotes.trim().isEmpty) ? null : rawNotes,
      createdAt: parsedCreatedAt,
    );
  }

  /// Mapa completo incluyendo `id` cuando está presente.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (id != null && id!.isNotEmpty) 'id': id,
      'activity_type': activityType.label,
      'steps': steps,
      'distance_km': distanceKm,
      'duration_seconds': durationSeconds,
      'calories': calories,
      'falls_detected': fallsDetected,
      'notes': _normalizedNotes,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  /// Payload para operación INSERT en Supabase (omite `id` nulo para que Postgres genere UUID).
  Map<String, dynamic> toInsertJson() {
    return <String, dynamic>{
      if (id != null && id!.isNotEmpty) 'id': id,
      'activity_type': activityType.label,
      'steps': steps,
      'distance_km': distanceKm,
      'duration_seconds': durationSeconds,
      'calories': calories,
      'falls_detected': fallsDetected,
      'notes': _normalizedNotes,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  /// Payload para operación UPDATE en Supabase (tipo de actividad y nota).
  Map<String, dynamic> toUpdateJson() {
    return <String, dynamic>{
      'activity_type': activityType.label,
      'notes': _normalizedNotes,
    };
  }

  String? get _normalizedNotes {
    if (notes == null) return null;
    final String trimmed = notes!.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
