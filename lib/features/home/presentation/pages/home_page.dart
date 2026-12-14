import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/services/background_monitoring_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../history/domain/entities/workout_session.dart';
import '../../../history/presentation/bloc/history_bloc.dart';
import '../../../history/presentation/bloc/history_event.dart';
import '../../../history/presentation/bloc/history_state.dart';
import '../../../history/presentation/pages/history_page.dart';
import '../../../steps/domain/entities/step_data.dart';
import '../../../steps/presentation/bloc/activity_bloc.dart';
import '../../../steps/presentation/bloc/activity_event.dart';
import '../../../steps/presentation/bloc/activity_state.dart';
import '../../../steps/presentation/widgets/step_counter_widget.dart';
import '../../../tracking/data/datasources/gps_datasource.dart';
import '../../../tracking/domain/entities/route.dart' as tracking;
import '../../../tracking/presentation/widgets/route_map_widget.dart';
import '../widgets/background_mode_card.dart';

/// Pantalla principal autenticada con pestañas de Actividad en vivo e Historial.
class HomePage extends StatefulWidget {
  final ActivityBloc? activityBloc;
  final HistoryBloc? historyBloc;
  final GpsDataSource? gpsDataSource;
  final BackgroundMonitoringService? backgroundMonitoringService;
  final int initialTabIndex;
  final bool autoStartSensors;

