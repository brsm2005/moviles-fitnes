import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/services/tts_service.dart';

/// Abre un [AlertDialog] no descartable (`barrierDismissible: false` y
/// `PopScope(canPop: false)`) al detectarse una caída.
Future<bool?> showFallAlertDialog(
  BuildContext context, {
  TtsService? ttsService,
  Duration timeoutDuration = FallAlertDialog.defaultTimeoutDuration,
  bool speakInitialAlert = true,
  VoidCallback? onConfirmedOk,
  VoidCallback? onEscalated,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) {
      return FallAlertDialog(
        ttsService: ttsService,
        timeoutDuration: timeoutDuration,
        speakInitialAlert: speakInitialAlert,
        onConfirmedOk: onConfirmedOk,
        onEscalated: onEscalated,
      );
    },
  );
}

/// Diálogo modal no descartable de verificación tras detectar una caída.
///
/// - Pregunta `'¿Estás bien?'` con el botón `'Sí, estoy bien'`.
/// - Inicia un [Timer] de 15 segundos (configurable para pruebas).
/// - Si el usuario no responde a tiempo, actualiza el diálogo mostrando un
///   mensaje secundario urgente de refuerzo y emite nuevamente una alerta por voz.
class FallAlertDialog extends StatefulWidget {
  static const Duration defaultTimeoutDuration = Duration(seconds: 15);

  static const String dialogTitle = '¿Estás bien?';
  static const String confirmButtonLabel = 'Sí, estoy bien';
  static const String urgentTitle = '¡ALERTA URGENTE! Sin respuesta';
  static const String urgentReinforcementMessage =
      'Han transcurrido 15 segundos sin confirmación. '
      'Si necesitas ayuda, solicita asistencia de emergencia de inmediato.';

  final TtsService? ttsService;
  final Duration timeoutDuration;
  final bool speakInitialAlert;
  final VoidCallback? onConfirmedOk;
  final VoidCallback? onEscalated;

  const FallAlertDialog({
    super.key,
    this.ttsService,
    this.timeoutDuration = defaultTimeoutDuration,
    this.speakInitialAlert = true,
    this.onConfirmedOk,
    this.onEscalated,
  });

  @override
  State<FallAlertDialog> createState() => _FallAlertDialogState();
}

class _FallAlertDialogState extends State<FallAlertDialog> {
  Timer? _escalationTimer;
  Timer? _countdownTimer;

  late int _remainingSeconds;
  bool _isUrgent = false;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.timeoutDuration.inSeconds;

    if (widget.speakInitialAlert) {
      unawaited(widget.ttsService?.announceFallAlert());
    }

    _startTimers();
  }

  void _startTimers() {
    _escalationTimer?.cancel();
    _countdownTimer?.cancel();

    _escalationTimer = Timer(widget.timeoutDuration, _escalateToUrgent);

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

  void _escalateToUrgent() {
    if (!mounted || _isUrgent) return;

    _countdownTimer?.cancel();
    _countdownTimer = null;

    setState(() {
      _isUrgent = true;
      _remainingSeconds = 0;
    });

    unawaited(widget.ttsService?.announceUrgentFallAlert());
    widget.onEscalated?.call();
  }

  void _confirmOk() {
    _escalationTimer?.cancel();
    _escalationTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    unawaited(widget.ttsService?.stop());
    widget.onConfirmedOk?.call();

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _escalationTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final int totalSeconds = widget.timeoutDuration.inSeconds;
    final double progress =
        totalSeconds > 0 ? (_remainingSeconds / totalSeconds).clamp(0.0, 1.0) : 0.0;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        key: const Key('fall_alert_dialog'),
        icon: Icon(
          _isUrgent ? Icons.emergency_rounded : Icons.warning_amber_rounded,
          size: 44,
          color: _isUrgent ? colorScheme.error : Colors.orange.shade800,
        ),
        title: Text(
          FallAlertDialog.dialogTitle,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: _isUrgent ? colorScheme.error : colorScheme.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Se ha detectado una caída brusca. Por favor confirma si te encuentras bien.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (!_isUrgent) ...[
              Container(
                key: const Key('fall_alert_countdown_banner'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      'Alerta urgente automática en $_remainingSeconds s',
                      textAlign: TextAlign.center,
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                key: const Key('fall_alert_urgent_message'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.error,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.campaign_rounded,
                          color: colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            FallAlertDialog.urgentTitle,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      FallAlertDialog.urgentReinforcementMessage,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton.icon(
            key: const Key('fall_alert_confirm_button'),
            onPressed: _confirmOk,
            style: FilledButton.styleFrom(
              backgroundColor: _isUrgent ? colorScheme.error : colorScheme.primary,
              foregroundColor:
                  _isUrgent ? colorScheme.onError : colorScheme.onPrimary,
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text(FallAlertDialog.confirmButtonLabel),
          ),
        ],
      ),
    );
  }
}
