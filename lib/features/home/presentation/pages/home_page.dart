import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/injection_container.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../history/domain/entities/workout_session.dart';
import '../../../history/presentation/bloc/history_bloc.dart';
import '../../../history/presentation/bloc/history_event.dart';
import '../../../history/presentation/bloc/history_state.dart';
import '../../../history/presentation/pages/history_page.dart';
import '../../../steps/presentation/bloc/activity_bloc.dart';
import '../../../steps/presentation/bloc/activity_event.dart';
import '../../../steps/presentation/bloc/activity_state.dart';
import '../../../steps/presentation/widgets/step_counter_widget.dart';
import '../../../tracking/data/datasources/gps_datasource.dart';
import '../../../tracking/domain/entities/route.dart' as tracking;
import '../../../tracking/presentation/widgets/route_map_widget.dart';

/// Pantalla principal autenticada con pestañas de Actividad en vivo e Historial.
class HomePage extends StatefulWidget {
  final ActivityBloc? activityBloc;
  final HistoryBloc? historyBloc;
  final GpsDataSource? gpsDataSource;
  final int initialTabIndex;
  final bool autoStartSensors;

  const HomePage({
    super.key,
    this.activityBloc,
    this.historyBloc,
    this.gpsDataSource,
    this.initialTabIndex = 0,
    this.autoStartSensors = true,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late int _currentIndex;
  late final ActivityBloc _activityBloc;
  late final HistoryBloc _historyBloc;
  late final GpsDataSource _gpsDataSource;
  late final bool _ownsActivityBloc;
  late final bool _ownsHistoryBloc;

  bool _hasSavedCurrentSession = false;
  WorkoutSession? _pendingRetrySession;
  String? _pendingSaveError;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTabIndex;

    if (widget.activityBloc != null) {
      _activityBloc = widget.activityBloc!;
      _ownsActivityBloc = false;
    } else {
      _activityBloc = sl<ActivityBloc>();
      _ownsActivityBloc = true;
    }

    if (widget.historyBloc != null) {
      _historyBloc = widget.historyBloc!;
      _ownsHistoryBloc = false;
    } else {
      _historyBloc = sl<HistoryBloc>();
      _ownsHistoryBloc = true;
    }

    _gpsDataSource = widget.gpsDataSource ?? sl<GpsDataSource>();

    // Activar sensores automáticamente al entrar a la app para que queden
    // activos durante el uso (el usuario también puede detenerlos o iniciarlos
    // manualmente en cualquier momento).
    if (widget.autoStartSensors && !_activityBloc.state.isMonitoring) {
      _activityBloc.add(const StartActivityMonitoring());
    }
  }

  @override
  void dispose() {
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
    setState(() {
      _pendingSaveError = null;
    });
    _historyBloc.add(CreateWorkoutSession(pending));
  }

  void _handleRouteStarted() {
    if (_hasSavedCurrentSession) {
      setState(() {
        _hasSavedCurrentSession = false;
      });
      _activityBloc.add(const ResetActivitySession());
      _activityBloc.add(const StartActivityMonitoring());
      return;
    }
    if (!_activityBloc.state.isMonitoring) {
      _activityBloc.add(const StartActivityMonitoring());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return MultiBlocProvider(
      providers: [
        BlocProvider<ActivityBloc>.value(value: _activityBloc),
        BlocProvider<HistoryBloc>.value(value: _historyBloc),
      ],
      child: BlocListener<HistoryBloc, HistoryState>(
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
                  backgroundColor: colorScheme.primary,
                  action: _currentIndex == 0
                      ? SnackBarAction(
                          label: 'Ver historial',
                          textColor: colorScheme.onPrimary,
                          onPressed: () {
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
                  backgroundColor: colorScheme.error,
                ),
              );
            _historyBloc.add(const ClearHistoryFeedback());
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              _currentIndex == 0 ? 'Actividad en Vivo' : 'Historial BaaS',
            ),
            actions: [
              if (_currentIndex == 1)
                IconButton(
                  tooltip: 'Actualizar historial',
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    _historyBloc.add(const LoadWorkoutHistory());
                  },
                ),
              IconButton(
                tooltip: 'Cerrar sesión',
                icon: const Icon(Icons.logout),
                onPressed: () {
                  context.read<AuthBloc>().add(const LogoutRequested());
                },
              ),
            ],
          ),
          body: IndexedStack(
            index: _currentIndex,
            children: [
              _WorkoutTabBody(
                gpsDataSource: _gpsDataSource,
                hasSavedCurrentSession: _hasSavedCurrentSession,
                pendingRetrySession: _pendingRetrySession,
                pendingSaveError: _pendingSaveError,
                onTrackingStarted: _handleRouteStarted,
                onTrackingFinished: _saveFinishedRouteSession,
                onRetrySave: _retryPendingSessionSave,
              ),
              const HistoryPage(
                autoLoad: false,
                showCreateFeedback: false,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (int index) {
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
                icon: Icon(Icons.directions_run_outlined),
                selectedIcon: Icon(Icons.directions_run),
                label: 'Actividad en Vivo',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: 'Historial BaaS',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutTabBody extends StatelessWidget {
  final GpsDataSource gpsDataSource;
  final bool hasSavedCurrentSession;
  final WorkoutSession? pendingRetrySession;
  final String? pendingSaveError;
  final VoidCallback onTrackingStarted;
  final ValueChanged<tracking.Route> onTrackingFinished;
  final VoidCallback onRetrySave;

  const _WorkoutTabBody({
    required this.gpsDataSource,
    required this.hasSavedCurrentSession,
    required this.pendingRetrySession,
    required this.pendingSaveError,
    required this.onTrackingStarted,
    required this.onTrackingFinished,
    required this.onRetrySave,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasRetryPending =
        pendingRetrySession != null && pendingSaveError != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StepCounterWidget(),
          const SizedBox(height: 14),
          RouteMapWidget(
            gpsDataSource: gpsDataSource,
            onTrackingStarted: onTrackingStarted,
            onTrackingFinished: onTrackingFinished,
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
                subtitle = 'Sincronizando tu sesión con el historial en la nube...';
                buttonLabel = 'Guardando sesión...';
                buttonIcon = Icons.cloud_upload_outlined;
              } else if (hasRetryPending) {
                final WorkoutSession pending = pendingRetrySession!;
                subtitle =
                    '$pendingSaveError\n'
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

              return Card(
                key: const Key('save_session_status_card'),
                elevation: 0,
                color: hasRetryPending
                    ? colorScheme.errorContainer.withValues(alpha: 0.45)
                    : colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: hasRetryPending
                        ? colorScheme.error.withValues(alpha: 0.5)
                        : colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            hasRetryPending
                                ? Icons.cloud_off_rounded
                                : Icons.cloud_upload_outlined,
                            color: hasRetryPending
                                ? colorScheme.error
                                : colorScheme.primary,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasRetryPending
                                  ? 'Sin conexión · Pendiente de guardar'
                                  : 'Guardado Automático',
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: hasRetryPending
                                    ? colorScheme.onErrorContainer
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        style: textTheme.bodySmall?.copyWith(
                          color: hasRetryPending
                              ? colorScheme.onErrorContainer
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const Key('finish_and_save_session_button'),
                        onPressed: canRetry ? onRetrySave : null,
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              hasRetryPending ? colorScheme.error : null,
                          foregroundColor:
                              hasRetryPending ? colorScheme.onError : null,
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
                                ),
                              )
                            : Icon(buttonIcon),
                        label: Text(buttonLabel),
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
