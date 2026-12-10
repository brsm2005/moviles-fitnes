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
import '../../../steps/presentation/widgets/activity_monitor_widget.dart';
import '../../../tracking/data/datasources/gps_datasource.dart';
import '../../../tracking/domain/entities/route.dart' as tracking;
import '../../../tracking/presentation/widgets/route_map_widget.dart';

/// Pantalla principal autenticada con pestañas de Actividad en vivo e Historial.
class HomePage extends StatefulWidget {
  final ActivityBloc? activityBloc;
  final HistoryBloc? historyBloc;
  final GpsDataSource? gpsDataSource;
  final int initialTabIndex;

  const HomePage({
    super.key,
    this.activityBloc,
    this.historyBloc,
    this.gpsDataSource,
    this.initialTabIndex = 0,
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

  tracking.Route _currentRoute = const tracking.Route();
  int _routeResetNonce = 0;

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

  void _finishAndSaveSession(ActivityState activityState) {
    final DateTime now = DateTime.now();

    if (activityState.isMonitoring) {
      _activityBloc.add(const StopActivityMonitoring());
    }

    final int gpsDurationSeconds = _currentRoute.duration.inSeconds;
    final int routeStartElapsedSeconds = _currentRoute.startTime != null
        ? max(0, now.difference(_currentRoute.startTime!).inSeconds)
        : 0;
    final int sensorDurationSeconds = activityState.sessionStartedAt != null
        ? max(0, now.difference(activityState.sessionStartedAt!).inSeconds)
        : 0;
    final int totalDurationSeconds = max(
      max(gpsDurationSeconds, routeStartElapsedSeconds),
      sensorDurationSeconds,
    );

    final double routeCalories = _currentRoute.estimatedCalories;
    final double stepCalories = activityState.stepData.estimatedCalories;
    final double totalCalories =
        routeCalories > 0 ? max(routeCalories, stepCalories) : stepCalories;

    final WorkoutSession session = WorkoutSession(
      activityType: activityState.inferredWorkoutActivityType,
      steps: activityState.stepData.stepCount,
      distanceKm: _currentRoute.distanceKm,
      durationSeconds: totalDurationSeconds,
      calories: totalCalories,
      fallsDetected: activityState.fallsDetected,
      createdAt: now,
    );

    _historyBloc.add(CreateWorkoutSession(session));
  }

  void _resetActiveWorkout() {
    _activityBloc.add(const ResetActivitySession());
    setState(() {
      _currentRoute = const tracking.Route();
      _routeResetNonce += 1;
    });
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
            previous.lastCreatedSession != current.lastCreatedSession &&
            current.lastCreatedSession != null,
        listener: (BuildContext context, HistoryState state) {
          _resetActiveWorkout();
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  state.successMessage ?? 'Sesión guardada en el historial.',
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
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              _currentIndex == 0 ? 'Fitness Tracker' : 'Historial de Actividad',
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
                routeResetNonce: _routeResetNonce,
                gpsDataSource: _gpsDataSource,
                currentRoute: _currentRoute,
                onRouteUpdated: (tracking.Route updatedRoute) {
                  setState(() {
                    _currentRoute = updatedRoute;
                  });
                },
                onFinishAndSave: _finishAndSaveSession,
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
                label: 'Actividad',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: 'Historial',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutTabBody extends StatelessWidget {
  final int routeResetNonce;
  final GpsDataSource gpsDataSource;
  final tracking.Route currentRoute;
  final ValueChanged<tracking.Route> onRouteUpdated;
  final ValueChanged<ActivityState> onFinishAndSave;

  const _WorkoutTabBody({
    required this.routeResetNonce,
    required this.gpsDataSource,
    required this.currentRoute,
    required this.onRouteUpdated,
    required this.onFinishAndSave,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ActivityMonitorWidget(),
          const SizedBox(height: 14),
          RouteMapWidget(
            key: ValueKey<int>(routeResetNonce),
            gpsDataSource: gpsDataSource,
            onRouteUpdated: onRouteUpdated,
          ),
          const SizedBox(height: 14),
          BlocBuilder<ActivityBloc, ActivityState>(
            builder: (BuildContext context, ActivityState activityState) {
              return BlocBuilder<HistoryBloc, HistoryState>(
                builder: (BuildContext context, HistoryState historyState) {
                  final bool isSaving = historyState.isSubmitting;
                  final double calories = currentRoute.estimatedCalories > 0
                      ? max(
                          currentRoute.estimatedCalories,
                          activityState.stepData.estimatedCalories,
                        )
                      : activityState.stepData.estimatedCalories;

                  return Card(
                    elevation: 0,
                    color: colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.cloud_upload_outlined,
                                color: colorScheme.primary,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Guardar en Historial',
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Chip(
                                label: Text(
                                  activityState
                                      .inferredWorkoutActivityType.label,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Pasos: ${activityState.stepData.stepCount} · '
                            'Distancia: ${currentRoute.distanceKm.toStringAsFixed(2)} km · '
                            'Calorías: ${calories.toStringAsFixed(0)} kcal · '
                            'Caídas: ${activityState.fallsDetected}',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            key: const Key('finish_and_save_session_button'),
                            onPressed: isSaving
                                ? null
                                : () => onFinishAndSave(activityState),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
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
                                : const Icon(Icons.check_circle_outline),
                            label: Text(
                              isSaving
                                  ? 'Guardando sesión...'
                                  : 'Finalizar y Guardar Sesión',
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
