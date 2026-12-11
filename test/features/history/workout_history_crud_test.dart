import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:fitness_tracker/core/services/tts_service.dart';
import 'package:fitness_tracker/features/auth/domain/entities/auth_result.dart';
import 'package:fitness_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:fitness_tracker/features/auth/domain/usecases/authenticate_user.dart';
import 'package:fitness_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:fitness_tracker/features/history/data/datasources/workout_history_datasource.dart';
import 'package:fitness_tracker/features/history/data/models/workout_session_model.dart';
import 'package:fitness_tracker/features/history/data/repositories/workout_history_repository_impl.dart';
import 'package:fitness_tracker/features/history/domain/entities/workout_session.dart';
import 'package:fitness_tracker/features/history/presentation/bloc/history_bloc.dart';
import 'package:fitness_tracker/features/history/presentation/bloc/history_event.dart';
import 'package:fitness_tracker/features/history/presentation/bloc/history_state.dart';
import 'package:fitness_tracker/features/history/presentation/pages/history_page.dart';
import 'package:fitness_tracker/features/home/presentation/pages/home_page.dart';
import 'package:fitness_tracker/features/steps/data/datasources/accelerometer_datasource.dart';
import 'package:fitness_tracker/features/steps/data/repositories/sensor_repository_impl.dart';
import 'package:fitness_tracker/features/steps/presentation/bloc/activity_bloc.dart';
import 'package:fitness_tracker/features/tracking/data/datasources/gps_datasource.dart';
import 'package:fitness_tracker/features/tracking/domain/entities/location_point.dart';

class _InMemoryWorkoutHistoryDataSource implements WorkoutHistoryDataSource {
  final List<WorkoutSessionModel> _store;
  int _nextId = 1;
  String? errorToThrow;

  _InMemoryWorkoutHistoryDataSource([List<WorkoutSessionModel>? initial])
      : _store = List<WorkoutSessionModel>.from(initial ?? const []);

  @override
  Future<WorkoutSessionModel> createSession(WorkoutSessionModel session) async {
    if (errorToThrow != null) {
      throw WorkoutHistoryException(errorToThrow!);
    }
    final created = WorkoutSessionModel(
      id: session.id ?? 'session-${_nextId++}',
      activityType: session.activityType,
      steps: session.steps,
      distanceKm: session.distanceKm,
      durationSeconds: session.durationSeconds,
      calories: session.calories,
      fallsDetected: session.fallsDetected,
      notes: session.notes,
      createdAt: session.createdAt,
    );
    _store.add(created);
    return created;
  }

  @override
  Future<List<WorkoutSessionModel>> getSessions() async {
    if (errorToThrow != null) {
      throw WorkoutHistoryException(errorToThrow!);
    }
    final sorted = List<WorkoutSessionModel>.from(_store)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sorted;
  }

  @override
  Future<WorkoutSessionModel> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  }) async {
    if (errorToThrow != null) {
      throw WorkoutHistoryException(errorToThrow!);
    }
    final index = _store.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw const WorkoutHistoryException('Sesión no encontrada');
    }
    final current = _store[index];
    final updated = WorkoutSessionModel(
      id: current.id,
      activityType: activityType,
      steps: current.steps,
      distanceKm: current.distanceKm,
      durationSeconds: current.durationSeconds,
      calories: current.calories,
      fallsDetected: current.fallsDetected,
      notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      createdAt: current.createdAt,
    );
    _store[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteSession(String id) async {
    if (errorToThrow != null) {
      throw WorkoutHistoryException(errorToThrow!);
    }
    _store.removeWhere((item) => item.id == id);
  }
}

class _FakeGpsDataSource implements GpsDataSource {
  final LocationPoint initialPoint;
  final StreamController<LocationPoint> controller =
      StreamController<LocationPoint>.broadcast();

  _FakeGpsDataSource({required this.initialPoint});

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<void> ensureLocationReady() async {}

  @override
  Future<LocationPoint> getCurrentPosition() async => initialPoint;

