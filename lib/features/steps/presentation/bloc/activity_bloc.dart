import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/tts_service.dart';
import '../../domain/entities/step_data.dart';
import '../../domain/repositories/sensor_repository.dart';
import 'activity_event.dart';
import 'activity_state.dart';

/// BLoC que orquesta la escucha del acelerómetro, la síntesis de voz ([TtsService])
/// ante cambios de actividad estables y la activación de alertas por caída.
class ActivityBloc extends Bloc<ActivityEvent, ActivityState> {
  final SensorRepository _sensorRepository;
  final TtsService _ttsService;

  StreamSubscription<StepData>? _sensorSubscription;

  ActivityBloc({
    required this._sensorRepository,
    required this._ttsService,
  }) : super(const ActivityState()) {
    on<StartActivityMonitoring>(_onStartMonitoring);
    on<StopActivityMonitoring>(_onStopMonitoring);
    on<ResetActivitySession>(_onResetSession);
    on<StepDataReceived>(_onStepDataReceived);
    on<FallAcknowledged>(_onFallAcknowledged);
    on<FallAlertEscalated>(_onFallAlertEscalated);
    on<SimulateFallRequested>(_onSimulateFallRequested);
    on<SensorErrorOccurred>(_onSensorError);
  }

  Future<void> _onStartMonitoring(
    StartActivityMonitoring event,
    Emitter<ActivityState> emit,
  ) async {
    if (state.isMonitoring) return;

    await _sensorSubscription?.cancel();
    _sensorSubscription = null;

    await _ttsService.initialize();
    // Establecer el estado inicial como ya conocido para anunciar solo cambios reales.
    _ttsService.resetLastAnnouncedActivity(state.lastConfirmedActivity);

    emit(
      state.copyWith(
        isMonitoring: true,
        sessionStartedAt: state.sessionStartedAt ?? DateTime.now(),
        clearError: true,
      ),
    );

    _sensorSubscription = _sensorRepository.watchStepData().listen(
      (StepData data) {
        add(StepDataReceived(data));
      },
      onError: (Object error) {
        if (error is MissingPluginException) {
          add(const StopActivityMonitoring());
          return;
        }
        add(SensorErrorOccurred('Error en el acelerómetro: $error'));
      },
    );
  }

  Future<void> _onStopMonitoring(
    StopActivityMonitoring event,
    Emitter<ActivityState> emit,
  ) async {
    final StreamSubscription<StepData>? subscription = _sensorSubscription;
    _sensorSubscription = null;
    await subscription?.cancel();
    await _ttsService.stop();

    emit(state.copyWith(isMonitoring: false));
  }

  Future<void> _onResetSession(
    ResetActivitySession event,
    Emitter<ActivityState> emit,
  ) async {
    final StreamSubscription<StepData>? subscription = _sensorSubscription;
    _sensorSubscription = null;
    await subscription?.cancel();
    await _ttsService.stop();
    _sensorRepository.resetSensors();
    _ttsService.resetLastAnnouncedActivity(ActivityType.stationary);

    emit(const ActivityState());
  }

  Future<void> _onStepDataReceived(
    StepDataReceived event,
    Emitter<ActivityState> emit,
  ) async {
    final StepData data = event.stepData;

    if (data.activityType == ActivityType.fall) {
      if (!state.fallAlertActive) {
        emit(
          state.copyWith(
            stepData: data,
            fallAlertActive: true,
            fallAlertUrgent: false,
            fallsDetected: state.fallsDetected + 1,
            clearError: true,
          ),
        );
        await _ttsService.announceFallAlert();
      }
      return;
    }

    final bool activityChanged =
        data.activityType != state.lastConfirmedActivity;
    final bool walked =
        state.hasWalked || data.activityType == ActivityType.walking;
    final bool ran = state.hasRun || data.activityType == ActivityType.running;

    emit(
      state.copyWith(
        stepData: data,
        lastConfirmedActivity: data.activityType,
        hasWalked: walked,
        hasRun: ran,
        clearError: true,
      ),
    );

    if (activityChanged && !state.fallAlertActive) {
      await _ttsService.announceActivityChange(data.activityType);
    }
  }

  Future<void> _onFallAcknowledged(
    FallAcknowledged event,
    Emitter<ActivityState> emit,
  ) async {
    await _ttsService.stop();
    _sensorRepository.acknowledgeFall();

    emit(
      state.copyWith(
        fallAlertActive: false,
        fallAlertUrgent: false,
        stepData: state.stepData.copyWith(
          activityType: state.lastConfirmedActivity,
        ),
      ),
    );
  }

  void _onFallAlertEscalated(
    FallAlertEscalated event,
    Emitter<ActivityState> emit,
  ) {
    if (!state.fallAlertActive) return;
    emit(state.copyWith(fallAlertUrgent: true));
  }

  /// Dispara el mismo flujo de alerta de caída que el acelerómetro real,
  /// restringido únicamente al modo debug para facilitar pruebas.
  Future<void> _onSimulateFallRequested(
    SimulateFallRequested event,
    Emitter<ActivityState> emit,
  ) async {
    if (!kDebugMode || state.fallAlertActive) return;

    await _ttsService.initialize();

    emit(
      state.copyWith(
        stepData: state.stepData.copyWith(
          activityType: ActivityType.fall,
          magnitude: 28.5,
        ),
        fallAlertActive: true,
        fallAlertUrgent: false,
        fallsDetected: state.fallsDetected + 1,
        clearError: true,
      ),
    );

    await _ttsService.announceFallAlert();
  }

  Future<void> _onSensorError(
    SensorErrorOccurred event,
    Emitter<ActivityState> emit,
  ) async {
    await _sensorSubscription?.cancel();
    _sensorSubscription = null;

    emit(
      state.copyWith(
        isMonitoring: false,
        errorMessage: event.message,
      ),
    );
  }

  @override
  Future<void> close() async {
    final StreamSubscription<StepData>? subscription = _sensorSubscription;
    _sensorSubscription = null;
    await subscription?.cancel();
    await _ttsService.stop();
    return super.close();
  }
}
