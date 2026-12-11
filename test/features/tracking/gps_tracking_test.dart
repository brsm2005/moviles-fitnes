import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart' hide Route;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:fitness_tracker/features/tracking/data/datasources/gps_datasource.dart';
import 'package:fitness_tracker/features/tracking/domain/entities/location_point.dart';
import 'package:fitness_tracker/features/tracking/presentation/widgets/route_map_widget.dart';

class _FakeGeolocatorPlatform extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  bool serviceEnabled;
  LocationPermission permission;
  LocationPermission permissionAfterRequest;
  Position currentPosition;
  StreamController<Position> positionController;

  bool requestPermissionCalled = false;
  LocationSettings? lastCurrentPositionSettings;
  LocationSettings? lastStreamSettings;

  _FakeGeolocatorPlatform({
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
    this.permissionAfterRequest = LocationPermission.whileInUse,
    Position? currentPosition,
    StreamController<Position>? positionController,
  })  : currentPosition = currentPosition ?? _buildPosition(0.0, 0.0),
        positionController =
            positionController ?? StreamController<Position>.broadcast();

  static Position _buildPosition(
    double lat,
    double lon, {
    double altitude = 2850.0,
    double speed = 2.5,
    double accuracy = 4.2,
    DateTime? timestamp,
  }) {
    return Position(
      latitude: lat,
      longitude: lon,
      timestamp: timestamp ?? DateTime(2026, 1, 1, 8, 0, 0),
      accuracy: accuracy,
      altitude: altitude,
      altitudeAccuracy: 1.0,
      heading: 0.0,
      headingAccuracy: 1.0,
      speed: speed,
      speedAccuracy: 0.5,
    );
  }

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestPermissionCalled = true;
    permission = permissionAfterRequest;
    return permissionAfterRequest;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    lastCurrentPositionSettings = locationSettings;
    return currentPosition;
  }

  @override
  Stream<Position> getPositionStream({
    LocationSettings? locationSettings,
  }) {
    lastStreamSettings = locationSettings;
    return positionController.stream;
  }
}

