import 'dart:math';

import 'package:equatable/equatable.dart';

export 'route.dart';

/// Punto de ubicación GPS con cálculo de distancia mediante la fórmula de Haversine.
class LocationPoint extends Equatable {
  static const double _earthRadiusMeters = 6371000.0;

  final double latitude;
  final double longitude;
  final double altitude;
  final double speed;
  final double accuracy;
  final DateTime timestamp;

  const LocationPoint({
    required this.latitude,
    required this.longitude,
    this.altitude = 0.0,
    this.speed = 0.0,
    this.accuracy = 0.0,
    required this.timestamp,
  });

  /// Calcula la distancia en metros hasta [other] usando la fórmula de Haversine.
  double distanceTo(LocationPoint other) {
    final double dLat = _toRadians(other.latitude - latitude);
    final double dLon = _toRadians(other.longitude - longitude);

    final double lat1Rad = _toRadians(latitude);
    final double lat2Rad = _toRadians(other.latitude);

    final double a = (sin(dLat / 2) * sin(dLat / 2) +
            cos(lat1Rad) * cos(lat2Rad) * sin(dLon / 2) * sin(dLon / 2))
        .clamp(0.0, 1.0);
    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return _earthRadiusMeters * c;
  }

  static double _toRadians(double degrees) => degrees * pi / 180.0;

  LocationPoint copyWith({
    double? latitude,
    double? longitude,
    double? altitude,
    double? speed,
    double? accuracy,
    DateTime? timestamp,
  }) {
    return LocationPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      speed: speed ?? this.speed,
      accuracy: accuracy ?? this.accuracy,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  List<Object?> get props => [
        latitude,
        longitude,
        altitude,
        speed,
        accuracy,
        timestamp,
      ];
}
