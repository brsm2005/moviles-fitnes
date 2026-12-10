import 'package:equatable/equatable.dart';

import 'location_point.dart';

/// Ruta GPS compuesta por una secuencia de [LocationPoint] y sus métricas derivadas.
class Route extends Equatable {
  static const double _caloriesPerKm = 60.0;

  final List<LocationPoint> points;
  final DateTime? startTime;
  final DateTime? endTime;

  const Route({
    this.points = const [],
    this.startTime,
    this.endTime,
  });

  /// Distancia total recorrida en metros usando la fórmula de Haversine.
  double get totalDistance {
    if (points.length < 2) return 0.0;
    double distance = 0.0;
    for (int i = 0; i < points.length - 1; i++) {
      distance += points[i].distanceTo(points[i + 1]);
    }
    return distance;
  }

  /// Distancia total recorrida en kilómetros.
  double get distanceKm => totalDistance / 1000.0;

  /// Duración total de la ruta.
  Duration get duration {
    DateTime? effectiveStart = startTime;
    DateTime? effectiveEnd = endTime;

    if (effectiveStart == null && points.length >= 2) {
      effectiveStart = points.first.timestamp;
    }
    if (effectiveEnd == null && points.isNotEmpty) {
      effectiveEnd = points.last.timestamp;
    }

    if (effectiveStart == null || effectiveEnd == null) {
      return Duration.zero;
    }

    final diff = effectiveEnd.difference(effectiveStart);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Velocidad promedio en km/h.
  double get averageSpeed {
    final int durationMs = duration.inMilliseconds;
    if (durationMs <= 0) return 0.0;
    final double hours = durationMs / 3600000.0;
    return distanceKm / hours;
  }

  /// Calorías estimadas quemadas durante la ruta (~60 kcal por kilómetro).
  double get estimatedCalories => distanceKm * _caloriesPerKm;

  /// Devuelve una nueva instancia de [Route] añadiendo [point] al recorrido.
  Route addPoint(LocationPoint point) {
    return Route(
      points: [...points, point],
      startTime: startTime ?? point.timestamp,
      endTime: endTime,
    );
  }

  Route copyWith({
    List<LocationPoint>? points,
    DateTime? startTime,
    DateTime? endTime,
  }) {
    return Route(
      points: points ?? this.points,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
    );
  }

  @override
  List<Object?> get props => [points, startTime, endTime];
}
