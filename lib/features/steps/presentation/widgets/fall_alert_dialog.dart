import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/emergency_contact_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
import '../bloc/activity_bloc.dart';
import '../bloc/activity_state.dart';

/// Función que abre el marcador telefónico predeterminado con el [uri] (`tel:911`)
/// sin iniciar la llamada automáticamente.
typedef EmergencyDialerLauncher = Future<bool> Function(Uri uri);

/// Función que reproduce un pitido breve de alerta.
typedef AlertBeepPlayer = Future<void> Function();

/// Función que dispara el envío automático del SMS de emergencia al [contact].
typedef EmergencySmsSender = Future<EmergencySmsResult> Function(
  EmergencyContact contact,
  String message,
);

const MethodChannel _alertToneChannel = MethodChannel(
  'com.tuinstituto.fitness_tracker/alert_tone',
);

const MethodChannel _emergencyContactChannel = MethodChannel(
  'com.tuinstituto.fitness_tracker/emergency_contact',
);

Future<void> _defaultPlayAlertBeep() async {
  try {
    await _alertToneChannel.invokeMethod<bool>(
      'playBeep',
      <String, dynamic>{'durationMs': 220},
    );
  } on MissingPluginException {
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {
      // Ignorar en entornos sin soporte de sonido del sistema.
    }
  } catch (_) {
    // Evitar interrumpir la alerta por un fallo de audio.
  }
}

Future<void> _defaultStopAlertBeep() async {
  try {
    await _alertToneChannel.invokeMethod<bool>('stopBeep');
  } catch (_) {
    // Ignorar en entornos sin canal nativo.
  }
}

