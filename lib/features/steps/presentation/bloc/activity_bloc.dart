import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/emergency_contact_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../domain/entities/step_data.dart';
import '../../domain/repositories/sensor_repository.dart';
import 'activity_event.dart';
import 'activity_state.dart';

/// BLoC que orquesta la escucha del acelerómetro, la síntesis de voz ([TtsService])
/// ante cambios de actividad estables y el ciclo completo de alertas por caída
/// (temporizadores de 15 s + 10 s, pitidos al 100% de volumen, voz urgente,
/// SMS SOS automático y apertura del 911), funcionando tanto en primer plano
/// como en segundo plano.
class ActivityBloc extends Bloc<ActivityEvent, ActivityState> {
  static const Duration defaultFallTimeout = Duration(seconds: 15);
  static const Duration defaultFallDialerDelay = Duration(seconds: 10);
  static const Duration defaultFallBeepStartDelay = Duration(seconds: 3);
  static const Duration defaultFallBeepInterval = Duration(seconds: 1);
  static final Uri emergencyDialerUri = Uri(scheme: 'tel', path: '911');

  static const MethodChannel _alertToneChannel = MethodChannel(
    'com.tuinstituto.fitness_tracker/alert_tone',
  );
  static const MethodChannel _emergencyContactChannel = MethodChannel(
    'com.tuinstituto.fitness_tracker/emergency_contact',
  );

  final SensorRepository _sensorRepository;
  final TtsService _ttsService;
  final EmergencyContactService? _emergencyContactService;
  final Duration fallTimeoutDuration;
  final Duration fallEmergencyDialerDelay;
  final Duration fallBeepStartDelay;
  final Duration fallBeepInterval;
  final Future<void> Function()? _onBeep;
  final Future<void> Function()? _onStopBeep;
  final Future<bool> Function(Uri uri)? _emergencyDialerLauncher;
  final Future<EmergencySmsResult> Function(
    EmergencyContact contact,
    String message,
  )? _emergencySmsSender;

  StreamSubscription<StepData>? _sensorSubscription;
  Timer? _fallEscalationTimer;
  Timer? _fallCountdownTimer;
  Timer? _fallBeepStartTimer;
  Timer? _fallBeepIntervalTimer;
  Timer? _fallDialerTimer;
  Timer? _fallDialerCountdownTimer;

  ActivityBloc({
    required this._sensorRepository,
    required this._ttsService,
    this._emergencyContactService,
    this.fallTimeoutDuration = defaultFallTimeout,
    this.fallEmergencyDialerDelay = defaultFallDialerDelay,
    this.fallBeepStartDelay = defaultFallBeepStartDelay,
    this.fallBeepInterval = defaultFallBeepInterval,
    this._onBeep,
    this._onStopBeep,
    this._emergencyDialerLauncher,
    this._emergencySmsSender,
  }) : super(
          ActivityState(
            fallRemainingSeconds: fallTimeoutDuration.inSeconds,
            fallDialerRemainingSeconds: fallEmergencyDialerDelay.inSeconds,
          ),
        ) {
    on<StartActivityMonitoring>(_onStartMonitoring);
    on<StopActivityMonitoring>(_onStopMonitoring);
    on<ResetActivitySession>(_onResetSession);
    on<StepDataReceived>(_onStepDataReceived);
    on<FallAcknowledged>(_onFallAcknowledged);
    on<FallAlertEscalated>(_onFallAlertEscalated);
    on<FallCountdownTicked>(_onFallCountdownTicked);
    on<FallDialerCountdownTicked>(_onFallDialerCountdownTicked);
    on<FallEmergencyExecutionRequested>(_onFallEmergencyExecutionRequested);
    on<SimulateFallRequested>(_onSimulateFallRequested);
    on<SensorErrorOccurred>(_onSensorError);
  }

  static Future<void> _defaultPlayBeep() async {
    try {
      await _alertToneChannel.invokeMethod<bool>(
        'playBeep',
        <String, dynamic>{'durationMs': 260},
      );
    } on MissingPluginException {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {
        // Ignorar en entornos sin soporte de sonido del sistema.
      }
    } catch (_) {
      // No interrumpir la alerta por un error puntual de audio.
    }
  }

  static Future<void> _defaultStopBeep() async {
    try {
      await _alertToneChannel.invokeMethod<bool>('stopBeep');
    } catch (_) {
      // Ignorar en entornos sin canal nativo.
    }
  }

  static Future<bool> _defaultLaunchEmergencyDialer(Uri uri) async {
    try {
      final bool? opened = await _emergencyContactChannel.invokeMethod<bool>(
        'openDialer',
        <String, dynamic>{'number': uri.path},
      );
      if (opened == true) return true;
    } on MissingPluginException {
      // Continuar con respaldo multiplataforma.
    } catch (_) {
      // Intentar respaldo con url_launcher.
    }

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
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
    emit(state.copyWith(isMonitoring: false));
    await subscription?.cancel();
    unawaited(_ttsService.stop());
  }