void main() {
  late GeolocatorPlatform originalPlatform;

  setUp(() {
    originalPlatform = GeolocatorPlatform.instance;
  });

  tearDown(() {
    GeolocatorPlatform.instance = originalPlatform;
  });

  group('GpsDataSourceImpl', () {
    test('uses LocationAccuracy.high and distanceFilter: 2 by default', () {
      const dataSource = GpsDataSourceImpl();
      expect(dataSource.locationSettings.accuracy, LocationAccuracy.high);
      expect(dataSource.locationSettings.distanceFilter, 2);
    });

    test('requests permission when denied and maps Position to LocationPoint',
        () async {
      final timestamp = DateTime(2026, 1, 1, 8, 15, 0);
      final fake = _FakeGeolocatorPlatform(
        serviceEnabled: true,
        permission: LocationPermission.denied,
        permissionAfterRequest: LocationPermission.whileInUse,
        currentPosition: _FakeGeolocatorPlatform._buildPosition(
          -0.1807,
          -78.4678,
          altitude: 2850.5,
          speed: 3.2,
          accuracy: 5.0,
          timestamp: timestamp,
        ),
      );
      GeolocatorPlatform.instance = fake;

      const dataSource = GpsDataSourceImpl();
      final LocationPoint point = await dataSource.getCurrentPosition();

      expect(fake.requestPermissionCalled, isTrue);
      expect(fake.lastCurrentPositionSettings?.accuracy, LocationAccuracy.high);
      expect(fake.lastCurrentPositionSettings?.distanceFilter, 2);
      expect(point.latitude, -0.1807);
      expect(point.longitude, -78.4678);
      expect(point.altitude, 2850.5);
      expect(point.speed, 3.2);
      expect(point.accuracy, 5.0);
      expect(point.timestamp, timestamp);
    });

    test('clamps negative speed and accuracy to 0.0 when mapping Position', () {
      final position = _FakeGeolocatorPlatform._buildPosition(
        1.0,
        2.0,
        speed: -1.0,
        accuracy: -2.0,
      );

      final point = GpsDataSourceImpl.mapPositionToLocationPoint(position);
      expect(point.speed, 0.0);
      expect(point.accuracy, 0.0);
    });

    test('throws GpsServiceDisabledException when GPS service is disabled',
        () async {
      final fake = _FakeGeolocatorPlatform(serviceEnabled: false);
      GeolocatorPlatform.instance = fake;

      const dataSource = GpsDataSourceImpl();
      expect(
        () => dataSource.getCurrentPosition(),
        throwsA(isA<GpsServiceDisabledException>()),
      );
    });

    test('throws GpsPermissionDeniedException when permission is deniedForever',
        () async {
      final fake = _FakeGeolocatorPlatform(
        serviceEnabled: true,
        permission: LocationPermission.deniedForever,
      );
      GeolocatorPlatform.instance = fake;

      const dataSource = GpsDataSourceImpl();
      expect(
        () => dataSource.getCurrentPosition(),
        throwsA(
          isA<GpsPermissionDeniedException>()
              .having((e) => e.isPermanentlyDenied, 'isPermanentlyDenied', true),
        ),
      );
    });

    test(
        'getPositionStream configures LocationAccuracy.high, distanceFilter: 2 and maps stream',
        () async {
      final controller = StreamController<Position>.broadcast();
      final fake = _FakeGeolocatorPlatform(
        serviceEnabled: true,
        permission: LocationPermission.always,
        positionController: controller,
      );
      GeolocatorPlatform.instance = fake;

      const dataSource = GpsDataSourceImpl();
      final emitted = <LocationPoint>[];
      final sub = dataSource.getPositionStream().listen(emitted.add);

      // Permitir que ensureLocationReady() complete antes de emitir posiciones.
      await Future<void>.delayed(Duration.zero);

      final t1 = DateTime(2026, 1, 1, 8, 0, 0);
      final t2 = DateTime(2026, 1, 1, 8, 0, 5);
      controller.add(
        _FakeGeolocatorPlatform._buildPosition(0.0, 0.0, timestamp: t1),
      );
      controller.add(
        _FakeGeolocatorPlatform._buildPosition(0.0, 0.001, timestamp: t2),
      );

      await Future<void>.delayed(Duration.zero);

      expect(fake.lastStreamSettings?.accuracy, LocationAccuracy.high);
      expect(fake.lastStreamSettings?.distanceFilter, 2);
      expect(emitted.length, 2);
      expect(emitted.first.latitude, 0.0);
      expect(emitted.last.longitude, 0.001);

      await sub.cancel();
      await controller.close();
    });
  });

  group('RoutePainter', () {
    test('projects points with north up and east right within canvas bounds',
        () {
      final t = DateTime(2026, 1, 1, 8, 0, 0);
      final points = [
        LocationPoint(latitude: 0.0, longitude: 0.0, timestamp: t),
        LocationPoint(latitude: 0.01, longitude: 0.01, timestamp: t),
      ];

      final offsets = RoutePainter.projectPoints(
        points,
        const Size(300, 200),
        padding: 20,
      );

      expect(offsets.length, 2);
      // El segundo punto está al noreste: mayor X y menor Y (arriba).
      expect(offsets[1].dx, greaterThan(offsets[0].dx));
      expect(offsets[1].dy, lessThan(offsets[0].dy));
      // Todos los puntos respetan el margen de padding.
      for (final offset in offsets) {
        expect(offset.dx, inInclusiveRange(20.0, 280.0));
        expect(offset.dy, inInclusiveRange(20.0, 180.0));
      }
    });

    test('shouldRepaint returns true when points change and false otherwise',
        () {
      final t = DateTime(2026, 1, 1, 8, 0, 0);
      final p1 = LocationPoint(latitude: 0.0, longitude: 0.0, timestamp: t);
      final p2 = LocationPoint(latitude: 0.0, longitude: 0.01, timestamp: t);

      final painterA = RoutePainter(points: [p1]);
      final painterSame = RoutePainter(points: [p1]);
      final painterUpdated = RoutePainter(points: [p1, p2]);

      expect(painterSame.shouldRepaint(painterA), isFalse);
      expect(painterUpdated.shouldRepaint(painterA), isTrue);
    });
  });

  group('RouteMapWidget', () {
    testWidgets(
        'renders CustomPaint with RoutePainter (green start, red end) and all metrics',
        (WidgetTester tester) async {
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);
      final t1 = DateTime(2026, 1, 1, 8, 30, 0);
      final t2 = DateTime(2026, 1, 1, 9, 0, 0);

      final route = Route(
        points: [
          LocationPoint(latitude: 0.0, longitude: 0.0, timestamp: t0),
          LocationPoint(latitude: 0.0, longitude: 0.045, timestamp: t1),
          LocationPoint(latitude: 0.0, longitude: 0.09, timestamp: t2),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RouteMapWidget(
                route: route,
                isTracking: true,
              ),
            ),
          ),
        ),
      );

      final customPaintFinder = find.byKey(const Key('route_map_custom_paint'));
      expect(customPaintFinder, findsOneWidget);

      final CustomPaint customPaint = tester.widget(customPaintFinder);
      final RoutePainter painter = customPaint.painter! as RoutePainter;
      expect(painter.points.length, 3);
      expect(painter.startPointColor, Colors.green);
      expect(painter.endPointColor, Colors.red);

      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Fin'), findsOneWidget);
      expect(find.text('En vivo'), findsOneWidget);

      expect(find.text('Distancia'), findsOneWidget);
      expect(find.text('10.01 km'), findsOneWidget);

      expect(find.text('Tiempo'), findsOneWidget);
      expect(find.text('01:00:00'), findsOneWidget);

      expect(find.text('Velocidad promedio'), findsOneWidget);
      expect(find.text('10.0 km/h'), findsOneWidget);

      expect(find.text('Calorías'), findsOneWidget);
      expect(find.text('600 kcal'), findsOneWidget);
    });

    testWidgets(
        'streams GPS positions in real time when using GpsDataSourceImpl',
        (WidgetTester tester) async {
      final controller = StreamController<Position>.broadcast();
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);
      final t1 = DateTime(2026, 1, 1, 8, 10, 0);

      final fake = _FakeGeolocatorPlatform(
        serviceEnabled: true,
        permission: LocationPermission.whileInUse,
        currentPosition: _FakeGeolocatorPlatform._buildPosition(
          0.0,
          0.0,
          timestamp: t0,
        ),
        positionController: controller,
      );
      GeolocatorPlatform.instance = fake;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RouteMapWidget(
                gpsDataSource: GpsDataSourceImpl(),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Iniciar recorrido'), findsOneWidget);

      await tester.tap(find.text('Iniciar recorrido'));
      await tester.pump();

      controller.add(
        _FakeGeolocatorPlatform._buildPosition(0.0, 0.009, timestamp: t1),
      );
      await tester.pump();

      final CustomPaint customPaint = tester.widget(
        find.byKey(const Key('route_map_custom_paint')),
      );
      final RoutePainter painter = customPaint.painter! as RoutePainter;
      expect(painter.points.length, 2);
      expect(painter.isRouteFinished, isFalse);
      expect(find.text('Actual'), findsOneWidget);
      expect(find.text('1.00 km'), findsOneWidget);
      expect(find.text('60 kcal'), findsOneWidget);

      await tester.tap(find.text('Finalizar recorrido'));
      await tester.pump();

      final CustomPaint finishedPaint = tester.widget(
        find.byKey(const Key('route_map_custom_paint')),
      );
      final RoutePainter finishedPainter = finishedPaint.painter! as RoutePainter;
      expect(finishedPainter.isRouteFinished, isTrue);
      expect(find.text('Finalizado'), findsOneWidget);

      await controller.close();
    });

    testWidgets(
      'reemplaza el punto inicial cacheado cuando hay un salto GPS anómalo (ej. California -> Quito)',
      (WidgetTester tester) async {
        final controller = StreamController<Position>.broadcast();
        final t0 = DateTime(2026, 1, 1, 8, 0, 0);
        final t1 = DateTime(2026, 1, 1, 8, 0, 2);
        final t2 = DateTime(2026, 1, 1, 8, 2, 2);

        // Posición inicial por defecto del emulador (Mountain View, CA).
        final fake = _FakeGeolocatorPlatform(
          serviceEnabled: true,
          permission: LocationPermission.whileInUse,
          currentPosition: _FakeGeolocatorPlatform._buildPosition(
            37.4219983,
            -122.084,
            timestamp: t0,
          ),
          positionController: controller,
        );
        GeolocatorPlatform.instance = fake;

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RouteMapWidget(
                  gpsDataSource: GpsDataSourceImpl(),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();

        // Salto brusco a Quito, Ecuador (~6,121 km): debe reemplazar el punto inicial.
        controller.add(
          _FakeGeolocatorPlatform._buildPosition(
            -0.26779,
            -78.5396,
            timestamp: t1,
          ),
        );
        await tester.pump();

        // Segundo punto real en Quito (~322 m en 2 min -> ~9.7 km/h).
        controller.add(
          _FakeGeolocatorPlatform._buildPosition(
            -0.265518,
            -78.5414,
            timestamp: t2,
          ),
        );
        await tester.pump();

        final CustomPaint customPaint = tester.widget(
          find.byKey(const Key('route_map_custom_paint')),
        );
        final RoutePainter painter = customPaint.painter! as RoutePainter;
        expect(painter.points.length, 2);
        expect(painter.points.first.latitude, closeTo(-0.26779, 1e-5));
        expect(find.text('0.32 km'), findsOneWidget);

        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await controller.close();
      },
    );

    testWidgets(
      'filtra deriva GPS en reposo en teléfono real y muestra la capa de mapa OpenStreetMap',
      (WidgetTester tester) async {
        final controller = StreamController<Position>.broadcast();
        final t0 = DateTime(2026, 1, 1, 8, 0, 0);

        final fake = _FakeGeolocatorPlatform(
          serviceEnabled: true,
          permission: LocationPermission.whileInUse,
          currentPosition: _FakeGeolocatorPlatform._buildPosition(
            -0.26779,
            -78.5396,
            accuracy: 14.0,
            speed: 0.0,
            timestamp: t0,
          ),
          positionController: controller,
        );
        GeolocatorPlatform.instance = fake;

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RouteMapWidget(
                  gpsDataSource: GpsDataSourceImpl(),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();

        // Muestra la capa de tiles reales de OpenStreetMap con atribución.
        expect(find.byKey(const Key('osm_map_tile_layer')), findsOneWidget);
        expect(find.text('© OpenStreetMap'), findsOneWidget);

        // Simular ruido/deriva GPS estando quieto (~3 a 9 m con accuracy 15-35 m y speed ~0).
        controller.add(
          _FakeGeolocatorPlatform._buildPosition(
            -0.26774,
            -78.53955,
            accuracy: 16.0,
            speed: 0.1,
            timestamp: t0.add(const Duration(seconds: 2)),
          ),
        );
        controller.add(
          _FakeGeolocatorPlatform._buildPosition(
            -0.26783,
            -78.53965,
            accuracy: 18.0,
            speed: 0.0,
            timestamp: t0.add(const Duration(seconds: 4)),
          ),
        );
        controller.add(
          _FakeGeolocatorPlatform._buildPosition(
            -0.26760,
            -78.53940,
            accuracy: 38.0, // precisión muy pobre (> 30 m)
            speed: 0.0,
            timestamp: t0.add(const Duration(seconds: 6)),
          ),
        );
        await tester.pump();

        final CustomPaint customPaint = tester.widget(
          find.byKey(const Key('route_map_custom_paint')),
        );
        final RoutePainter painter = customPaint.painter! as RoutePainter;
        expect(painter.points.length, 1);
        expect(find.text('0.00 km'), findsOneWidget);

        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await controller.close();
      },
    );
  });
}