  const HomePage({
    super.key,
    this.activityBloc,
    this.historyBloc,
    this.gpsDataSource,
    this.backgroundMonitoringService,
    this.initialTabIndex = 0,
    this.autoStartSensors = false,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const Duration _notificationUpdateThrottle = Duration(seconds: 1);

  late int _currentIndex;
  late final ActivityBloc _activityBloc;
  late final HistoryBloc _historyBloc;
  late final GpsDataSource _gpsDataSource;
  late final BackgroundMonitoringService _backgroundService;
  late final bool _ownsActivityBloc;
  late final bool _ownsHistoryBloc;
  late final bool _ownsBackgroundService;

  bool _hasSavedCurrentSession = false;
  WorkoutSession? _pendingRetrySession;
  String? _pendingSaveError;

  BackgroundMonitoringMode _backgroundMode = BackgroundMonitoringMode.automatic;
  bool _isAppInForeground = true;
  bool _isRouteTracking = false;
  tracking.Route _currentRoute = const tracking.Route();
  DateTime? _routeStartedAt;
  bool _isBackgroundServiceActive = false;
  bool _sensorsPausedByBackground = false;
  bool _sensorsStartedByRoute = false;
  DateTime? _lastNotificationUpdateAt;
  ActivityType? _lastPersistentActivity;
  ActivityState _lastObservedActivityState = const ActivityState();
  Timer? _notificationRefreshTimer;
  StreamSubscription<void>? _fallAckSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialTabIndex;

    if (widget.activityBloc != null) {
      _activityBloc = widget.activityBloc!;
      _ownsActivityBloc = false;
    } else {
      _activityBloc = sl<ActivityBloc>();
      _ownsActivityBloc = true;
    }
    _lastObservedActivityState = _activityBloc.state;

    if (widget.historyBloc != null) {
      _historyBloc = widget.historyBloc!;
      _ownsHistoryBloc = false;
    } else {
      _historyBloc = sl<HistoryBloc>();
      _ownsHistoryBloc = true;
    }

    _gpsDataSource = widget.gpsDataSource ?? sl<GpsDataSource>();

    if (widget.backgroundMonitoringService != null) {
      _backgroundService = widget.backgroundMonitoringService!;
      _ownsBackgroundService = false;
    } else if (sl.isRegistered<BackgroundMonitoringService>()) {
      _backgroundService = sl<BackgroundMonitoringService>();
      _ownsBackgroundService = false;
    } else {
      _backgroundService = BackgroundMonitoringService();
      _ownsBackgroundService = true;
    }

    _fallAckSubscription =
        _backgroundService.onFallAcknowledgedFromNotification.listen((_) {
      if (!mounted) return;
      if (_activityBloc.state.fallAlertActive) {
        _activityBloc.add(const FallAcknowledged());
      }
    });

    if (widget.autoStartSensors && !_activityBloc.state.isMonitoring) {
      _activityBloc.add(const StartActivityMonitoring());
    }

    unawaited(_initializeBackgroundMonitoring());
  }

  Future<void> _initializeBackgroundMonitoring() async {
    final BackgroundMonitoringMode savedMode =
        await _backgroundService.loadMode();
    final bool pendingAck =
        await _backgroundService.consumePendingFallAcknowledge();
    if (!mounted) return;

    if (pendingAck && _activityBloc.state.fallAlertActive) {
      _activityBloc.add(const FallAcknowledged());
    }

    if (savedMode == BackgroundMonitoringMode.alwaysOn) {
      setState(() {
        _backgroundMode = BackgroundMonitoringMode.alwaysOn;
      });
      if (!_activityBloc.state.isMonitoring) {
        _activityBloc.add(const StartActivityMonitoring());
      }
      await _syncBackgroundService(forceStart: true);
    } else if (_backgroundMode != savedMode) {
      setState(() {
        _backgroundMode = savedMode;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed) {
      _isAppInForeground = true;
      unawaited(_checkPendingFallAcknowledgeOnResume());

      if (_backgroundMode == BackgroundMonitoringMode.automatic &&
          !_isRouteTracking &&
          _sensorsPausedByBackground) {
        _sensorsPausedByBackground = false;
        if (!_activityBloc.state.isMonitoring) {
          _activityBloc.add(const StartActivityMonitoring());
        }
      }
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _isAppInForeground = false;

      if (_backgroundMode == BackgroundMonitoringMode.automatic &&
          !_isRouteTracking) {
        // Modo automático sin recorrido activo: los sensores solo funcionan
        // dentro de la app, así que se pausan al pasar a segundo plano.
        if (_activityBloc.state.isMonitoring) {
          _sensorsPausedByBackground = true;
          _activityBloc.add(const StopActivityMonitoring());
        }
        if (_isBackgroundServiceActive) {
          unawaited(_stopBackgroundService());
        }
      } else if (_isRouteTracking ||
          _backgroundMode == BackgroundMonitoringMode.alwaysOn) {
        unawaited(_syncBackgroundService(forceStart: true));
      }
    }
  }

  Future<void> _checkPendingFallAcknowledgeOnResume() async {
    final bool pendingAck =
        await _backgroundService.consumePendingFallAcknowledge();
    if (!mounted) return;
    if (pendingAck && _activityBloc.state.fallAlertActive) {
      _activityBloc.add(const FallAcknowledged());
    }
  }

  Future<void> _handleBackgroundModeChanged(
    BackgroundMonitoringMode newMode,
  ) async {
    if (newMode == _backgroundMode) return;

    setState(() {
      _backgroundMode = newMode;
    });
    await _backgroundService.saveMode(newMode);
    if (!mounted) return;

    if (newMode == BackgroundMonitoringMode.alwaysOn) {
      _sensorsPausedByBackground = false;
      _sensorsStartedByRoute = false;

      final BackgroundPermissionsResult perms =
          await _backgroundService.requestPermissions(forAlwaysOn: true);
      if (!mounted) return;

      if (!_activityBloc.state.isMonitoring) {
        _activityBloc.add(const StartActivityMonitoring());
      }
      await _syncBackgroundService(forceStart: true);

      if (!perms.notificationsGranted && mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: AppColors.evergreen,
              duration: const Duration(seconds: 6),
              content: const Text(
                'Activa el permiso de notificaciones para recibir alertas en segundo plano.',
              ),
              action: SnackBarAction(
                label: 'Ajustes',
                textColor: AppColors.ivory,
                onPressed: () {
                  openAppSettings();
                },
              ),
            ),
          );
      }
    } else {
      // Cambio a modo Automático.
      if (_isRouteTracking) {
        await _syncBackgroundService(forceStart: true);
      } else {
        await _stopBackgroundService();
        if (_activityBloc.state.isMonitoring) {
          _activityBloc.add(const StopActivityMonitoring());
        }
      }
    }
  }

  Future<void> _activateRouteBackgroundService() async {
    await _backgroundService.requestPermissions(forAlwaysOn: false);
    if (!mounted || !_isRouteTracking) return;
    await _syncBackgroundService(forceStart: true);
    _startNotificationRefreshTimer();
  }

  void _startNotificationRefreshTimer() {
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) {
        if (!mounted || !_isBackgroundServiceActive || !_isRouteTracking) {
          _notificationRefreshTimer?.cancel();
          _notificationRefreshTimer = null;
          return;
        }
        unawaited(_updatePersistentNotificationIfNeeded(force: true));
      },
    );
  }

  ({String title, String body}) _buildPersistentNotificationContent() {
    final ActivityState activityState = _activityBloc.state;
    final String activityLabel = activityState.lastConfirmedActivity.label;
    final int steps = activityState.stepData.stepCount;

    if (_isRouteTracking) {
      final Duration elapsed = _routeStartedAt != null
          ? DateTime.now().difference(_routeStartedAt!)
          : _currentRoute.duration;
      return (
        title: 'Recorrido activo · Fitness Tracker',
        body: '$activityLabel · $steps pasos · '
            '${_currentRoute.distanceKm.toStringAsFixed(2)} km · '
            '${RouteMapWidget.formatDuration(elapsed)}',
      );
    }

    return (
      title: 'Sensores activos · Siempre encendido',
      body: '$activityLabel · $steps pasos',
    );
  }

  Future<void> _syncBackgroundService({bool forceStart = false}) async {
    final bool shouldRun =
        _isRouteTracking || _backgroundMode == BackgroundMonitoringMode.alwaysOn;
    if (!shouldRun) {
      await _stopBackgroundService();
      return;
    }

    final ({String title, String body}) content =
        _buildPersistentNotificationContent();
    final bool includeLocation = _isRouteTracking;

    if (!_isBackgroundServiceActive || forceStart) {
      await _backgroundService.startService(
        title: content.title,
        body: content.body,
        includeLocation: includeLocation,
      );
      _lastNotificationUpdateAt = DateTime.now();
      _lastPersistentActivity = _activityBloc.state.lastConfirmedActivity;
      if (mounted && !_isBackgroundServiceActive) {
        setState(() {
          _isBackgroundServiceActive = true;
        });
      } else {
        _isBackgroundServiceActive = true;
      }
    } else {
      await _backgroundService.updateService(
        title: content.title,
        body: content.body,
        includeLocation: includeLocation,
      );
      _lastNotificationUpdateAt = DateTime.now();
      _lastPersistentActivity = _activityBloc.state.lastConfirmedActivity;
    }
  }

  Future<void> _updatePersistentNotificationIfNeeded({
    bool force = false,
  }) async {
    if (!_isBackgroundServiceActive) return;

    final DateTime now = DateTime.now();
    final ActivityType currentActivity =
        _activityBloc.state.lastConfirmedActivity;
    final bool activityChanged = _lastPersistentActivity != currentActivity;

    if (!force &&
        !activityChanged &&
        _lastNotificationUpdateAt != null &&
        now.difference(_lastNotificationUpdateAt!) <
            _notificationUpdateThrottle) {
      return;
    }

    final ({String title, String body}) content =
        _buildPersistentNotificationContent();
    _lastNotificationUpdateAt = now;
    _lastPersistentActivity = currentActivity;
    await _backgroundService.updateService(
      title: content.title,
      body: content.body,
      includeLocation: _isRouteTracking,
    );
  }

  Future<void> _stopBackgroundService() async {
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer = null;
    _lastNotificationUpdateAt = null;
    _lastPersistentActivity = null;
    final bool wasActive = _isBackgroundServiceActive;
    _isBackgroundServiceActive = false;
    if (mounted && wasActive) {
      setState(() {});
    }
    await _backgroundService.stopService();
  }

  void _handleActivityStateChanged(
    ActivityState previous,
    ActivityState current,
  ) {
    // 1. Mantener actualizada la notificación persistente mientras el servicio está activo.
    if (_isBackgroundServiceActive &&
        (previous.stepData.stepCount != current.stepData.stepCount ||
            previous.lastConfirmedActivity != current.lastConfirmedActivity)) {
      unawaited(_updatePersistentNotificationIfNeeded());
    }

    // 2. Alertas de cambio de actividad como notificaciones de aplicación en segundo plano.
    final bool backgroundAlertsEnabled =
        _backgroundMode == BackgroundMonitoringMode.alwaysOn ||
            _isRouteTracking;
    if (!_isAppInForeground &&
        backgroundAlertsEnabled &&
        !current.fallAlertActive &&
        previous.lastConfirmedActivity != current.lastConfirmedActivity) {
      unawaited(
        _backgroundService.showActivityAlertNotification(
          title: 'Actividad: ${current.lastConfirmedActivity.label}',
          body:
              '${TtsService.messageForActivity(current.lastConfirmedActivity)} · '
              '${current.stepData.stepCount} pasos',
        ),
      );
    }

    // 3. Alertas críticas de caída como notificaciones de alta prioridad.
    final bool shouldNotifyFall = !_isAppInForeground ||
        _backgroundMode == BackgroundMonitoringMode.alwaysOn ||
        _isRouteTracking;

    if (!previous.fallAlertActive && current.fallAlertActive) {
      if (shouldNotifyFall) {
        unawaited(
          _backgroundService.showFallAlertNotification(
            title: 'Posible caída detectada',
            body:
                '¿Estás bien? Responde en 15 segundos o confirma desde esta notificación.',
            urgent: false,
          ),
        );
      }
    } else if (!previous.fallAlertUrgent &&
        current.fallAlertUrgent &&
        current.fallAlertActive) {
      if (shouldNotifyFall) {
        unawaited(
          _backgroundService.showFallAlertNotification(
            title: '¡ALERTA URGENTE! Sin respuesta',
            body:
                'No has respondido. Se enviará SMS SOS y se abrirá el 911 en 10 segundos.',
            urgent: true,
          ),
        );
      }
    } else if (!previous.fallEmergencyTriggered &&
        current.fallEmergencyTriggered &&
        current.fallAlertActive) {
      if (shouldNotifyFall) {
        unawaited(
          _backgroundService.showFallAlertNotification(
            title: '🚨 Protocolo de emergencia activado',
            body:
                'Se activó el protocolo SOS (SMS de emergencia y marcador 911). Toca "Sí, estoy bien" si fue una falsa alarma.',
            urgent: true,
          ),
        );
      }
    } else if (previous.fallAlertActive && !current.fallAlertActive) {
      unawaited(_backgroundService.cancelFallAlertNotification());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer = null;
    unawaited(_fallAckSubscription?.cancel());
    unawaited(_backgroundService.cancelFallAlertNotification());
    unawaited(_backgroundService.stopService());
    if (_ownsBackgroundService) {
      unawaited(_backgroundService.dispose());
    }
    if (_ownsActivityBloc) {
      _activityBloc.close();
    }
    if (_ownsHistoryBloc) {
      _historyBloc.close();
    }
    super.dispose();
  }

  void _saveFinishedRouteSession(tracking.Route finishedRoute) {
    final ActivityState activityState = _activityBloc.state;
    final DateTime now = DateTime.now();

    final int gpsDurationSeconds = finishedRoute.duration.inSeconds;
    final int routeStartElapsedSeconds = finishedRoute.startTime != null
        ? max(0, now.difference(finishedRoute.startTime!).inSeconds)
        : 0;
    final int sensorDurationSeconds = activityState.sessionStartedAt != null
        ? max(0, now.difference(activityState.sessionStartedAt!).inSeconds)
        : 0;
    final int totalDurationSeconds = max(
      max(gpsDurationSeconds, routeStartElapsedSeconds),
      sensorDurationSeconds,
    );

    final double routeCalories = finishedRoute.estimatedCalories;
    final double stepCalories = activityState.stepData.estimatedCalories;
    final double totalCalories =
        routeCalories > 0 ? max(routeCalories, stepCalories) : stepCalories;

    final WorkoutSession session = WorkoutSession(
      activityType: activityState.inferredWorkoutActivityType,
      steps: activityState.stepData.stepCount,
      distanceKm: finishedRoute.distanceKm,
      durationSeconds: totalDurationSeconds,
      calories: totalCalories,
      fallsDetected: activityState.fallsDetected,
      createdAt: now,
    );

    setState(() {
      _hasSavedCurrentSession = false;
      _pendingRetrySession = session;
      _pendingSaveError = null;
    });
    _historyBloc.add(CreateWorkoutSession(session));
  }

  void _retryPendingSessionSave() {
    final WorkoutSession? pending = _pendingRetrySession;
    if (pending == null || _historyBloc.state.isSubmitting) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _pendingSaveError = null;
    });
    _historyBloc.add(CreateWorkoutSession(pending));
  }

  void _handleRouteStarted() {
    final DateTime now = DateTime.now();
    setState(() {
      _isRouteTracking = true;
      _routeStartedAt = now;
      _currentRoute = tracking.Route(startTime: now);
    });
    _sensorsPausedByBackground = false;
    _sensorsStartedByRoute = true;

    if (_hasSavedCurrentSession) {
      setState(() {
        _hasSavedCurrentSession = false;
      });
      _activityBloc.add(const ResetActivitySession());
      _activityBloc.add(const StartActivityMonitoring());
    } else if (!_activityBloc.state.isMonitoring) {
      _activityBloc.add(const StartActivityMonitoring());
    }

    unawaited(_activateRouteBackgroundService());
  }

  void _handleRouteUpdated(tracking.Route route) {
    _currentRoute = route;
    if (_isBackgroundServiceActive) {
      unawaited(_updatePersistentNotificationIfNeeded());
    }
  }

  void _handleRouteTrackingStateChanged(bool isTracking) {
    if (isTracking) return;
    if (!_isRouteTracking) return;

    setState(() {
      _isRouteTracking = false;
    });
    _routeStartedAt = null;
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer = null;

    if (_backgroundMode == BackgroundMonitoringMode.alwaysOn) {
      // En modo siempre encendido, al terminar el recorrido se detiene el GPS
      // pero los sensores permanecen activos en segundo plano.
      _sensorsStartedByRoute = false;
      unawaited(_syncBackgroundService(forceStart: true));
    } else {
      // En modo automático, al terminar el recorrido se detiene el servicio
      // en segundo plano y los sensores iniciados por el recorrido.
      unawaited(_stopBackgroundService());
      if (_sensorsStartedByRoute) {
        _sensorsStartedByRoute = false;
        if (_activityBloc.state.isMonitoring) {
          _activityBloc.add(const StopActivityMonitoring());
        }
      }
    }
  }

  void _handleManualStartSensors() {
    _sensorsStartedByRoute = false;
    _sensorsPausedByBackground = false;
    if (_backgroundMode == BackgroundMonitoringMode.alwaysOn) {
      unawaited(_syncBackgroundService(forceStart: true));
    }
  }

  void _handleManualStopSensors() {
    _sensorsStartedByRoute = false;
    _sensorsPausedByBackground = false;
    if (_backgroundMode == BackgroundMonitoringMode.alwaysOn &&
        !_isRouteTracking) {
      setState(() {
        _backgroundMode = BackgroundMonitoringMode.automatic;
      });
      unawaited(_backgroundService.saveMode(BackgroundMonitoringMode.automatic));
      unawaited(_stopBackgroundService());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ActivityBloc>.value(value: _activityBloc),
        BlocProvider<HistoryBloc>.value(value: _historyBloc),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<ActivityBloc, ActivityState>(
            listenWhen: (ActivityState previous, ActivityState current) =>
                previous.stepData.stepCount != current.stepData.stepCount ||
                previous.lastConfirmedActivity !=
                    current.lastConfirmedActivity ||
                previous.fallAlertActive != current.fallAlertActive ||
                previous.fallAlertUrgent != current.fallAlertUrgent ||
                previous.fallEmergencyTriggered !=
                    current.fallEmergencyTriggered,
            listener: (BuildContext context, ActivityState current) {
              final ActivityState previous = _lastObservedActivityState;
              _lastObservedActivityState = current;
              _handleActivityStateChanged(previous, current);
            },
          ),
          BlocListener<HistoryBloc, HistoryState>(
            listenWhen: (HistoryState previous, HistoryState current) =>
                (previous.lastCreatedSession != current.lastCreatedSession &&
                    current.lastCreatedSession != null) ||
                (previous.errorMessage != current.errorMessage &&
                    current.errorMessage != null &&
                    _currentIndex == 0),
            listener: (BuildContext context, HistoryState state) {
              final ScaffoldMessengerState messenger =
                  ScaffoldMessenger.of(context);

              if (state.lastCreatedSession != null) {
                setState(() {
                  _hasSavedCurrentSession = true;
                  _pendingRetrySession = null;
                  _pendingSaveError = null;
                });
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        state.successMessage ??
                            'Sesión guardada automáticamente en el historial.',
                      ),
                      backgroundColor: AppColors.evergreen,
                      action: _currentIndex == 0
                          ? SnackBarAction(
                              label: 'Ver historial',
                              textColor: AppColors.ivory,
                              onPressed: () {
                                unawaited(HapticFeedback.selectionClick());
                                setState(() => _currentIndex = 1);
                                if (_historyBloc.state.status ==
                                    HistoryStatus.initial) {
                                  _historyBloc.add(const LoadWorkoutHistory());
                                }
                              },
                            )
                          : null,
                    ),
                  );
                _historyBloc.add(const ClearHistoryFeedback());
              } else if (state.errorMessage != null && _currentIndex == 0) {
                if (_pendingRetrySession != null) {
                  setState(() {
                    _pendingSaveError = state.errorMessage;
                  });
                }
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(state.errorMessage!),
                      backgroundColor: AppColors.flare,
                    ),
                  );
                _historyBloc.add(const ClearHistoryFeedback());
              }
            },
          ),
        ],
        child: Scaffold(
          backgroundColor: AppColors.ivory,
          appBar: AppBar(
            backgroundColor: AppColors.evergreen,
            foregroundColor: AppColors.ivory,
            elevation: 0,
            titleSpacing: 16,
            title: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.ivory.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.ivory.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Icon(
                    _currentIndex == 0
                        ? Icons.monitor_heart_outlined
                        : Icons.timeline_rounded,
                    size: 17,
                    color: AppColors.ivory,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _currentIndex == 0 ? 'Actividad en Vivo' : 'Historial BaaS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ivory,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (_currentIndex == 1)
                IconButton(
                  tooltip: 'Actualizar historial',
                  icon: const Icon(Icons.refresh, color: AppColors.ivory),
                  onPressed: () {
                    unawaited(HapticFeedback.selectionClick());
                    _historyBloc.add(const LoadWorkoutHistory());
                  },
                ),
              IconButton(
                tooltip: 'Cerrar sesión',
                icon: const Icon(Icons.logout, color: AppColors.ivory),
                onPressed: () {
                  unawaited(HapticFeedback.selectionClick());
                  context.read<AuthBloc>().add(const LogoutRequested());
                },
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: IndexedStack(
            index: _currentIndex,
            children: [
              _WorkoutTabBody(
                gpsDataSource: _gpsDataSource,
                backgroundMode: _backgroundMode,
                isBackgroundServiceActive: _isBackgroundServiceActive,
                isRouteTracking: _isRouteTracking,
                hasSavedCurrentSession: _hasSavedCurrentSession,
                pendingRetrySession: _pendingRetrySession,
                pendingSaveError: _pendingSaveError,
                onBackgroundModeChanged: _handleBackgroundModeChanged,
                onManualStartSensors: _handleManualStartSensors,
                onManualStopSensors: _handleManualStopSensors,
                onTrackingStarted: _handleRouteStarted,
                onTrackingFinished: _saveFinishedRouteSession,
                onRouteUpdated: _handleRouteUpdated,
                onTrackingStateChanged: _handleRouteTrackingStateChanged,
                onRetrySave: _retryPendingSessionSave,
              ),
              const HistoryPage(
                autoLoad: false,
                showCreateFeedback: false,
              ),
            ],
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.ivory,
              border: Border(
                top: BorderSide(color: AppColors.outline, width: 1),
              ),
            ),
            child: NavigationBar(
              backgroundColor: AppColors.ivory,
              surfaceTintColor: Colors.transparent,
              indicatorColor: AppColors.evergreen,
              selectedIndex: _currentIndex,
              onDestinationSelected: (int index) {
                unawaited(HapticFeedback.selectionClick());
                setState(() {
                  _currentIndex = index;
                });
                if (index == 1 &&
                    _historyBloc.state.status == HistoryStatus.initial) {
                  _historyBloc.add(const LoadWorkoutHistory());
                }
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(
                    Icons.directions_run_outlined,
                    color: AppColors.evergreenMuted,
                  ),
                  selectedIcon: Icon(
                    Icons.directions_run,
                    color: AppColors.ivory,
                  ),
                  label: 'Actividad en Vivo',
                ),
                NavigationDestination(
                  icon: Icon(
                    Icons.history_outlined,
                    color: AppColors.evergreenMuted,
                  ),
                  selectedIcon: Icon(
                    Icons.history,
                    color: AppColors.ivory,
                  ),
                  label: 'Historial BaaS',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutTabBody extends StatelessWidget {
  final GpsDataSource gpsDataSource;
  final BackgroundMonitoringMode backgroundMode;
  final bool isBackgroundServiceActive;
  final bool isRouteTracking;
  final bool hasSavedCurrentSession;
  final WorkoutSession? pendingRetrySession;
  final String? pendingSaveError;
  final ValueChanged<BackgroundMonitoringMode> onBackgroundModeChanged;
  final VoidCallback onManualStartSensors;
  final VoidCallback onManualStopSensors;
  final VoidCallback onTrackingStarted;
  final ValueChanged<tracking.Route> onTrackingFinished;
  final ValueChanged<tracking.Route> onRouteUpdated;
  final ValueChanged<bool> onTrackingStateChanged;
  final VoidCallback onRetrySave;

  const _WorkoutTabBody({
    required this.gpsDataSource,
    required this.backgroundMode,
    required this.isBackgroundServiceActive,
    required this.isRouteTracking,
    required this.hasSavedCurrentSession,
    required this.pendingRetrySession,
    required this.pendingSaveError,
    required this.onBackgroundModeChanged,
    required this.onManualStartSensors,
    required this.onManualStopSensors,
    required this.onTrackingStarted,
    required this.onTrackingFinished,
    required this.onRouteUpdated,
    required this.onTrackingStateChanged,
    required this.onRetrySave,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasRetryPending =
        pendingRetrySession != null && pendingSaveError != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BackgroundModeCard(
            mode: backgroundMode,
            isBackgroundServiceActive: isBackgroundServiceActive,
            isRouteTracking: isRouteTracking,
            onModeChanged: onBackgroundModeChanged,
          ),
          const SizedBox(height: 14),
          StepCounterWidget(
            onManualStartSensors: onManualStartSensors,
            onManualStopSensors: onManualStopSensors,
          ),
          const SizedBox(height: 14),
          RouteMapWidget(
            gpsDataSource: gpsDataSource,
            onTrackingStarted: onTrackingStarted,
            onTrackingFinished: onTrackingFinished,
            onRouteUpdated: onRouteUpdated,
            onTrackingStateChanged: onTrackingStateChanged,
          ),
          const SizedBox(height: 14),
          BlocBuilder<HistoryBloc, HistoryState>(
            buildWhen: (HistoryState prev, HistoryState curr) =>
                prev.isSubmitting != curr.isSubmitting,
            builder: (BuildContext context, HistoryState historyState) {
              final bool isSaving = historyState.isSubmitting;
              final bool canRetry = hasRetryPending && !isSaving;

              final String subtitle;
              final String buttonLabel;
              final IconData buttonIcon;

              if (isSaving) {
                subtitle =
                    'Sincronizando tu sesión con el historial en la nube...';
                buttonLabel = 'Guardando sesión...';
                buttonIcon = Icons.cloud_upload_outlined;
              } else if (hasRetryPending) {
                final WorkoutSession pending = pendingRetrySession!;
                subtitle = '$pendingSaveError\n'
                    '${pending.activityType.label} · Pasos: ${pending.steps} · '
                    'Distancia: ${pending.distanceKm.toStringAsFixed(2)} km · '
                    'Calorías: ${pending.calories.toStringAsFixed(0)} kcal';
                buttonLabel = 'Reintentar guardar sesión';
                buttonIcon = Icons.refresh;
              } else if (hasSavedCurrentSession) {
                subtitle =
                    'La última sesión se guardó automáticamente al finalizar el recorrido.';
                buttonLabel = 'Sesión guardada';
                buttonIcon = Icons.check_circle_outline;
              } else {
                subtitle =
                    'Al finalizar un recorrido, la sesión se guarda automáticamente. '
                    'Si no hay conexión, podrás reintentar desde aquí.';
                buttonLabel = 'Guardar Sesión';
                buttonIcon = Icons.cloud_done_outlined;
              }

              final Color cardColor = hasRetryPending
                  ? AppColors.flareTint
                  : hasSavedCurrentSession
                      ? AppColors.evergreenTint
                      : AppColors.surfaceElevated;
              final Color borderColor = hasRetryPending
                  ? AppColors.flare
                  : hasSavedCurrentSession
                      ? AppColors.evergreenBorder
                      : AppColors.outline;
              final Color badgeBg = hasRetryPending
                  ? AppColors.flare
                  : AppColors.evergreen;
              final Color badgeFg = hasRetryPending
                  ? AppColors.pureWhite
                  : AppColors.ivory;
              final Color titleColor = hasRetryPending
                  ? AppColors.flareDeep
                  : AppColors.evergreen;
              final Color bodyColor = hasRetryPending
                  ? AppColors.flareDeep
                  : AppColors.evergreenMuted;

              return Card(
                key: const Key('save_session_status_card'),
                elevation: 0,
                margin: EdgeInsets.zero,
                color: cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: borderColor,
                    width: hasRetryPending ? 1.5 : 1.0,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              hasRetryPending
                                  ? Icons.cloud_off_rounded
                                  : hasSavedCurrentSession
                                      ? Icons.cloud_done_rounded
                                      : Icons.cloud_upload_outlined,
                              color: badgeFg,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              hasRetryPending
                                  ? 'Sin conexión · Pendiente de guardar'
                                  : 'Guardado Automático',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: titleColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        subtitle,
                        style: AppTheme.tabular(
                          textTheme.bodySmall?.copyWith(
                            color: bodyColor,
                            height: 1.4,
                            fontWeight: hasRetryPending
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TactilePressScale(
                        enabled: canRetry,
                        child: FilledButton.icon(
                          key: const Key('finish_and_save_session_button'),
                          onPressed: canRetry ? onRetrySave : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: hasRetryPending
                                ? AppColors.flare
                                : AppColors.evergreen,
                            foregroundColor: hasRetryPending
                                ? AppColors.pureWhite
                                : AppColors.ivory,
                            disabledBackgroundColor: hasSavedCurrentSession
                                ? AppColors.evergreen.withValues(alpha: 0.14)
                                : AppColors.surfaceContainer,
                            disabledForegroundColor: hasSavedCurrentSession
                                ? AppColors.evergreen
                                : AppColors.evergreenMuted,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: AppColors.evergreen,
                                  ),
                                )
                              : Icon(buttonIcon, size: 19),
                          label: Text(
                            buttonLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