  Future<void> _onResetSession(
    ResetActivitySession event,
    Emitter<ActivityState> emit,
  ) async {
    _cancelAllFallTimers();
    final StreamSubscription<StepData>? subscription = _sensorSubscription;
    _sensorSubscription = null;
    await subscription?.cancel();
    await _ttsService.stop();
    await _ttsService.restoreAlertVolume();
    _sensorRepository.resetSensors();
    _ttsService.resetLastAnnouncedActivity(ActivityType.stationary);

    emit(
      ActivityState(
        fallRemainingSeconds: fallTimeoutDuration.inSeconds,
        fallDialerRemainingSeconds: fallEmergencyDialerDelay.inSeconds,
      ),
    );
  }

  Future<void> _onStepDataReceived(
    StepDataReceived event,
    Emitter<ActivityState> emit,
  ) async {
    final StepData data = event.stepData;

    if (data.activityType == ActivityType.fall) {
      if (!state.fallAlertActive) {
        await _activateFallAlertSequence(stepData: data, emit: emit);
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

  Future<void> _activateFallAlertSequence({
    required StepData stepData,
    required Emitter<ActivityState> emit,
  }) async {
    _cancelAllFallTimers();
    final int initialSeconds = fallTimeoutDuration.inSeconds;
    final int dialerSeconds = fallEmergencyDialerDelay.inSeconds;

    emit(
      state.copyWith(
        stepData: stepData,
        fallAlertActive: true,
        fallAlertUrgent: false,
        fallRemainingSeconds: initialSeconds,
        fallDialerRemainingSeconds: dialerSeconds,
        fallEmergencyTriggered: false,
        fallSmsSending: false,
        clearFallSmsResult: true,
        fallsDetected: state.fallsDetected + 1,
        clearError: true,
      ),
    );

    _startInitialFallTimers(initialSeconds);
    await _ttsService.announceFallAlert();
  }

  void _startInitialFallTimers(int initialSeconds) {
    _fallEscalationTimer?.cancel();
    _fallCountdownTimer?.cancel();
    _stopFallBeepTimers();

    _fallEscalationTimer = Timer(fallTimeoutDuration, () {
      if (!isClosed) {
        add(const FallAlertEscalated());
      }
    });

    if (fallBeepStartDelay < fallTimeoutDuration) {
      _fallBeepStartTimer = Timer(fallBeepStartDelay, _startPeriodicBeep);
    }

    int remaining = initialSeconds;
    if (remaining > 0) {
      _fallCountdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (Timer timer) {
          if (isClosed || !state.fallAlertActive || state.fallAlertUrgent) {
            timer.cancel();
            return;
          }
          if (remaining > 1) {
            remaining -= 1;
            add(FallCountdownTicked(remaining));
          } else {
            remaining = 0;
            add(const FallCountdownTicked(0));
            timer.cancel();
          }
        },
      );
    }
  }

  void _startPeriodicBeep() {
    if (isClosed || !state.fallAlertActive || state.fallAlertUrgent) return;
    _triggerBeep();
    _fallBeepIntervalTimer?.cancel();
    _fallBeepIntervalTimer = Timer.periodic(fallBeepInterval, (Timer timer) {
      if (isClosed || !state.fallAlertActive || state.fallAlertUrgent) {
        timer.cancel();
        return;
      }
      _triggerBeep();
    });
  }

  void _triggerBeep() {
    final Future<void> Function() player = _onBeep ?? _defaultPlayBeep;
    unawaited(player());
  }

  void _stopFallBeepTimers() {
    _fallBeepStartTimer?.cancel();
    _fallBeepStartTimer = null;
    _fallBeepIntervalTimer?.cancel();
    _fallBeepIntervalTimer = null;
    final Future<void> Function() stopper = _onStopBeep ?? _defaultStopBeep;
    unawaited(stopper());
  }

  void _startEmergencyDialerTimers(int dialerSeconds) {
    _fallDialerTimer?.cancel();
    _fallDialerCountdownTimer?.cancel();

    _fallDialerTimer = Timer(fallEmergencyDialerDelay, () {
      if (!isClosed) {
        add(const FallEmergencyExecutionRequested());
      }
    });

    int remaining = dialerSeconds;
    if (remaining > 0) {
      _fallDialerCountdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (Timer timer) {
          if (isClosed ||
              !state.fallAlertActive ||
              state.fallEmergencyTriggered) {
            timer.cancel();
            return;
          }
          if (remaining > 1) {
            remaining -= 1;
            add(FallDialerCountdownTicked(remaining));
          } else {
            remaining = 0;
            add(const FallDialerCountdownTicked(0));
            timer.cancel();
          }
        },
      );
    }
  }

  void _cancelAllFallTimers() {
    _fallEscalationTimer?.cancel();
    _fallEscalationTimer = null;
    _fallCountdownTimer?.cancel();
    _fallCountdownTimer = null;
    _stopFallBeepTimers();
    _fallDialerTimer?.cancel();
    _fallDialerTimer = null;
    _fallDialerCountdownTimer?.cancel();
    _fallDialerCountdownTimer = null;
  }

  void _onFallCountdownTicked(
    FallCountdownTicked event,
    Emitter<ActivityState> emit,
  ) {
    if (!state.fallAlertActive || state.fallAlertUrgent) return;
    emit(state.copyWith(fallRemainingSeconds: event.remainingSeconds));
  }

  void _onFallDialerCountdownTicked(
    FallDialerCountdownTicked event,
    Emitter<ActivityState> emit,
  ) {
    if (!state.fallAlertActive || state.fallEmergencyTriggered) return;
    emit(state.copyWith(fallDialerRemainingSeconds: event.remainingSeconds));
  }

  Future<void> _onFallAlertEscalated(
    FallAlertEscalated event,
    Emitter<ActivityState> emit,
  ) async {
    if (!state.fallAlertActive || state.fallAlertUrgent) return;

    _fallEscalationTimer?.cancel();
    _fallEscalationTimer = null;
    _fallCountdownTimer?.cancel();
    _fallCountdownTimer = null;
    _stopFallBeepTimers();

    final int dialerSeconds = fallEmergencyDialerDelay.inSeconds;
    emit(
      state.copyWith(
        fallAlertUrgent: true,
        fallRemainingSeconds: 0,
        fallDialerRemainingSeconds: dialerSeconds,
      ),
    );

    _startEmergencyDialerTimers(dialerSeconds);
    await _ttsService.announceUrgentFallAlert();
  }

  Future<void> _onFallEmergencyExecutionRequested(
    FallEmergencyExecutionRequested event,
    Emitter<ActivityState> emit,
  ) async {
    if (!state.fallAlertActive || state.fallEmergencyTriggered) return;

    _fallDialerTimer?.cancel();
    _fallDialerTimer = null;
    _fallDialerCountdownTimer?.cancel();
    _fallDialerCountdownTimer = null;

    final EmergencyContactService contactService =
        _emergencyContactService ?? EmergencyContactService();
    final EmergencyContact? contact = await contactService.loadContact();
    final bool shouldSendSms = contact != null && contact.isValid;

    emit(
      state.copyWith(
        fallEmergencyTriggered: true,
        fallDialerRemainingSeconds: 0,
        fallSmsSending: shouldSendSms,
      ),
    );

    if (shouldSendSms) {
      final Future<EmergencySmsResult> Function(EmergencyContact, String)
          sender = _emergencySmsSender ??
              (EmergencyContact c, String msg) =>
                  contactService.sendAutomaticFallSms(c, message: msg);
      final EmergencySmsResult result = await sender(
        contact,
        EmergencyContactService.defaultFallSmsMessage,
      );
      if (!isClosed && state.fallAlertActive) {
        emit(
          state.copyWith(
            fallSmsSending: false,
            fallSmsResult: result,
          ),
        );
      }
    }

    final Future<bool> Function(Uri) launcher =
        _emergencyDialerLauncher ?? _defaultLaunchEmergencyDialer;
    await launcher(emergencyDialerUri);
  }

  Future<void> _onFallAcknowledged(
    FallAcknowledged event,
    Emitter<ActivityState> emit,
  ) async {
    _cancelAllFallTimers();
    _sensorRepository.acknowledgeFall();

    emit(
      state.copyWith(
        fallAlertActive: false,
        fallAlertUrgent: false,
        fallRemainingSeconds: fallTimeoutDuration.inSeconds,
        fallDialerRemainingSeconds: fallEmergencyDialerDelay.inSeconds,
        fallEmergencyTriggered: false,
        fallSmsSending: false,
        clearFallSmsResult: true,
        stepData: state.stepData.copyWith(
          activityType: state.lastConfirmedActivity,
        ),
      ),
    );

    unawaited(_ttsService.stop());
    unawaited(_ttsService.restoreAlertVolume());
  }

  /// Dispara el mismo flujo de alerta de caída que el acelerómetro real,
  /// restringido únicamente al modo debug para facilitar pruebas.
  Future<void> _onSimulateFallRequested(
    SimulateFallRequested event,
    Emitter<ActivityState> emit,
  ) async {
    if (!kDebugMode || state.fallAlertActive) return;

    await _ttsService.initialize();
    await _activateFallAlertSequence(
      stepData: state.stepData.copyWith(
        activityType: ActivityType.fall,
        magnitude: 28.5,
      ),
      emit: emit,
    );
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
    _cancelAllFallTimers();
    final StreamSubscription<StepData>? subscription = _sensorSubscription;
    _sensorSubscription = null;
    await subscription?.cancel();
    await _ttsService.stop();
    await _ttsService.restoreAlertVolume();
    return super.close();
  }
}
