import 'package:material_ui/material_ui.dart';

import '../../../../core/services/tts_service.dart';
import 'activity_monitor_widget.dart';
import 'fall_alert_dialog.dart';

/// Tarjeta principal de conteo de pasos, clasificación de actividad en tiempo
/// real y detección de caídas por acelerómetro (con botón discreto de prueba
/// en modo debug).
class StepCounterWidget extends StatelessWidget {
  final TtsService? ttsService;
  final Duration fallAlertTimeout;
  final VoidCallback? onManualStartSensors;
  final VoidCallback? onManualStopSensors;

  const StepCounterWidget({
    super.key,
    this.ttsService,
    this.fallAlertTimeout = FallAlertDialog.defaultTimeoutDuration,
    this.onManualStartSensors,
    this.onManualStopSensors,
  });

  @override
  Widget build(BuildContext context) {
    return ActivityMonitorWidget(
      ttsService: ttsService,
      fallAlertTimeout: fallAlertTimeout,
      onManualStartSensors: onManualStartSensors,
      onManualStopSensors: onManualStopSensors,
    );
  }
}

