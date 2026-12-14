import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:fitness_tracker/core/services/emergency_contact_service.dart';
import 'package:fitness_tracker/core/services/tts_service.dart';
import 'package:fitness_tracker/features/steps/data/datasources/accelerometer_datasource.dart';
import 'package:fitness_tracker/features/steps/data/repositories/sensor_repository_impl.dart';
import 'package:fitness_tracker/features/steps/domain/entities/step_data.dart';
import 'package:fitness_tracker/features/steps/presentation/bloc/activity_bloc.dart';
import 'package:fitness_tracker/features/steps/presentation/bloc/activity_event.dart';
import 'package:fitness_tracker/features/steps/presentation/widgets/activity_monitor_widget.dart';
import 'package:fitness_tracker/features/steps/presentation/widgets/fall_alert_dialog.dart';

class _RecordingTtsService extends TtsService {
  final List<String> spokenMessages = <String>[];
  int stopCount = 0;
  int initializeCount = 0;

  _RecordingTtsService() : super();

  @override
  Future<void> initialize() async {
    initializeCount += 1;
  }

  @override
  Future<void> speak(String text, {bool interrupt = false}) async {
    if (interrupt) {
      stopCount += 1;
    }
    spokenMessages.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount += 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AccelerometerDataSourceImpl - Magnitud y Promedio Móvil', () {
    test('calcula la magnitud resultante M = sqrt(x^2 + y^2 + z^2)', () {
      expect(
        AccelerometerDataSourceImpl.calculateMagnitude(3.0, 4.0, 12.0),
        closeTo(13.0, 1e-9),
      );
      expect(
        AccelerometerDataSourceImpl.calculateMagnitude(0.0, 9.81, 0.0),
        closeTo(9.81, 1e-9),
      );
    });

    test('aplica un promedio móvil exacto de 10 muestras', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);

      // 10 muestras constantes de magnitud 10.0 m/s² -> promedio = 10.0.
      StepData? last;
      for (int i = 0; i < 10; i++) {
        last = dataSource.processEvent(
          AccelerometerEvent(0.0, 10.0, 0.0, t0.add(Duration(milliseconds: i * 100))),
        );
      }
      expect(last!.magnitude, closeTo(10.0, 1e-6));

      // Muestra 11 con magnitud 20.0 m/s² -> ventana [10x9, 20] -> promedio = 11.0.
      final eleventh = dataSource.processEvent(
        AccelerometerEvent(0.0, 20.0, 0.0, t0.add(const Duration(milliseconds: 1000))),
      );
      expect(eleventh.magnitude, closeTo(11.0, 1e-6));
    });

    test('clasifica stationary (<10.5), walking (10.5-13.5) y running (>13.5)', () {
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(9.8),
        ActivityType.stationary,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(10.49),
        ActivityType.stationary,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(10.5),
        ActivityType.walking,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(12.0),
        ActivityType.walking,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(13.5),
        ActivityType.walking,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(13.51),
        ActivityType.running,
      );
      expect(
        AccelerometerDataSourceImpl.classifyMagnitude(18.0),
        ActivityType.running,
      );
    });
  });

  group('AccelerometerDataSourceImpl - Debounce 1.5s y >= 3 muestras consecutivas', () {
    test('ignora cambios con menos de 3 muestras consecutivas aunque pasen >= 1.5s', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);

      // Muestra 1 en walking (12.0 m/s²).
      final s1 = dataSource.processEvent(
        AccelerometerEvent(0.0, 12.0, 0.0, t0),
      );
      expect(s1.activityType, ActivityType.stationary);

      // Muestra 2 en walking tras 2.0s (solo 2 muestras consecutivas < 3).
      final s2 = dataSource.processEvent(
        AccelerometerEvent(0.0, 12.0, 0.0, t0.add(const Duration(milliseconds: 2000))),
      );
      expect(s2.activityType, ActivityType.stationary);

      // Muestra 3 en walking tras 2.1s (3 muestras consecutivas y >= 1.5s -> confirma).
      final s3 = dataSource.processEvent(
        AccelerometerEvent(0.0, 12.0, 0.0, t0.add(const Duration(milliseconds: 2100))),
      );
      expect(s3.activityType, ActivityType.walking);
    });

    test('ignora ráfagas con >= 3 muestras consecutivas si duran menos de 1.5s', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 8, 0, 0);

      // 6 muestras de 12.0 m/s² en 1.0 segundo (< 1.5s): no debe confirmar walking.
      StepData? latest;
      for (int i = 0; i < 6; i++) {
        latest = dataSource.processEvent(
          AccelerometerEvent(0.0, 12.0, 0.0, t0.add(Duration(milliseconds: i * 200))),
        );
      }
      expect(latest!.activityType, ActivityType.stationary);

      // Al llegar a 1.6s sostenidos en walking, confirma el cambio.
      final confirmed = dataSource.processEvent(
        AccelerometerEvent(0.0, 12.0, 0.0, t0.add(const Duration(milliseconds: 1600))),
      );
      expect(confirmed.activityType, ActivityType.walking);
    });

    test('transiciona stationary -> walking -> running -> stationary a través del stream', () async {
      final controller = StreamController<AccelerometerEvent>.broadcast();
      final dataSource = AccelerometerDataSourceImpl(
        accelerometerStreamFactory: () => controller.stream,
      );

      final emitted = <StepData>[];
      final sub = dataSource.getStepDataStream().listen(emitted.add);

      var t = DateTime(2026, 1, 1, 8, 0, 0);
      void emitBurst(double y, int count, int stepMs) {
        for (int i = 0; i < count; i++) {
          t = t.add(Duration(milliseconds: stepMs));
          controller.add(AccelerometerEvent(0.0, y, 0.0, t));
        }
      }

      // 1. Reposo inicial (9.8 m/s²).
      emitBurst(9.8, 10, 100);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.activityType, ActivityType.stationary);

      // 2. Caminar (12.0 m/s² sostenido por > 1.5s tras estabilizar ventana móvil).
      emitBurst(12.0, 15, 200);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.activityType, ActivityType.walking);

      // 3. Correr (16.0 m/s² sostenido por > 1.5s).
      emitBurst(16.0, 15, 200);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.activityType, ActivityType.running);

      // 4. Volver a reposo (9.8 m/s² sostenido por > 1.5s).
      emitBurst(9.8, 20, 200);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.activityType, ActivityType.stationary);

      await sub.cancel();
      await controller.close();
    });

    test('detecta caminata oscilatoria real (7-13), carrera (12-28) y reposo (9.72-9.74) incluso a 50 Hz', () {
      final dataSource = AccelerometerDataSourceImpl();
      var t = DateTime(2026, 1, 1, 8, 30, 0);

      // 1. Reposo real en mesa (9.72 - 9.74 m/s²) y en mano (9.5 - 10.0) a 50 Hz.
      StepData? latest;
      for (int i = 0; i < 80; i++) {
        t = t.add(const Duration(milliseconds: 20));
        final double mag = i < 40
            ? (i.isEven ? 9.72 : 9.74)
            : (9.73 + (i % 4 - 1.5) * 0.14);
        latest = dataSource.processEvent(AccelerometerEvent(0.0, mag, 0.0, t));
      }
      expect(latest!.activityType, ActivityType.stationary);
      expect(latest.stepCount, 0);

      // 2. Caminando suave (8-11) a 50 Hz (10 muestras = solo 200 ms, pero la
      //    ventana de oscilación de 1.0 s mantiene estable el estado walking).
      const List<double> gentleWalk = <double>[
        9.7, 10.1, 10.6, 11.0, 10.8, 10.3, 9.7, 9.1, 8.6, 8.2,
        8.0, 8.3, 8.8, 9.3, 9.8, 10.2, 10.7, 10.9, 10.4, 9.8,
        9.2, 8.7, 8.2, 8.1, 8.5, 9.0, 9.5, 10.0, 10.5, 10.8,
      ];
      for (int i = 0; i < 120; i++) {
        t = t.add(const Duration(milliseconds: 20));
        final double mag = gentleWalk[i % gentleWalk.length];
        latest = dataSource.processEvent(AccelerometerEvent(0.0, mag, 0.0, t));
      }
      expect(latest!.activityType, ActivityType.walking);
      expect(latest.stepCount, greaterThan(0));

      // 3. Caminando con saltos bruscos entre 7 y 13 m/s² a 50 Hz:
      //    debe mantenerse en walking sin saltar falsamente a running.
      const List<double> briskWalk = <double>[
        7.0, 9.2, 11.8, 13.0, 11.5, 8.8, 7.2, 8.5, 10.9, 12.8,
        12.0, 9.4, 7.5, 8.0, 10.5, 12.6, 13.0, 10.2, 7.8, 7.1,
        9.6, 12.2, 12.9, 11.0, 8.4, 7.3, 8.9, 11.4, 12.7, 10.0,
      ];
      for (int i = 0; i < 120; i++) {
        t = t.add(const Duration(milliseconds: 20));
        final double mag = briskWalk[i % briskWalk.length];
        latest = dataSource.processEvent(AccelerometerEvent(0.0, mag, 0.0, t));
      }
      expect(latest!.activityType, ActivityType.walking);
      final int stepsAfterWalking = latest.stepCount;

      // 4. Corriendo entre 12 y 28 m/s² a 50 Hz: debe clasificar como running,
      //    seguir contando pasos aunque nunca baje de 12 y NO disparar caída falsa.
      const List<double> runningCycle = <double>[
        12.0, 14.5, 19.0, 25.0, 28.0, 23.0, 17.5, 13.5, 12.2, 13.0,
        16.5, 22.0, 27.5, 24.0, 18.0, 14.0, 12.5, 15.0, 20.5, 26.0,
      ];
      bool falseFall = false;
      for (int i = 0; i < 120; i++) {
        t = t.add(const Duration(milliseconds: 20));
        final double mag = runningCycle[i % runningCycle.length];
        latest = dataSource.processEvent(AccelerometerEvent(0.0, mag, 0.0, t));
        if (latest.activityType == ActivityType.fall) {
          falseFall = true;
        }
      }
      expect(falseFall, isFalse);
      expect(latest!.activityType, ActivityType.running);
      expect(latest.stepCount, greaterThan(stepsAfterWalking));

      // 5. Regreso a reposo (9.72 - 9.74 m/s²) durante ~3 segundos -> stationary.
      for (int i = 0; i < 150; i++) {
        t = t.add(const Duration(milliseconds: 20));
        final double mag = i.isEven ? 9.72 : 9.74;
        latest = dataSource.processEvent(AccelerometerEvent(0.0, mag, 0.0, t));
      }
      expect(latest!.activityType, ActivityType.stationary);
    });
  });

  group('AccelerometerDataSourceImpl - Detección de Caídas', () {
    test('NO detecta caída falsa al dejar el teléfono sobre una mesa (golpe moderado sin caída libre)', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 9, 0, 0);

      // Orientación vertical en mano: (0, 9.8, 0).
      dataSource.processEvent(AccelerometerEvent(0.0, 9.8, 0.0, t0));

      // Al apoyar el teléfono sobre una mesa: leve golpe de 25 m/s² sin caída libre previa.
      final tableTap = dataSource.processEvent(
        AccelerometerEvent(0.0, 25.0, 0.0, t0.add(const Duration(milliseconds: 200))),
      );
      expect(tableTap.activityType, isNot(ActivityType.fall));
      expect(dataSource.hasPendingFallVerification, isFalse);

      // Queda horizontal inmóvil en la mesa durante 2 segundos: NO debe disparar alerta.
      for (int i = 1; i <= 5; i++) {
        final rest = dataSource.processEvent(
          AccelerometerEvent(
            0.0,
            0.0,
            9.8,
            t0.add(Duration(milliseconds: 200 + i * 400)),
          ),
        );
        expect(rest.activityType, isNot(ActivityType.fall));
      }
    });

    test('detecta caída real tras caída libre + impacto > 28 m/s² + cambio de orientación e inmovilidad sostenida', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 9, 0, 0);

      // Orientación inicial vertical: gravedad en eje Y (0, 9.8, 0).
      dataSource.processEvent(AccelerometerEvent(0.0, 9.8, 0.0, t0));

      // Breve fase de caída libre (< 6.0 m/s²).
      dataSource.processEvent(
        AccelerometerEvent(0.0, 3.0, 0.0, t0.add(const Duration(milliseconds: 150))),
      );

      // Impacto tras caída libre (> 28 m/s²).
      final impact = dataSource.processEvent(
        AccelerometerEvent(0.0, 30.0, 0.0, t0.add(const Duration(milliseconds: 300))),
      );
      expect(impact.activityType, isNot(ActivityType.fall));
      expect(dataSource.hasPendingFallVerification, isTrue);

      // Post-impacto: teléfono en horizontal (0, 0, 9.8) -> cambio de 90° e inmóvil >= 1.2s (>= 3 muestras).
      final post1 = dataSource.processEvent(
        AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 500))),
      );
      expect(post1.activityType, isNot(ActivityType.fall));

      final post2 = dataSource.processEvent(
        AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1100))),
      );
      expect(post2.activityType, isNot(ActivityType.fall));

      final post3 = dataSource.processEvent(
        AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1800))),
      );
      expect(post3.activityType, ActivityType.fall);
    });

    test('detecta caída tras impacto fuerte > 34 m/s² seguido de inmovilidad sostenida (2s)', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 9, 0, 0);

      // Orientación inicial (0, 9.8, 0).
      dataSource.processEvent(AccelerometerEvent(0.0, 9.8, 0.0, t0));

      // Impacto fuerte de 36 m/s².
      dataSource.processEvent(
        AccelerometerEvent(0.0, 36.0, 0.0, t0.add(const Duration(milliseconds: 100))),
      );

      // Inmovilidad en la misma orientación durante >= 2.0s (>= 4 muestras).
      dataSource.processEvent(
        AccelerometerEvent(0.0, 9.8, 0.0, t0.add(const Duration(milliseconds: 400))),
      );
      dataSource.processEvent(
        AccelerometerEvent(0.0, 9.8, 0.0, t0.add(const Duration(milliseconds: 1100))),
      );
      dataSource.processEvent(
        AccelerometerEvent(0.0, 9.8, 0.0, t0.add(const Duration(milliseconds: 1800))),
      );
      final confirmed = dataSource.processEvent(
        AccelerometerEvent(0.0, 9.8, 0.0, t0.add(const Duration(milliseconds: 2500))),
      );

      expect(confirmed.activityType, ActivityType.fall);
    });

    test('filtra sacudidas falsas cuando el movimiento continúa tras el impacto', () {
      final dataSource = AccelerometerDataSourceImpl();
      final t0 = DateTime(2026, 1, 1, 9, 0, 0);

      dataSource.processEvent(AccelerometerEvent(0.0, 9.8, 0.0, t0));

      // Pico de sacudida > 34 m/s².
      dataSource.processEvent(
        AccelerometerEvent(0.0, 36.0, 0.0, t0.add(const Duration(milliseconds: 100))),
      );

      // Sigue agitando / moviéndose sin periodo de inmovilidad durante > 4s.
      bool fallDetected = false;
      for (int i = 1; i <= 15; i++) {
        final mag = i.isEven ? 16.5 : 14.0;
        final result = dataSource.processEvent(
          AccelerometerEvent(0.0, mag, 0.0, t0.add(Duration(milliseconds: 100 + i * 300))),
        );
        if (result.activityType == ActivityType.fall) {
          fallDetected = true;
        }
      }

      expect(fallDetected, isFalse);
      expect(dataSource.hasPendingFallVerification, isFalse);
    });
  });

  group('TtsService con flutter_tts', () {
    const MethodChannel ttsChannel = MethodChannel('flutter_tts');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, null);
    });

    test('configura idioma en es-ES o hace fallback a es-MX y evita anuncios repetitivos', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (MethodCall call) async {
        calls.add(call);
        if (call.method == 'isLanguageAvailable') {
          // Simular es-ES no disponible y es-MX disponible.
          return call.arguments == 'es-MX' ? 1 : 0;
        }
        return 1;
      });

      final tts = TtsService();
      await tts.initialize();

      expect(tts.isInitialized, isTrue);
      expect(tts.activeLanguage, 'es-MX');
      expect(
        calls.any((c) => c.method == 'setLanguage' && c.arguments == 'es-MX'),
        isTrue,
      );

      // Anunciar walking -> habla 'Estás caminando'.
      final firstWalk = await tts.announceActivityChange(ActivityType.walking);
      expect(firstWalk, isTrue);

      // Repetir walking -> no debe hablar de nuevo.
      final duplicateWalk = await tts.announceActivityChange(ActivityType.walking);
      expect(duplicateWalk, isFalse);

      // Cambiar a running -> habla 'Estás corriendo'.
      final run = await tts.announceActivityChange(ActivityType.running);
      expect(run, isTrue);

      // Cambiar a stationary -> habla 'Has dejado de moverte'.
      final stop = await tts.announceActivityChange(ActivityType.stationary);
      expect(stop, isTrue);

      // Caída -> habla 'Se ha detectado una caída, ¿estás bien?'.
      await tts.announceFallAlert();

      final spokenTexts = calls
          .where((c) => c.method == 'speak')
          .map((c) => c.arguments is Map ? (c.arguments as Map)['text'] : c.arguments)
          .toList();

      expect(spokenTexts, <dynamic>[
        'Estás caminando',
        'Estás corriendo',
        'Has dejado de moverte',
        'Se ha detectado una caída, ¿estás bien?',
      ]);
    });
  });

  group('ActivityBloc, ActivityMonitorWidget y FallAlertDialog', () {
    test('anuncia por voz cada cambio estable de actividad sin repetir', () async {
      final controller = StreamController<AccelerometerEvent>.broadcast();
      final dataSource = AccelerometerDataSourceImpl(
        accelerometerStreamFactory: () => controller.stream,
      );
      final tts = _RecordingTtsService();
      final bloc = ActivityBloc(
        sensorRepository: SensorRepositoryImpl(
          accelerometerDataSource: dataSource,
        ),
        ttsService: tts,
      );

      bloc.add(const StartActivityMonitoring());
      await Future<void>.delayed(Duration.zero);

      var t = DateTime(2026, 1, 1, 8, 0, 0);
      Future<void> emitBurst(double y, int count, int stepMs) async {
        for (int i = 0; i < count; i++) {
          t = t.add(Duration(milliseconds: stepMs));
          controller.add(AccelerometerEvent(0.0, y, 0.0, t));
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      // Reposo inicial -> no debe anunciar aún porque no hubo cambio.
      await emitBurst(9.8, 10, 100);
      expect(tts.spokenMessages, isEmpty);

      // Cambio estable a caminando -> 'Estás caminando' una sola vez.
      await emitBurst(12.0, 15, 200);
      await emitBurst(12.0, 5, 200);
      expect(tts.spokenMessages, <String>['Estás caminando']);

      // Cambio estable a corriendo -> 'Estás corriendo'.
      await emitBurst(16.0, 15, 200);
      expect(tts.spokenMessages, <String>['Estás caminando', 'Estás corriendo']);

      // Regreso estable a reposo -> 'Has dejado de moverte'.
      await emitBurst(9.8, 20, 200);
      expect(
        tts.spokenMessages,
        <String>[
          'Estás caminando',
          'Estás corriendo',
          'Has dejado de moverte',
        ],
      );

      await bloc.close();
      await controller.close();
    });

    testWidgets(
      'abre AlertDialog no descartable al detectar caída, pronuncia alerta y cierra al confirmar',
      (WidgetTester tester) async {
        final controller = StreamController<AccelerometerEvent>.broadcast();
        final dataSource = AccelerometerDataSourceImpl(
          accelerometerStreamFactory: () => controller.stream,
        );
        final tts = _RecordingTtsService();
        final bloc = ActivityBloc(
          sensorRepository: SensorRepositoryImpl(
            accelerometerDataSource: dataSource,
          ),
          ttsService: tts,
        );
        addTearDown(() async {
          await bloc.close();
          await controller.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<ActivityBloc>.value(
              value: bloc,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ActivityMonitorWidget(ttsService: tts),
                ),
              ),
            ),
          ),
        );

        // Iniciar monitoreo de sensores.
        bloc.add(const StartActivityMonitoring());
        await tester.pump();

        // Simular caída real: vertical -> caída libre -> impacto > 28 -> horizontal inmóvil >= 1.2s.
        final t0 = DateTime(2026, 1, 1, 10, 0, 0);
        controller.add(AccelerometerEvent(0.0, 9.8, 0.0, t0));
        controller.add(
          AccelerometerEvent(0.0, 3.0, 0.0, t0.add(const Duration(milliseconds: 100))),
        );
        controller.add(
          AccelerometerEvent(0.0, 31.0, 0.0, t0.add(const Duration(milliseconds: 250))),
        );
        controller.add(
          AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 450))),
        );
        controller.add(
          AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1100))),
        );
        controller.add(
          AccelerometerEvent(0.0, 0.0, 9.8, t0.add(const Duration(milliseconds: 1800))),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Verifica que se pronunció la alerta de caída y se abrió el diálogo.
        expect(
          tts.spokenMessages,
          contains('Se ha detectado una caída, ¿estás bien?'),
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('¿Estás bien?'), findsOneWidget);
        expect(find.text('Sí, estoy bien'), findsOneWidget);

        // Tocar fuera del diálogo no debe descartarlo (barrierDismissible: false).
        await tester.tapAt(const Offset(5, 5));
        await tester.pump();
        expect(find.byType(AlertDialog), findsOneWidget);

        // Responder dentro de los 15 segundos cierra el diálogo y cancela el timer.
        await tester.tap(find.text('Sí, estoy bien'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);

        // Avanzar 20 segundos: NO debe emitir alerta urgente porque ya respondió.
        await tester.pump(const Duration(seconds: 20));
        expect(
          tts.spokenMessages.where((m) => m == TtsService.urgentFallAlertMessage),
          isEmpty,
        );
      },
    );

    testWidgets(
      'tras 15s sin respuesta anuncia el aviso del 911 y tras 10s extra abre el teléfono con 911 sin marcar',
      (WidgetTester tester) async {
        final tts = _RecordingTtsService();
        bool escalatedCalled = false;
        Uri? launchedUri;
        int beepCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext context) {
                return Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () {
                        showFallAlertDialog(
                          context,
                          ttsService: tts,
                          speakInitialAlert: true,
                          onEscalated: () => escalatedCalled = true,
                          emergencyDialerLauncher: (Uri uri) async {
                            launchedUri = uri;
                            return true;
                          },
                          onBeep: () async {
                            beepCount += 1;
                          },
                        );
                      },
                      child: const Text('Simular caída'),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.text('Simular caída'));
        await tester.pump();

        expect(find.text('¿Estás bien?'), findsOneWidget);
        expect(find.text('Sí, estoy bien'), findsOneWidget);
        expect(find.byKey(const Key('fall_alert_urgent_message')), findsNothing);
        expect(tts.spokenMessages.length, 1);
        expect(tts.spokenMessages.first, 'Se ha detectado una caída, ¿estás bien?');

        // Durante los primeros 2s (mientras habla la alerta inicial): aún no pita.
        await tester.pump(const Duration(seconds: 2));
        expect(beepCount, 0);

        // Avanzar hasta 14 segundos: deben sonar pitidos tras la locución inicial,
        // pero aún no debe escalar ni abrir el marcador.
        await tester.pump(const Duration(seconds: 12));
        expect(beepCount, greaterThan(0));
        expect(escalatedCalled, isFalse);
        expect(launchedUri, isNull);
        expect(find.byKey(const Key('fall_alert_urgent_message')), findsNothing);

        // Avanzar 1 segundo más (total 15 segundos): escala, detiene el pitido,
        // anuncia aviso del 911 e inicia 10s extra.
        await tester.pump(const Duration(seconds: 1));
        final int beepsAtEscalation = beepCount;
        expect(escalatedCalled, isTrue);
        expect(launchedUri, isNull);
        expect(find.byKey(const Key('fall_alert_urgent_message')), findsOneWidget);
        expect(find.byKey(const Key('fall_alert_dialer_countdown')), findsOneWidget);
        expect(find.text(FallAlertDialog.urgentTitle), findsOneWidget);
        expect(
          find.text(FallAlertDialog.urgentReinforcementMessage),
          findsOneWidget,
        );
        expect(tts.spokenMessages.length, 2);
        expect(tts.spokenMessages.last, TtsService.urgentFallAlertMessage);

        // Avanzar 9 segundos extra (total 24s): no siguen sonando pitidos ni se abre el teléfono.
        await tester.pump(const Duration(seconds: 9));
        expect(beepCount, beepsAtEscalation);
        expect(launchedUri, isNull);

        // Avanzar 1 segundo más (total 25s = 15s + 10s extra): abre el marcador con tel:911 sin llamar.
        await tester.pump(const Duration(seconds: 1));
        expect(launchedUri, Uri(scheme: 'tel', path: '911'));
        expect(
          find.byKey(const Key('fall_alert_dialer_opened_banner')),
          findsOneWidget,
        );

        // Confirmar y cerrar limpiamente.
        await tester.tap(find.text('Sí, estoy bien'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets(
      'si el usuario confirma durante los 10 segundos extra, cancela la apertura del 911',
      (WidgetTester tester) async {
        final tts = _RecordingTtsService();
        Uri? launchedUri;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext context) {
                return Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () {
                        showFallAlertDialog(
                          context,
                          ttsService: tts,
                          speakInitialAlert: true,
                          emergencyDialerLauncher: (Uri uri) async {
                            launchedUri = uri;
                            return true;
                          },
                        );
                      },
                      child: const Text('Simular caída'),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.text('Simular caída'));
        await tester.pump();

        // Pasar los 15s -> entra en aviso urgente de 5s extra.
        await tester.pump(const Duration(seconds: 15));
        expect(find.byKey(const Key('fall_alert_dialer_countdown')), findsOneWidget);
        expect(launchedUri, isNull);

        // Responder a los 2 segundos extra -> cierra y cancela el 911.
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.text('Sí, estoy bien'));
        await tester.pumpAndSettle();

        // Avanzar 10 segundos más -> nunca debe abrir el teléfono.
        await tester.pump(const Duration(seconds: 10));
        expect(launchedUri, isNull);
      },
    );

    testWidgets(
      'envía SMS automático al contacto de emergencia y abre el marcador 911 tras 15s + 10s',
      (WidgetTester tester) async {
        final tts = _RecordingTtsService();
        const contact = EmergencyContact(
          name: 'Mamá',
          phone: '+593 99 123 4567',
        );
        expect(contact.normalizedSmsPhone, '+593991234567');
        expect(
          const EmergencyContact(name: 'Papá', phone: '099-123-4567')
              .normalizedSmsPhone,
          '0991234567',
        );

        Uri? launchedUri;
        EmergencyContact? notifiedContact;
        String? sentMessage;
        final List<String> executionOrder = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext context) {
                return Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () {
                        showFallAlertDialog(
                          context,
                          ttsService: tts,
                          emergencyContact: contact,
                          speakInitialAlert: true,
                          emergencyDialerLauncher: (Uri uri) async {
                            executionOrder.add('dialer');
                            launchedUri = uri;
                            return true;
                          },
                          emergencySmsSender:
                              (EmergencyContact c, String message) async {
                            executionOrder.add('sms');
                            notifiedContact = c;
                            sentMessage = message;
                            return EmergencySmsResult(
                              success: true,
                              message:
                                  'Se envió un SMS automático de alerta a ${c.displayLabel}.',
                            );
                          },
                          onBeep: () async {},
                        );
                      },
                      child: const Text('Simular caída SOS'),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.text('Simular caída SOS'));
        await tester.pump();

        // Tras 15 s entra en cuenta regresiva de 10 s mencionando al contacto.
        await tester.pump(const Duration(seconds: 15));
        expect(notifiedContact, isNull);
        expect(launchedUri, isNull);
        expect(
          find.textContaining('Enviando SMS a Mamá y abriendo 911'),
          findsOneWidget,
        );

        // Tras los 10 s extra (25 s total): primero envía SMS automático y luego abre tel:911.
        await tester.pump(const Duration(seconds: 10));
        await tester.pump();

        expect(executionOrder, <String>['sms', 'dialer']);
        expect(notifiedContact, contact);
        expect(sentMessage, EmergencyContactService.defaultFallSmsMessage);
        expect(launchedUri, Uri(scheme: 'tel', path: '911'));
        expect(
          find.byKey(const Key('fall_alert_sms_status_banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('fall_alert_dialer_opened_banner')),
          findsOneWidget,
        );

        await tester.tap(find.text('Sí, estoy bien'));
        await tester.pumpAndSettle();
      },
    );

    test(
      'EmergencyContactService incluye el enlace de Google Maps con la ubicación actual en el SMS',
      () async {
        const MethodChannel emergencyChannel = MethodChannel(
          'com.tuinstituto.fitness_tracker/emergency_contact',
        );
        Map<dynamic, dynamic>? sentArgs;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(emergencyChannel, (MethodCall call) async {
          if (call.method == 'sendSms') {
            sentArgs = call.arguments as Map<dynamic, dynamic>;
            return true;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(emergencyChannel, null);
        });

        final service = EmergencyContactService(
          smsPermissionRequester: () async => true,
          locationProvider: () async => (
            latitude: -0.26779,
            longitude: -78.5396,
          ),
        );

        const contact = EmergencyContact(name: 'Mamá', phone: '+593 99 123 4567');
        final result = await service.sendAutomaticFallSms(contact);

        expect(result.success, isTrue);
        expect(sentArgs?['phone'], '+593991234567');
        expect(
          sentArgs?['message'],
          contains('https://maps.google.com/?q=-0.267790,-78.539600'),
        );
        expect(
          sentArgs?['message'],
          contains(EmergencyContactService.defaultFallSmsMessage),
        );
      },
    );

    testWidgets(
      'muestra el botón discreto "Simular Caída" en modo debug y activa el mismo flujo de alerta',
      (WidgetTester tester) async {
        final controller = StreamController<AccelerometerEvent>.broadcast();
        final dataSource = AccelerometerDataSourceImpl(
          accelerometerStreamFactory: () => controller.stream,
        );
        final tts = _RecordingTtsService();
        final bloc = ActivityBloc(
          sensorRepository: SensorRepositoryImpl(
            accelerometerDataSource: dataSource,
          ),
          ttsService: tts,
        );
        addTearDown(() async {
          await bloc.close();
          await controller.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<ActivityBloc>.value(
              value: bloc,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ActivityMonitorWidget(ttsService: tts),
                ),
              ),
            ),
          ),
        );

        final simulateButton = find.byKey(const Key('simulate_fall_debug_button'));
        expect(simulateButton, findsOneWidget);
        expect(find.text('Simular Caída'), findsOneWidget);

        await tester.tap(simulateButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(bloc.state.fallsDetected, 1);
        expect(bloc.state.fallAlertActive, isTrue);
        expect(
          tts.spokenMessages,
          contains('Se ha detectado una caída, ¿estás bien?'),
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('¿Estás bien?'), findsOneWidget);

        await tester.tap(find.text('Sí, estoy bien'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(bloc.state.fallAlertActive, isFalse);
      },
    );
  });
}
