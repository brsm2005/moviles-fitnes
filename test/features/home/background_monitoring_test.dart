import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' hide ActivityType;
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_tracker/core/services/background_monitoring_service.dart';
import 'package:fitness_tracker/core/services/emergency_contact_service.dart';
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
import 'package:fitness_tracker/features/home/presentation/pages/home_page.dart';
import 'package:fitness_tracker/features/steps/data/datasources/accelerometer_datasource.dart';
import 'package:fitness_tracker/features/steps/data/repositories/sensor_repository_impl.dart';
import 'package:fitness_tracker/features/steps/domain/entities/step_data.dart';
import 'package:fitness_tracker/features/steps/presentation/bloc/activity_bloc.dart';
import 'package:fitness_tracker/features/tracking/data/datasources/gps_datasource.dart';
import 'package:fitness_tracker/features/tracking/domain/entities/location_point.dart';

class _SilentTtsService extends TtsService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> ensureMaxAlertVolume() async {}

  @override
  Future<void> restoreAlertVolume() async {}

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

class _FakeWorkoutHistoryDataSource implements WorkoutHistoryDataSource {
  final List<WorkoutSessionModel> store = <WorkoutSessionModel>[];

  @override
  Future<WorkoutSessionModel> createSession(WorkoutSessionModel session) async {
    final WorkoutSessionModel created = WorkoutSessionModel(
      id: 'session-${store.length + 1}',
      activityType: session.activityType,
      steps: session.steps,
      distanceKm: session.distanceKm,
      durationSeconds: session.durationSeconds,
      calories: session.calories,
      fallsDetected: session.fallsDetected,
      notes: session.notes,
      createdAt: session.createdAt,
    );
    store.add(created);
    return created;
  }

  @override
  Future<List<WorkoutSessionModel>> getSessions() async =>
      List<WorkoutSessionModel>.from(store);

  @override
  Future<WorkoutSessionModel> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  }) async =>
      store.first;

  @override
  Future<void> deleteSession(String id) async {}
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