Future<bool> _defaultLaunchEmergencyDialer(Uri uri) async {
  // En Android, usar Intent.ACTION_DIAL nativo garantiza abrir la app de
  // teléfono predeterminada con el número prellenado sin realizar la llamada.
  try {
    final bool? opened = await _emergencyContactChannel.invokeMethod<bool>(
      'openDialer',
      <String, dynamic>{'number': uri.path},
    );
    if (opened == true) return true;
  } on MissingPluginException {
    // Continuar con el respaldo multiplataforma (iOS/otros).
  } catch (_) {
    // Intentar respaldo con url_launcher.
  }

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Abre un [AlertDialog] no descartable (`barrierDismissible: false` y
/// `PopScope(canPop: false)`) al detectarse una caída.
Future<bool?> showFallAlertDialog(
  BuildContext context, {
  ActivityBloc? activityBloc,
  TtsService? ttsService,
  EmergencyContact? emergencyContact,
  EmergencyContactService? emergencyContactService,
  Duration timeoutDuration = FallAlertDialog.defaultTimeoutDuration,
  Duration emergencyDialerDelay = FallAlertDialog.defaultEmergencyDialerDelay,
  Duration beepStartDelay = FallAlertDialog.defaultBeepStartDelay,
  Duration beepInterval = FallAlertDialog.defaultBeepInterval,
  bool speakInitialAlert = true,
  VoidCallback? onConfirmedOk,
  VoidCallback? onEscalated,
  VoidCallback? onEmergencyDialerOpened,
  EmergencyDialerLauncher? emergencyDialerLauncher,
  EmergencySmsSender? emergencySmsSender,
  AlertBeepPlayer? onBeep,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: AppColors.evergreenDeep.withValues(alpha: 0.72),
    builder: (BuildContext dialogContext) {
      return FallAlertDialog(
        activityBloc: activityBloc,
        ttsService: ttsService,
        emergencyContact: emergencyContact,
        emergencyContactService: emergencyContactService,
        timeoutDuration: timeoutDuration,
        emergencyDialerDelay: emergencyDialerDelay,
        beepStartDelay: beepStartDelay,
        beepInterval: beepInterval,
        speakInitialAlert: speakInitialAlert,
        onConfirmedOk: onConfirmedOk,
        onEscalated: onEscalated,
        onEmergencyDialerOpened: onEmergencyDialerOpened,
        emergencyDialerLauncher: emergencyDialerLauncher,
        emergencySmsSender: emergencySmsSender,
        onBeep: onBeep,
      );
    },
  );
}

/// Diálogo modal no descartable de verificación tras detectar una caída.
///
/// - Pregunta `'¿Estás bien?'` con el botón `'Sí, estoy bien'`.
/// - Inicia un [Timer] de 15 segundos con pitidos tras la locución inicial.
/// - Si el usuario no responde en 15 segundos, muestra una alerta urgente,
///   pronuncia el aviso de emergencia y espera 10 segundos adicionales.
/// - Si tras esos 10 segundos extra sigue sin responder:
///   1. Envía automáticamente un SMS nativo en segundo plano al contacto de
///      emergencia configurado (funciona incluso sin internet).
///   2. Abre la app de teléfono predeterminada con el `911` listo en el
///      marcador (sin marcar/llamar).
class FallAlertDialog extends StatefulWidget {
  static const Duration defaultTimeoutDuration = Duration(seconds: 15);
  static const Duration defaultEmergencyDialerDelay = Duration(seconds: 10);

  /// Espera tras la alerta inicial para que termine la locución TTS antes de
  /// iniciar el pitido periódico dentro de los primeros 15 segundos.
  static const Duration defaultBeepStartDelay = Duration(seconds: 3);
  static const Duration defaultBeepInterval = Duration(seconds: 1);

  static const String emergencyNumber = '911';
  static final Uri emergencyDialerUri =
      Uri(scheme: 'tel', path: emergencyNumber);

  static const String dialogTitle = '¿Estás bien?';
  static const String confirmButtonLabel = 'Sí, estoy bien';
  static const String urgentTitle = '¡ALERTA URGENTE! Sin respuesta';
  static const String urgentReinforcementMessage =
      'No has respondido, ¿estás bien? '
      'Si no respondes abriremos el teléfono con el 911 para tu emergencia.';
  static const String dialerOpenedMessage =
      'Se abrió la app de teléfono con el 911 listo en el marcador '
      '(sin iniciar la llamada automáticamente).';

  final ActivityBloc? activityBloc;
  final TtsService? ttsService;
  final EmergencyContact? emergencyContact;
  final EmergencyContactService? emergencyContactService;
  final Duration timeoutDuration;
  final Duration emergencyDialerDelay;
  final Duration beepStartDelay;
  final Duration beepInterval;
  final bool speakInitialAlert;
  final VoidCallback? onConfirmedOk;
  final VoidCallback? onEscalated;
  final VoidCallback? onEmergencyDialerOpened;
  final EmergencyDialerLauncher? emergencyDialerLauncher;
  final EmergencySmsSender? emergencySmsSender;
  final AlertBeepPlayer? onBeep;

  const FallAlertDialog({
    super.key,
    this.activityBloc,
    this.ttsService,
    this.emergencyContact,
    this.emergencyContactService,
    this.timeoutDuration = defaultTimeoutDuration,
    this.emergencyDialerDelay = defaultEmergencyDialerDelay,
    this.beepStartDelay = defaultBeepStartDelay,
    this.beepInterval = defaultBeepInterval,
    this.speakInitialAlert = true,
    this.onConfirmedOk,
    this.onEscalated,
    this.onEmergencyDialerOpened,
    this.emergencyDialerLauncher,
    this.emergencySmsSender,
    this.onBeep,
  });

  @override
  State<FallAlertDialog> createState() => _FallAlertDialogState();
}

class _FallAlertDialogState extends State<FallAlertDialog> {
  Timer? _escalationTimer;
  Timer? _countdownTimer;
  Timer? _beepStartTimer;
  Timer? _beepIntervalTimer;
  Timer? _dialerTimer;
  Timer? _dialerCountdownTimer;

  late int _remainingSeconds;
  late int _dialerRemainingSeconds;
  bool _isUrgent = false;
  bool _dialerOpened = false;
  bool _smsSending = false;
  EmergencySmsResult? _smsResult;

  bool get _isManagedByBloc => widget.activityBloc != null;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.timeoutDuration.inSeconds;
    _dialerRemainingSeconds = widget.emergencyDialerDelay.inSeconds;

    unawaited(HapticFeedback.heavyImpact());

    if (!_isManagedByBloc) {
      if (widget.speakInitialAlert) {
        unawaited(widget.ttsService?.announceFallAlert());
      }
      _startTimers();
    }
  }

  void _startTimers() {
    _escalationTimer?.cancel();
    _countdownTimer?.cancel();
    _stopBeepTimers();

    _escalationTimer = Timer(widget.timeoutDuration, _escalateToUrgent);

    if (widget.beepStartDelay < widget.timeoutDuration) {
      _beepStartTimer = Timer(widget.beepStartDelay, _startPeriodicBeep);
    }

    if (_remainingSeconds > 0) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (!mounted || _isUrgent) {
          t.cancel();
          return;
        }
        setState(() {
          if (_remainingSeconds > 1) {
            _remainingSeconds -= 1;
          } else {
            _remainingSeconds = 0;
            t.cancel();
          }
        });
      });
    }
  }

  void _startPeriodicBeep() {
    if (!mounted || _isUrgent) return;

    _triggerBeep();
    _beepIntervalTimer?.cancel();
    _beepIntervalTimer = Timer.periodic(widget.beepInterval, (Timer t) {
      if (!mounted || _isUrgent) {
        t.cancel();
        return;
      }
      _triggerBeep();
    });
  }

  void _triggerBeep() {
    final AlertBeepPlayer player = widget.onBeep ?? _defaultPlayAlertBeep;
    unawaited(player());
  }

  void _stopBeepTimers() {
    _beepStartTimer?.cancel();
    _beepStartTimer = null;
    _beepIntervalTimer?.cancel();
    _beepIntervalTimer = null;
    if (widget.onBeep == null) {
      unawaited(_defaultStopAlertBeep());
    }
  }

  void _escalateToUrgent() {
    if (!mounted || _isUrgent) return;

    _countdownTimer?.cancel();
    _countdownTimer = null;
    _stopBeepTimers();

    unawaited(HapticFeedback.heavyImpact());

    setState(() {
      _isUrgent = true;
      _remainingSeconds = 0;
      _dialerRemainingSeconds = widget.emergencyDialerDelay.inSeconds;
    });

    unawaited(widget.ttsService?.announceUrgentFallAlert());
    widget.onEscalated?.call();

    _startEmergencyDialerCountdown();
  }

  void _startEmergencyDialerCountdown() {
    _dialerTimer?.cancel();
    _dialerCountdownTimer?.cancel();

    _dialerTimer = Timer(widget.emergencyDialerDelay, _executeEmergencyActions);

    if (_dialerRemainingSeconds > 0) {
      _dialerCountdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (Timer t) {
          if (!mounted || _dialerOpened) {
            t.cancel();
            return;
          }
          setState(() {
            if (_dialerRemainingSeconds > 1) {
              _dialerRemainingSeconds -= 1;
            } else {
              _dialerRemainingSeconds = 0;
              t.cancel();
            }
          });
        },
      );
    }
  }

  Future<void> _executeEmergencyActions() async {
    if (!mounted || _dialerOpened) return;

    _dialerCountdownTimer?.cancel();
    _dialerCountdownTimer = null;

    final EmergencyContact? contact = widget.emergencyContact;
    final bool shouldSendSms = contact != null && contact.isValid;

    setState(() {
      _dialerOpened = true;
      _dialerRemainingSeconds = 0;
      _smsSending = shouldSendSms;
    });

    // 1. Primero enviar el SMS automático nativo al contacto SOS.
    if (shouldSendSms) {
      await _sendAutomaticSms(contact);
    }

    if (!mounted) return;

    // 2. Inmediatamente después, abrir la app de teléfono predeterminada con el 911 (sin marcar).
    final EmergencyDialerLauncher launcher =
        widget.emergencyDialerLauncher ?? _defaultLaunchEmergencyDialer;
    await launcher(FallAlertDialog.emergencyDialerUri);
    widget.onEmergencyDialerOpened?.call();
  }

  Future<void> _sendAutomaticSms(EmergencyContact contact) async {
    final EmergencySmsSender sender = widget.emergencySmsSender ??
        (EmergencyContact c, String msg) {
          final EmergencyContactService service =
              widget.emergencyContactService ?? EmergencyContactService();
          return service.sendAutomaticFallSms(c, message: msg);
        };

    final EmergencySmsResult result = await sender(
      contact,
      EmergencyContactService.defaultFallSmsMessage,
    );

    if (!mounted) return;
    setState(() {
      _smsSending = false;
      _smsResult = result;
    });
  }

  void _cancelAllTimers() {
    _escalationTimer?.cancel();
    _escalationTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _stopBeepTimers();
    _dialerTimer?.cancel();
    _dialerTimer = null;
    _dialerCountdownTimer?.cancel();
    _dialerCountdownTimer = null;
  }

  void _confirmOk() {
    unawaited(HapticFeedback.mediumImpact());
    _cancelAllTimers();

    unawaited(widget.ttsService?.stop());
    widget.onConfirmedOk?.call();

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _cancelAllTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isManagedByBloc) {
      return BlocBuilder<ActivityBloc, ActivityState>(
        bloc: widget.activityBloc,
        builder: (BuildContext context, ActivityState state) {
          return _buildDialogContent(
            context,
            remainingSeconds: state.fallRemainingSeconds,
            dialerRemainingSeconds: state.fallDialerRemainingSeconds,
            isUrgent: state.fallAlertUrgent,
            dialerOpened: state.fallEmergencyTriggered,
            smsSending: state.fallSmsSending,
            smsResult: state.fallSmsResult,
            totalSeconds: widget.activityBloc!.fallTimeoutDuration.inSeconds,
            totalDialerSeconds:
                widget.activityBloc!.fallEmergencyDialerDelay.inSeconds,
          );
        },
      );
    }

    return _buildDialogContent(
      context,
      remainingSeconds: _remainingSeconds,
      dialerRemainingSeconds: _dialerRemainingSeconds,
      isUrgent: _isUrgent,
      dialerOpened: _dialerOpened,
      smsSending: _smsSending,
      smsResult: _smsResult,
      totalSeconds: widget.timeoutDuration.inSeconds,
      totalDialerSeconds: widget.emergencyDialerDelay.inSeconds,
    );
  }

  Widget _buildDialogContent(
    BuildContext context, {
    required int remainingSeconds,
    required int dialerRemainingSeconds,
    required bool isUrgent,
    required bool dialerOpened,
    required bool smsSending,
    required EmergencySmsResult? smsResult,
    required int totalSeconds,
    required int totalDialerSeconds,
  }) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double progress = totalSeconds > 0
        ? (remainingSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;
    final double dialerProgress = totalDialerSeconds > 0
        ? (dialerRemainingSeconds / totalDialerSeconds).clamp(0.0, 1.0)
        : 0.0;
    final EmergencyContact? contact = widget.emergencyContact;
    final bool hasContact = contact != null && contact.isValid;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        key: const Key('fall_alert_dialog'),
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: AppColors.flare,
            width: isUrgent ? 2.5 : 2.0,
          ),
        ),
        iconPadding: const EdgeInsets.only(top: 22, bottom: 8),
        icon: Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.flareTint,
              border: Border.all(
                color: AppColors.flare.withValues(alpha: 0.35),
                width: 2,
              ),
            ),
            child: Center(
              child: Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.flare,
                ),
                child: Icon(
                  isUrgent
                      ? Icons.emergency_rounded
                      : Icons.warning_amber_rounded,
                  size: 32,
                  color: AppColors.pureWhite,
                ),
              ),
            ),
          ),
        ),
        titlePadding: const EdgeInsets.fromLTRB(22, 4, 22, 6),
        title: Text(
          FallAlertDialog.dialogTitle,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: isUrgent ? AppColors.flareDeep : AppColors.evergreen,
          ),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Se ha detectado una caída brusca. Por favor confirma si te encuentras bien.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.evergreenMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              if (!isUrgent) ...[
                Container(
                  key: const Key('fall_alert_countdown_banner'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.flareTint,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.flareBorder,
                      width: 1.3,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Alerta urgente automática en $remainingSeconds s',
                        textAlign: TextAlign.center,
                        style: AppTheme.tabular(
                          textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.flareDeep,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          color: AppColors.flare,
                          backgroundColor: AppColors.flareContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Container(
                  key: const Key('fall_alert_urgent_message'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.flareTint,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.flare,
                      width: 1.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.flare,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.campaign_rounded,
                              color: AppColors.pureWhite,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                FallAlertDialog.urgentTitle,
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.pureWhite,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        FallAlertDialog.urgentReinforcementMessage,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.flareDeep,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!dialerOpened) ...[
                        Text(
                          hasContact
                              ? 'Enviando SMS a ${contact.displayLabel} y abriendo 911 en $dialerRemainingSeconds s...'
                              : 'Abriendo teléfono con 911 en $dialerRemainingSeconds s...',
                          key: const Key('fall_alert_dialer_countdown'),
                          style: AppTheme.tabular(
                            textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.flareDeep,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: dialerProgress,
                            minHeight: 8,
                            color: AppColors.flare,
                            backgroundColor: AppColors.flareContainer,
                          ),
                        ),
                      ] else ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.ivory,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.flareBorder),
                          ),
                          child: Row(
                            key: const Key('fall_alert_dialer_opened_banner'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.phone_forwarded_rounded,
                                size: 17,
                                color: AppColors.flare,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  FallAlertDialog.dialerOpenedMessage,
                                  style: textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.flareDeep,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (smsSending || smsResult != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.ivory,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: (smsResult?.success ?? false)
                                    ? AppColors.evergreenBorder
                                    : AppColors.flareBorder,
                              ),
                            ),
                            child: Row(
                              key: const Key('fall_alert_sms_status_banner'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (smsSending)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.flare,
                                      ),
                                    ),
                                  )
                                else
                                  Icon(
                                    smsResult!.success
                                        ? Icons.sms_outlined
                                        : Icons.error_outline,
                                    size: 17,
                                    color: smsResult.success
                                        ? AppColors.evergreen
                                        : AppColors.flare,
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    smsSending
                                        ? 'Enviando SMS automático de emergencia...'
                                        : smsResult!.message,
                                    style: textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: (smsResult?.success ?? false)
                                          ? AppColors.evergreen
                                          : AppColors.flareDeep,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          SizedBox(
            width: double.infinity,
            child: TactilePressScale(
              child: FilledButton.icon(
                key: const Key('fall_alert_confirm_button'),
                onPressed: _confirmOk,
                style: FilledButton.styleFrom(
                  backgroundColor:
                      isUrgent ? AppColors.flare : AppColors.evergreen,
                  foregroundColor:
                      isUrgent ? AppColors.pureWhite : AppColors.ivory,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.1,
                  ),
                ),
                icon: const Icon(Icons.check_circle_outline, size: 22),
                label: const Text(FallAlertDialog.confirmButtonLabel),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
