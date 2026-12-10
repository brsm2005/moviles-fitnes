import 'package:fitness_tracker/features/auth/domain/entities/auth_result.dart';
import 'package:fitness_tracker/features/steps/domain/entities/step_data.dart';
import 'package:fitness_tracker/features/tracking/domain/entities/location_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthResult', () {
    test('supports value equality and copyWith', () {
      const a = AuthResult(success: true, message: 'OK');
      const b = AuthResult(success: true, message: 'OK');
      final c = a.copyWith(success: false, message: 'Error');

      expect(a, equals(b));
      expect(c.success, isFalse);
      expect(c.message, 'Error');
    });
  });

  group('StepData', () {
    test('exposes all ActivityType enum values', () {
      expect(
        ActivityType.values,
        containsAll([
          ActivityType.stationary,
          ActivityType.walking,
          ActivityType.running,
          ActivityType.fall,
        ]),
      );
    });

    test('calculates estimatedCalories automatically and allows override', () {
      const autoCal = StepData(
        stepCount: 1000,
        activityType: ActivityType.walking,
        magnitude: 11.4,
      );
      expect(autoCal.estimatedCalories, closeTo(40.0, 0.001));

      const customCal = StepData(
        stepCount: 1000,
        activityType: ActivityType.running,
        magnitude: 16.2,
        estimatedCalories: 75.0,
      );
      expect(customCal.estimatedCalories, closeTo(75.0, 0.001));
    });
  });

  group('LocationPoint & Route', () {
    test('Haversine distanceTo returns 0 for identical coordinates', () {
      final now = DateTime(2026, 1, 1, 8, 0, 0);
      final p = LocationPoint(latitude: -0.1807, longitude: -78.4678, timestamp: now);
      expect(p.distanceTo(p), closeTo(0.0, 1e-6));
    });

    test('Haversine distanceTo matches known 1-degree equatorial arc', () {
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);
      final p1 = LocationPoint(latitude: 0.0, longitude: 0.0, timestamp: t0);
      final p2 = LocationPoint(latitude: 0.0, longitude: 1.0, timestamp: t0);

      // 1 grado en el ecuador ≈ 111,194.93 m
      expect(p1.distanceTo(p2), closeTo(111194.93, 1.0));
    });

    test('Route computes totalDistance, distanceKm, duration, averageSpeed, estimatedCalories', () {
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);
      final t1 = DateTime(2026, 1, 1, 8, 30, 0);
      final t2 = DateTime(2026, 1, 1, 9, 0, 0);

      final p0 = LocationPoint(latitude: 0.0, longitude: 0.0, timestamp: t0);
      final p1 = LocationPoint(latitude: 0.0, longitude: 0.045, timestamp: t1); // ~5.004 km
      final p2 = LocationPoint(latitude: 0.0, longitude: 0.09, timestamp: t2); // ~10.008 km total

      final route = Route(points: [p0, p1, p2]);

      expect(route.totalDistance, closeTo(10007.54, 1.0));
      expect(route.distanceKm, closeTo(10.00754, 0.001));
      expect(route.duration, const Duration(hours: 1));
      expect(route.averageSpeed, closeTo(10.00754, 0.001));
      expect(route.estimatedCalories, closeTo(600.45, 0.5));
    });

    test('Empty Route returns zero metrics safely', () {
      const emptyRoute = Route();
      expect(emptyRoute.totalDistance, 0.0);
      expect(emptyRoute.distanceKm, 0.0);
      expect(emptyRoute.duration, Duration.zero);
      expect(emptyRoute.averageSpeed, 0.0);
      expect(emptyRoute.estimatedCalories, 0.0);
    });
  });
}