class _RecordingBackgroundMonitoringService
    extends BackgroundMonitoringService {
  BackgroundMonitoringMode persistedMode;
  bool serviceRunning = false;
  bool lastIncludeLocation = false;
  String lastTitle = '';
  String lastBody = '';
  int startCalls = 0;
  int updateCalls = 0;
  int stopCalls = 0;
  int cancelFallNotificationCalls = 0;

  final List<({String title, String body})> activityNotifications =
      <({String title, String body})>[];
  final List<({String title, String body, bool urgent})> fallNotifications =
      <({String title, String body, bool urgent})>[];

  final StreamController<void> _ackController =
      StreamController<void>.broadcast();

  _RecordingBackgroundMonitoringService({
    this.persistedMode = BackgroundMonitoringMode.automatic,
  });

  void simulateFallAcknowledgeFromNotification() {
    _ackController.add(null);
  }

  @override
  Stream<void> get onFallAcknowledgedFromNotification => _ackController.stream;

  @override
  Future<BackgroundMonitoringMode> loadMode() async => persistedMode;

  @override
  Future<void> saveMode(BackgroundMonitoringMode mode) async {
    persistedMode = mode;
  }

  @override
  Future<BackgroundPermissionsResult> requestPermissions({
    required bool forAlwaysOn,
  }) async {
    return const BackgroundPermissionsResult(
      notificationsGranted: true,
      activityRecognitionGranted: true,
    );
  }

  @override
  Future<bool> startService({
    required String title,
    required String body,
    required bool includeLocation,
  }) async {
    startCalls += 1;
    serviceRunning = true;
    lastIncludeLocation = includeLocation;
    lastTitle = title;
    lastBody = body;
    return true;
  }

  @override
  Future<bool> updateService({
    required String title,
    required String body,
    required bool includeLocation,
  }) async {
    updateCalls += 1;
    lastIncludeLocation = includeLocation;
    lastTitle = title;
    lastBody = body;
    return true;
  }

  @override
  Future<bool> stopService() async {
    stopCalls += 1;
    serviceRunning = false;
    lastIncludeLocation = false;
    return true;
  }

  @override
  Future<bool> isServiceRunning() async => serviceRunning;

  @override
  Future<bool> showActivityAlertNotification({
    required String title,
    required String body,
  }) async {
    activityNotifications.add((title: title, body: body));
    return true;
  }

  @override
  Future<bool> showFallAlertNotification({
    required String title,
    required String body,
    bool urgent = false,
  }) async {
    fallNotifications.add((title: title, body: body, urgent: urgent));
    return true;
  }

  @override
  Future<void> cancelFallAlertNotification() async {
    cancelFallNotificationCalls += 1;
  }

  @override
  Future<bool> consumePendingFallAcknowledge() async => false;

  @override
  Future<void> dispose() async {
    await _ackController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackgroundMonitoringService - persistencia y canal nativo', () {
    const MethodChannel channel =
        MethodChannel(BackgroundMonitoringService.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('guarda y carga el modo de segundo plano con SharedPreferences',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final service = BackgroundMonitoringService();

      expect(await service.loadMode(), BackgroundMonitoringMode.automatic);

      await service.saveMode(BackgroundMonitoringMode.alwaysOn);
      expect(await service.loadMode(), BackgroundMonitoringMode.alwaysOn);

      await service.saveMode(BackgroundMonitoringMode.automatic);
      expect(await service.loadMode(), BackgroundMonitoringMode.automatic);

      await service.dispose();
    });

    test('invoca correctamente los métodos nativos de servicio y notificaciones',
        () async {
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        return true;
      });

      final service = BackgroundMonitoringService();
      await service.startService(
        title: 'Recorrido activo',
        body: 'Caminando · 10 pasos',
        includeLocation: true,
      );
      await service.showActivityAlertNotification(
        title: 'Actividad: Caminando',
        body: 'Estás caminando · 10 pasos',
      );
      await service.showFallAlertNotification(
        title: 'Posible caída detectada',
        body: '¿Estás bien?',
        urgent: false,
      );
      await service.cancelFallAlertNotification();
      await service.stopService();

      expect(
        calls.map((MethodCall c) => c.method).toList(),
        <String>[
          'startService',
          'showActivityAlertNotification',
          'showFallAlertNotification',
          'cancelFallAlertNotification',
          'stopService',
        ],
      );
      expect(
        (calls.first.arguments as Map<dynamic, dynamic>)['includeLocation'],
        isTrue,
      );

      await service.dispose();
    });
  });

  group('HomePage - Modos de segundo plano (Automático vs Siempre encendido)',
      () {
    testWidgets(
      'Modo automático: sensores no inician solos, se pausan en segundo plano sin recorrido y corren con el mapa al iniciar recorrido',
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
        final historyBloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(
            dataSource: _FakeWorkoutHistoryDataSource(),
          ),
        );
        final authBloc = AuthBloc(
          authenticateUser: AuthenticateUser(_StubAuthRepository()),
        );
        final gpsDataSource = _FakeGpsDataSource(
          initialPoint: LocationPoint(
            latitude: 0.0,
            longitude: 0.0,
            timestamp: DateTime(2026, 1, 1, 8, 0, 0),
          ),
        );
        final bgService = _RecordingBackgroundMonitoringService(
          persistedMode: BackgroundMonitoringMode.automatic,
        );

        addTearDown(() {
          unawaited(activityBloc.close());
          unawaited(historyBloc.close());
          unawaited(authBloc.close());
          unawaited(accelController.close());
          unawaited(gpsDataSource.dispose());
          unawaited(bgService.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
                backgroundMonitoringService: bgService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. En modo automático, el switch está en OFF y los sensores NO arrancan solos.
        final Switch modeSwitch = tester.widget<Switch>(
          find.byKey(const Key('background_mode_switch')),
        );
        expect(modeSwitch.value, isFalse);
        expect(activityBloc.state.isMonitoring, isFalse);
        expect(bgService.serviceRunning, isFalse);

        // 2. El usuario pulsa "Iniciar sensores" dentro de la app -> funcionan solo en primer plano.
        await tester.ensureVisible(
          find.byKey(const Key('toggle_activity_monitoring_button')),
        );
        await tester.tap(
          find.byKey(const Key('toggle_activity_monitoring_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isFalse);

        // 3. Al pasar a segundo plano sin recorrido activo, los sensores se detienen.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(activityBloc.state.isMonitoring, isFalse);
        expect(bgService.serviceRunning, isFalse);

        // 4. Al volver a primer plano, los sensores que estaban activos dentro de la app se reanudan.
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(activityBloc.state.isMonitoring, isTrue);

        // 5. Al pulsar "Iniciar recorrido", se activa el servicio en segundo plano con sensores + mapa.
        await tester.ensureVisible(find.text('Iniciar recorrido'));
        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isTrue);
        expect(bgService.lastIncludeLocation, isTrue);

        // 6. Al pasar a segundo plano CON recorrido activo, sensores y GPS siguen funcionando.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isTrue);

        gpsDataSource.controller.add(
          LocationPoint(
            latitude: 0.0,
            longitude: 0.01,
            timestamp: DateTime(2026, 1, 1, 8, 5, 0),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(bgService.lastBody, contains('1.11 km'));

        // 7. Al volver a primer plano se muestra la distancia acumulada en segundo plano,
        //    y al finalizar el recorrido se detienen el servicio y los sensores en modo automático.
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(find.text('1.11 km'), findsOneWidget);
        await tester.ensureVisible(find.text('Finalizar recorrido'));
        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(bgService.serviceRunning, isFalse);
        expect(activityBloc.state.isMonitoring, isFalse);
      },
    );

    testWidgets(
      'Modo siempre encendido: mantiene sensores activos en segundo plano sin recorrido y envía notificaciones de actividad y caída',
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
        final historyBloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(
            dataSource: _FakeWorkoutHistoryDataSource(),
          ),
        );
        final authBloc = AuthBloc(
          authenticateUser: AuthenticateUser(_StubAuthRepository()),
        );
        final gpsDataSource = _FakeGpsDataSource(
          initialPoint: LocationPoint(
            latitude: 0.0,
            longitude: 0.0,
            timestamp: DateTime(2026, 1, 1, 9, 0, 0),
          ),
        );
        final bgService = _RecordingBackgroundMonitoringService(
          persistedMode: BackgroundMonitoringMode.automatic,
        );

        addTearDown(() {
          unawaited(activityBloc.close());
          unawaited(historyBloc.close());
          unawaited(authBloc.close());
          unawaited(accelController.close());
          unawaited(gpsDataSource.dispose());
          unawaited(bgService.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
                backgroundMonitoringService: bgService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Activar el slide button a "Siempre encendido" sin iniciar recorrido.
        await tester.tap(find.byKey(const Key('background_mode_switch')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(bgService.persistedMode, BackgroundMonitoringMode.alwaysOn);
        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isTrue);
        expect(bgService.lastIncludeLocation, isFalse);

        // 2. Pasar la app a segundo plano sin recorrido: sensores siguen activos.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isTrue);

        // 3. Simular cambio de actividad a caminando en segundo plano -> llega notificación.
        var t = DateTime(2026, 1, 1, 9, 0, 0);
        for (int i = 0; i < 15; i++) {
          t = t.add(const Duration(milliseconds: 200));
          accelController.add(AccelerometerEvent(0.0, 12.0, 0.0, t));
        }
        await tester.pump(const Duration(milliseconds: 50));

        expect(activityBloc.state.lastConfirmedActivity, ActivityType.walking);
        expect(bgService.activityNotifications.length, 1);
        expect(bgService.activityNotifications.first.title, contains('Caminando'));

        // 4. Simular caída en segundo plano -> llega notificación de caída de alta prioridad.
        accelController.add(AccelerometerEvent(0.0, 9.8, 0.0, t.add(const Duration(milliseconds: 200))));
        accelController.add(AccelerometerEvent(0.0, 3.0, 0.0, t.add(const Duration(milliseconds: 350))));
        accelController.add(AccelerometerEvent(0.0, 31.0, 0.0, t.add(const Duration(milliseconds: 500))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t.add(const Duration(milliseconds: 700))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t.add(const Duration(milliseconds: 1400))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t.add(const Duration(milliseconds: 2100))));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(activityBloc.state.fallAlertActive, isTrue);
        expect(bgService.fallNotifications.length, 1);
        expect(bgService.fallNotifications.first.urgent, isFalse);

        // 5. Confirmar "Sí, estoy bien" desde la notificación cierra la alerta y cancela la notificación.
        bgService.simulateFallAcknowledgeFromNotification();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(activityBloc.state.fallAlertActive, isFalse);
        expect(bgService.cancelFallNotificationCalls, greaterThanOrEqualTo(1));
        expect(find.byType(AlertDialog), findsNothing);

        // 6. Volver a primer plano, iniciar y finalizar recorrido: sensores siguen activos en modo siempre encendido.
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();

        await tester.ensureVisible(find.text('Iniciar recorrido'));
        await tester.tap(find.text('Iniciar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(bgService.lastIncludeLocation, isTrue);

        await tester.ensureVisible(find.text('Finalizar recorrido'));
        await tester.tap(find.text('Finalizar recorrido'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(activityBloc.state.isMonitoring, isTrue);
        expect(bgService.serviceRunning, isTrue);
        expect(bgService.lastIncludeLocation, isFalse);
      },
    );

    test(
      'TtsService fuerza volumen al 100% (ensureMaxVolume + setVolume 1.0) en alertas y restaura al confirmar',
      () async {
        const MethodChannel ttsChannel = MethodChannel('flutter_tts');
        const MethodChannel alertToneChannel = MethodChannel(
          'com.tuinstituto.fitness_tracker/alert_tone',
        );
        final List<MethodCall> ttsCalls = <MethodCall>[];
        final List<MethodCall> toneCalls = <MethodCall>[];

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ttsChannel, (MethodCall call) async {
          ttsCalls.add(call);
          return 1;
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(alertToneChannel, (MethodCall call) async {
          toneCalls.add(call);
          return true;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(ttsChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(alertToneChannel, null);
        });

        final tts = TtsService();
        await tts.initialize();
        await tts.announceFallAlert();
        await tts.announceUrgentFallAlert();
        await tts.restoreAlertVolume();

        expect(
          toneCalls.where((MethodCall c) => c.method == 'ensureMaxVolume').length,
          2,
        );
        expect(
          toneCalls.where((MethodCall c) => c.method == 'restoreVolume').length,
          1,
        );
        expect(
          ttsCalls.any(
            (MethodCall c) => c.method == 'setVolume' && c.arguments == 1.0,
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'El temporizador de caída (15s + 10s), pitidos al 100%, voz urgente, SMS SOS y 911 funcionan en segundo plano',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'emergency_contact_name': 'Mamá',
          'emergency_contact_phone': '+593991234567',
        });

        final accelController = StreamController<AccelerometerEvent>.broadcast();
        final accelDataSource = AccelerometerDataSourceImpl(
          accelerometerStreamFactory: () => accelController.stream,
        );
        final List<String> spoken = <String>[];
        final _RecordingBackgroundTts tts = _RecordingBackgroundTts(spoken);
        int beepCount = 0;
        EmergencyContact? smsContact;
        Uri? dialerUri;

        final activityBloc = ActivityBloc(
          sensorRepository: SensorRepositoryImpl(
            accelerometerDataSource: accelDataSource,
          ),
          ttsService: tts,
          emergencyContactService: EmergencyContactService(),
          onBeep: () async {
            beepCount += 1;
          },
          onStopBeep: () async {},
          emergencySmsSender: (EmergencyContact c, String message) async {
            smsContact = c;
            return EmergencySmsResult(
              success: true,
              message: 'SMS enviado a ${c.displayLabel}',
            );
          },
          emergencyDialerLauncher: (Uri uri) async {
            dialerUri = uri;
            return true;
          },
        );
        final historyBloc = HistoryBloc(
          repository: WorkoutHistoryRepositoryImpl(
            dataSource: _FakeWorkoutHistoryDataSource(),
          ),
        );
        final authBloc = AuthBloc(
          authenticateUser: AuthenticateUser(_StubAuthRepository()),
        );
        final gpsDataSource = _FakeGpsDataSource(
          initialPoint: LocationPoint(
            latitude: 0.0,
            longitude: 0.0,
            timestamp: DateTime(2026, 1, 1, 10, 0, 0),
          ),
        );
        final bgService = _RecordingBackgroundMonitoringService(
          persistedMode: BackgroundMonitoringMode.alwaysOn,
        );

        addTearDown(() {
          unawaited(activityBloc.close());
          unawaited(historyBloc.close());
          unawaited(authBloc.close());
          unawaited(accelController.close());
          unawaited(gpsDataSource.dispose());
          unawaited(bgService.dispose());
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
                backgroundMonitoringService: bgService,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Pasar la app a segundo plano en modo siempre encendido.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        // Disparar caída real mientras está en segundo plano.
        final t0 = DateTime(2026, 1, 1, 10, 0, 0);
        accelController.add(AccelerometerEvent(0.0, 9.8, 0.0, t0));
        accelController.add(AccelerometerEvent(0.0, 3.0, 0.0, t0.add(const Duration(milliseconds: 150))));
        accelController.add(AccelerometerEvent(0.0, 31.0, 0.0, t0.add(const Duration(milliseconds: 300))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 500))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1200))));
        accelController.add(AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1900))));
        await tester.pump(const Duration(milliseconds: 50));

        expect(activityBloc.state.fallAlertActive, isTrue);
        expect(activityBloc.state.fallRemainingSeconds, 15);
        expect(spoken, contains(TtsService.fallDetectedMessage));
        expect(bgService.fallNotifications.length, 1);
        expect(bgService.fallNotifications.last.urgent, isFalse);

        // Tras 10 segundos en segundo plano: la cuenta regresiva avanzó y sonaron pitidos.
        await tester.pump(const Duration(seconds: 10));
        expect(activityBloc.state.fallRemainingSeconds, lessThanOrEqualTo(5));
        expect(beepCount, greaterThan(0));
        expect(activityBloc.state.fallAlertUrgent, isFalse);

        // Tras 5 segundos más (total 15s en segundo plano): escala a urgente + TTS + notificación urgente.
        await tester.pump(const Duration(seconds: 5));
        final int beepsAtEscalation = beepCount;
        expect(activityBloc.state.fallAlertUrgent, isTrue);
        expect(spoken, contains(TtsService.urgentFallAlertMessage));
        expect(
          bgService.fallNotifications.any((n) => n.urgent),
          isTrue,
        );

        // Tras 10 segundos extra (total 25s en segundo plano): no suenan más pitidos, envía SMS y abre 911.
        await tester.pump(const Duration(seconds: 10));
        await tester.pump(const Duration(milliseconds: 50));
        expect(beepCount, beepsAtEscalation);
        expect(activityBloc.state.fallEmergencyTriggered, isTrue);
        expect(smsContact?.phone, '+593991234567');
        expect(dialerUri, Uri(scheme: 'tel', path: '911'));
      },
    );
  });
}

class _RecordingBackgroundTts extends TtsService {
  final List<String> spoken;

  _RecordingBackgroundTts(this.spoken);

  @override
  Future<void> initialize() async {}

  @override
  Future<void> ensureMaxAlertVolume() async {}

  @override
  Future<void> restoreAlertVolume() async {}

  @override
  Future<void> speak(String text, {bool interrupt = false}) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}