  @override
  Stream<LocationPoint> getPositionStream() => controller.stream;

  Future<void> dispose() => controller.close();
}

class _SilentTtsService extends TtsService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool interrupt = false}) async {}

  @override
  Future<void> stop() async {}
}

class _StubAuthRepository implements AuthRepository {
  @override
  Future<bool> canAuthenticate() async => true;

  @override
  Future<AuthResult> authenticate() async =>
      const AuthResult(success: true, message: 'OK');
}

void main() {
  group('WorkoutSession & WorkoutSessionModel', () {
    test('serializa y deserializa todos los campos requeridos con Supabase', () {
      final createdAt = DateTime.utc(2026, 6, 15, 14, 30, 0);
      final json = <String, dynamic>{
        'id': 'uuid-123',
        'activity_type': 'Mixta',
        'steps': 4200,
        'distance_km': 3.45,
        'duration_seconds': 1850,
        'calories': 230.5,
        'falls_detected': 1,
        'notes': 'Buen ritmo en la subida',
        'created_at': createdAt.toIso8601String(),
      };

      final model = WorkoutSessionModel.fromJson(json);

      expect(model.id, 'uuid-123');
      expect(model.activityType, WorkoutActivityType.mixed);
      expect(model.activityType.label, 'Mixta');
      expect(model.steps, 4200);
      expect(model.distanceKm, closeTo(3.45, 1e-6));
      expect(model.durationSeconds, 1850);
      expect(model.calories, closeTo(230.5, 1e-6));
      expect(model.fallsDetected, 1);
      expect(model.notes, 'Buen ritmo en la subida');
      expect(model.createdAt.toUtc(), createdAt);
      expect(model.formattedDuration, '30:50');

      final serialized = model.toJson();
      expect(serialized['id'], 'uuid-123');
      expect(serialized['activity_type'], 'Mixta');
      expect(serialized['steps'], 4200);
      expect(serialized['distance_km'], 3.45);
      expect(serialized['duration_seconds'], 1850);
      expect(serialized['calories'], 230.5);
      expect(serialized['falls_detected'], 1);
      expect(serialized['notes'], 'Buen ritmo en la subida');

      final updatePayload = model.toUpdateJson();
      expect(updatePayload, <String, dynamic>{
        'activity_type': 'Mixta',
        'notes': 'Buen ritmo en la subida',
      });
    });

    test('reconoce los tres tipos de actividad (Caminata, Carrera, Mixta)', () {
      expect(
        WorkoutActivityType.fromValue('Caminata'),
        WorkoutActivityType.walking,
      );
      expect(
        WorkoutActivityType.fromValue('Carrera'),
        WorkoutActivityType.running,
      );
      expect(
        WorkoutActivityType.fromValue('Mixta'),
        WorkoutActivityType.mixed,
      );
    });
  });

  group('WorkoutHistoryDataSourceImpl - validaciones', () {
    test('usa la tabla workout_sessions y valida IDs vacíos', () async {
      expect(WorkoutHistoryDataSourceImpl.tableName, 'workout_sessions');

      const dataSource = WorkoutHistoryDataSourceImpl();

      await expectLater(
        () => dataSource.updateSession(
          id: '',
          activityType: WorkoutActivityType.running,
        ),
        throwsA(isA<WorkoutHistoryException>()),
      );

      await expectLater(
        () => dataSource.deleteSession('   '),
        throwsA(isA<WorkoutHistoryException>()),
      );

      await expectLater(
        () => dataSource.getSessions(),
        throwsA(isA<WorkoutHistoryException>()),
      );
    });
  });

  group('HistoryBloc - CRUD completo', () {
    test('ejecuta Create, Read (orden descendente), Update y Delete', () async {
      final tOlder = DateTime(2026, 6, 10, 7, 30);
      final tNewer = DateTime(2026, 6, 12, 18, 0);
      final dataSource = _InMemoryWorkoutHistoryDataSource([
        WorkoutSessionModel(
          id: 's1',
          activityType: WorkoutActivityType.walking,
          steps: 1500,
          distanceKm: 1.2,
          durationSeconds: 900,
          calories: 72.0,
          fallsDetected: 0,
          createdAt: tOlder,
        ),
        WorkoutSessionModel(
          id: 's2',
          activityType: WorkoutActivityType.running,
          steps: 5200,
          distanceKm: 4.8,
          durationSeconds: 1620,
          calories: 288.0,
          fallsDetected: 0,
          notes: 'Intervalos',
          createdAt: tNewer,
        ),
      ]);

      final bloc = HistoryBloc(
        repository: WorkoutHistoryRepositoryImpl(dataSource: dataSource),
      );

      // READ ordenado descendente por createdAt.
      bloc.add(const LoadWorkoutHistory());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.status, HistoryStatus.loaded);
      expect(bloc.state.sessions.map((s) => s.id).toList(), ['s2', 's1']);

      // CREATE nueva sesión más reciente.
      final newest = WorkoutSession(
        activityType: WorkoutActivityType.mixed,
        steps: 3100,
        distanceKm: 2.5,
        durationSeconds: 1200,
        calories: 150.0,
        fallsDetected: 1,
        createdAt: DateTime(2026, 6, 14, 9, 0),
      );
      bloc.add(CreateWorkoutSession(newest));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.sessions.length, 3);
      expect(bloc.state.sessions.first.activityType, WorkoutActivityType.mixed);
      expect(bloc.state.sessions.first.fallsDetected, 1);

      final createdId = bloc.state.sessions.first.id!;

      // UPDATE tipo de actividad y nota.
      bloc.add(
        UpdateWorkoutSession(
          id: createdId,
          activityType: WorkoutActivityType.running,
          notes: 'Sesión editada con nota',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.sessions.first.activityType, WorkoutActivityType.running);
      expect(bloc.state.sessions.first.notes, 'Sesión editada con nota');

      // DELETE sesión.
      bloc.add(DeleteWorkoutSession(createdId));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.sessions.length, 2);
      expect(bloc.state.sessions.any((s) => s.id == createdId), isFalse);

      await bloc.close();
    });

    test('emite estado de error cuando falla la consulta', () async {
      final dataSource = _InMemoryWorkoutHistoryDataSource()
        ..errorToThrow = 'Sin conexión con Supabase';
      final bloc = HistoryBloc(
        repository: WorkoutHistoryRepositoryImpl(dataSource: dataSource),
      );

      bloc.add(const LoadWorkoutHistory());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.status, HistoryStatus.error);
      expect(bloc.state.errorMessage, 'Sin conexión con Supabase');

      await bloc.close();
    });
  });

  group('HistoryPage - tarjetas, diálogo de edición y eliminación', () {
    testWidgets(
      'muestra sesiones en tarjetas limpias, permite editar desde diálogo y eliminar con confirmación',
      (WidgetTester tester) async {
        final dataSource = _InMemoryWorkoutHistoryDataSource([
          WorkoutSessionModel(
            id: 'h1',
            activityType: WorkoutActivityType.walking,
            steps: 2400,
            distanceKm: 1.85,
            durationSeconds: 1140,
            calories: 111.0,
            fallsDetected: 0,
            notes: 'Paseo por el parque',
            createdAt: DateTime(2026, 6, 12, 8, 15),
          ),
          WorkoutSessionModel(
            id: 'h2',
            activityType: WorkoutActivityType.mixed,
            steps: 6100,
            distanceKm: 5.10,
            durationSeconds: 2400,
            calories: 306.0,
            fallsDetected: 1,
            createdAt: DateTime(2026, 6, 13, 17, 45),
          ),
        ]);

        final bloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(dataSource: dataSource),
        );
        addTearDown(bloc.close);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<HistoryBloc>.value(
              value: bloc,
              child: const Scaffold(body: HistoryPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verifica las tarjetas y métricas renderizadas.
        expect(find.text('Mixta'), findsOneWidget);
        expect(find.text('Caminata'), findsOneWidget);
        expect(find.text('6100'), findsOneWidget);
        expect(find.text('5.10 km'), findsOneWidget);
        expect(find.text('1 caída detectada'), findsOneWidget);
        expect(find.text('Paseo por el parque'), findsOneWidget);

        // EDITAR sesión h1 desde el diálogo: cambiar tipo a Carrera y actualizar nota.
        await tester.tap(find.byKey(const Key('edit_session_button_h1')));
        await tester.pumpAndSettle();

        expect(find.text('Editar sesión'), findsOneWidget);
        await tester.tap(find.byKey(const Key('activity_type_chip_running')));
        await tester.enterText(
          find.byKey(const Key('edit_session_notes_field')),
          'Carrera intensa en pista',
        );
        await tester.tap(find.byKey(const Key('save_session_edit_button')));
        await tester.pumpAndSettle();

        expect(find.text('Carrera'), findsOneWidget);
        expect(find.text('Carrera intensa en pista'), findsOneWidget);

        // ELIMINAR sesión h2 mediante botón con diálogo de confirmación.
        await tester.tap(find.byKey(const Key('delete_session_button_h2')));
        await tester.pumpAndSettle();

        expect(find.text('Eliminar sesión'), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm_delete_session_button')));
        await tester.pumpAndSettle();

        expect(find.text('Mixta'), findsNothing);
        expect(bloc.state.sessions.length, 1);

        // SWIPE-TO-DELETE de la sesión restante h1 con confirmación.
        await tester.drag(
          find.byKey(const Key('workout_session_dismissible_h1')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        expect(find.text('Eliminar sesión'), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm_delete_session_button')));
        await tester.pumpAndSettle();

        expect(bloc.state.sessions, isEmpty);
        expect(find.text('Aún no tienes sesiones guardadas'), findsOneWidget);
      },
    );
  });

  group('HomePage - Guardado automático y reintento sin conexión', () {
    testWidgets(
      'guarda automáticamente la sesión al presionar "Finalizar recorrido" sin botón manual',
      (WidgetTester tester) async {
        final accelController = StreamController<AccelerometerEvent>.broadcast();
        final accelDataSource = AccelerometerDataSourceImpl(
          accelerometerStreamFactory: () => accelController.stream,
        );
        final activityBloc = ActivityBloc(
          sensorRepository: SensorRepositoryImpl(
            accelerometerDataSource: accelDataSource,
          ),
          ttsService: _SilentTtsService(),
        );
        final historyDataSource = _InMemoryWorkoutHistoryDataSource();
        final historyBloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(dataSource: historyDataSource),
        );
        final authBloc = AuthBloc(
          authenticateUser: AuthenticateUser(_StubAuthRepository()),
        );
        final t0 = DateTime.now();
        final gpsDataSource = _FakeGpsDataSource(
          initialPoint: LocationPoint(
            latitude: 0.0,
            longitude: 0.0,
            timestamp: t0,
          ),
        );

        addTearDown(() {
          unawaited(activityBloc.close());
          unawaited(historyBloc.close());
          unawaited(authBloc.close());
          unawaited(accelController.close());
          unawaited(gpsDataSource.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Al inicio no hay nada pendiente por guardar -> el botón está deshabilitado.
        final initialBtn = tester.widget<FilledButton>(
          find.byKey(const Key('finish_and_save_session_button')),
        );
        expect(initialBtn.onPressed, isNull);

        // Iniciar GPS y registrar un segundo punto (~1.11 km al este en 5 min).
        await tester.ensureVisible(find.text('Iniciar recorrido'));
        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();
        gpsDataSource.controller.add(
          LocationPoint(
            latitude: 0.0,
            longitude: 0.01,
            timestamp: DateTime.now().add(const Duration(minutes: 5)),
          ),
        );
        await tester.pump();

        // Simular caminata + carrera para clasificar como Mixta.
        var t = t0;
        for (int i = 0; i < 15; i++) {
          t = t.add(const Duration(milliseconds: 200));
          accelController.add(AccelerometerEvent(0.0, 12.0, 0.0, t));
        }
        for (int i = 0; i < 15; i++) {
          t = t.add(const Duration(milliseconds: 200));
          accelController.add(AccelerometerEvent(0.0, 16.0, 0.0, t));
        }
        await tester.pump(const Duration(milliseconds: 50));

        // Al finalizar el recorrido, la sesión se guarda automáticamente.
        await tester.ensureVisible(find.text('Finalizar recorrido'));
        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(historyBloc.state.sessions.length, 1);
        final saved = historyBloc.state.sessions.first;
        expect(saved.activityType, WorkoutActivityType.mixed);
        expect(saved.distanceKm, greaterThan(1.0));
        expect(saved.durationSeconds, greaterThanOrEqualTo(295));
        expect(saved.calories, greaterThan(50.0));
        // Una vez guardada automáticamente, el botón sigue deshabilitado ("Sesión guardada").
        final savedBtn = tester.widget<FilledButton>(
          find.byKey(const Key('finish_and_save_session_button')),
        );
        expect(savedBtn.onPressed, isNull);
        expect(find.text('Sesión guardada'), findsOneWidget);

        // Cambiar a la pestaña Historial BaaS y verificar la tarjeta guardada.
        await tester.tap(find.text('Historial BaaS'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Historial BaaS'), findsWidgets);
        expect(find.text('Mixta'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra botón "Reintentar guardar sesión" si falla el guardado automático sin conexión',
      (WidgetTester tester) async {
        final accelController = StreamController<AccelerometerEvent>.broadcast();
        final accelDataSource = AccelerometerDataSourceImpl(
          accelerometerStreamFactory: () => accelController.stream,
        );
        final activityBloc = ActivityBloc(
          sensorRepository: SensorRepositoryImpl(
            accelerometerDataSource: accelDataSource,
          ),
          ttsService: _SilentTtsService(),
        );
        final historyDataSource = _InMemoryWorkoutHistoryDataSource()
          ..errorToThrow = 'Sin conexión a internet';
        final historyBloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(dataSource: historyDataSource),
        );
        final authBloc = AuthBloc(
          authenticateUser: AuthenticateUser(_StubAuthRepository()),
        );
        final t0 = DateTime.now();
        final gpsDataSource = _FakeGpsDataSource(
          initialPoint: LocationPoint(
            latitude: 0.0,
            longitude: 0.0,
            timestamp: t0,
          ),
        );

        addTearDown(() {
          unawaited(activityBloc.close());
          unawaited(historyBloc.close());
          unawaited(authBloc.close());
          unawaited(accelController.close());
          unawaited(gpsDataSource.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Iniciar recorrido'));
        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();
        gpsDataSource.controller.add(
          LocationPoint(
            latitude: 0.0,
            longitude: 0.01,
            timestamp: DateTime.now().add(const Duration(minutes: 5)),
          ),
        );
        await tester.pump();

        // Finalizar recorrido sin conexión -> falla el guardado y aparece el botón de reintentar.
        await tester.ensureVisible(find.text('Finalizar recorrido'));
        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(historyBloc.state.sessions, isEmpty);
        final retryButtonFinder =
            find.byKey(const Key('finish_and_save_session_button'));
        expect(retryButtonFinder, findsOneWidget);
        expect(find.text('Reintentar guardar sesión'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(retryButtonFinder).onPressed,
          isNotNull,
        );

        // Recuperar conexión y pulsar "Reintentar guardar sesión".
        historyDataSource.errorToThrow = null;
        await tester.ensureVisible(retryButtonFinder);
        await tester.tap(retryButtonFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(historyBloc.state.sessions.length, 1);
        expect(
          tester.widget<FilledButton>(retryButtonFinder).onPressed,
          isNull,
        );
        expect(find.text('Sesión guardada'), findsOneWidget);
      },
    );
  });
}
