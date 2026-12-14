import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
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
    unawaited(HapticFeedback.mediumImpact());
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
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasRetryPending =
        pendingRetrySession != null && pendingSaveError != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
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
                subtitle =
                    'Sincronizando tu sesión con el historial en la nube...';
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
