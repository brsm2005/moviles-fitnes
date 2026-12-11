import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/services/emergency_contact_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../domain/entities/step_data.dart';
import '../bloc/activity_bloc.dart';
import '../bloc/activity_event.dart';
import '../bloc/activity_state.dart';
import 'emergency_contact_dialog.dart';
import 'fall_alert_dialog.dart';

/// Widget de monitoreo de actividad física en tiempo real con detección de
/// caídas y síntesis de voz.
///
/// Al detectar una caída ([ActivityState.fallAlertActive]), abre inmediatamente
/// un [FallAlertDialog] no descartable con temporizador de 15 segundos.
class ActivityMonitorWidget extends StatefulWidget {
  final TtsService? ttsService;
  final EmergencyContactService? emergencyContactService;
  final Duration fallAlertTimeout;

  const ActivityMonitorWidget({
    super.key,
    this.ttsService,
    this.emergencyContactService,
    this.fallAlertTimeout = FallAlertDialog.defaultTimeoutDuration,
  });

  @override
  State<ActivityMonitorWidget> createState() => _ActivityMonitorWidgetState();
}

class _ActivityMonitorWidgetState extends State<ActivityMonitorWidget> {
  bool _isFallDialogOpen = false;
  EmergencyContact? _emergencyContact;

  EmergencyContactService get _contactService =>
      widget.emergencyContactService ??
      (sl.isRegistered<EmergencyContactService>()
          ? sl<EmergencyContactService>()
          : EmergencyContactService());

  @override
  void initState() {
    super.initState();
    _loadEmergencyContact();
  }

  Future<void> _loadEmergencyContact() async {
    final EmergencyContact? saved = await _contactService.loadContact();
    if (!mounted) return;
    setState(() {
      _emergencyContact = saved;
    });
  }

  Future<void> _configureEmergencyContact(BuildContext context) async {
    final EmergencyContactDialogResult? result =
        await showEmergencyContactDialog(
      context,
      service: _contactService,
      initialContact: _emergencyContact,
    );
    if (result == null) return;

    if (result.removed) {
      await _contactService.clearContact();
      if (!mounted) return;
      setState(() => _emergencyContact = null);
    } else if (result.contact != null) {
      await _contactService.saveContact(result.contact!);
      final bool smsGranted = await _contactService.requestSmsPermission();
      if (!mounted) return;
      setState(() => _emergencyContact = result.contact);
      final ScaffoldMessengerState? messenger =
          ScaffoldMessenger.maybeOf(this.context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: Duration(seconds: smsGranted ? 4 : 7),
            content: Text(
              smsGranted
                  ? 'Contacto SOS guardado (${result.contact!.displayLabel}). Envío automático por SMS listo.'
                  : 'Contacto SOS guardado. En Ajustes → ⋮ → "Permitir ajustes restringidos", activa el permiso de SMS.',
            ),
            action: smsGranted
                ? null
                : SnackBarAction(
                    label: 'Abrir ajustes',
                    onPressed: () {
                      openAppSettings();
                    },
                  ),
          ),
        );
    }
  }

  Future<void> _openFallDialog(BuildContext context) async {
    if (_isFallDialogOpen) return;
    _isFallDialogOpen = true;

    final ActivityBloc bloc = context.read<ActivityBloc>();
    final TtsService? effectiveTtsService = widget.ttsService ??
        (sl.isRegistered<TtsService>() ? sl<TtsService>() : null);

    await showFallAlertDialog(
      context,
      ttsService: effectiveTtsService,
      emergencyContact: _emergencyContact,
      emergencyContactService: _contactService,
      timeoutDuration: widget.fallAlertTimeout,
      // ActivityBloc ya emite la alerta vocal inicial al entrar en fallAlertActive.
      speakInitialAlert: false,
      onConfirmedOk: () {
        bloc.add(const FallAcknowledged());
      },
      onEscalated: () {
        bloc.add(const FallAlertEscalated());
      },
    );

    _isFallDialogOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return BlocConsumer<ActivityBloc, ActivityState>(
      listenWhen: (ActivityState previous, ActivityState current) =>
          !previous.fallAlertActive && current.fallAlertActive,
      listener: (BuildContext context, ActivityState state) {
        if (state.fallAlertActive) {
          _openFallDialog(context);
        }
      },
      builder: (BuildContext context, ActivityState state) {
        final StepData stepData = state.stepData;
        final _ActivityVisual visual = _visualForActivity(
          stepData.activityType,
          colorScheme,
        );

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
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.sensors, color: colorScheme.primary, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sensores y Actividad',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (state.isMonitoring)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 8, color: Colors.green),
                            SizedBox(width: 6),
                            Text(
                              'Activo',
                              style: TextStyle(
                                color: Colors.green,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: visual.backgroundColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: visual.accentColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor:
                            visual.accentColor.withValues(alpha: 0.18),
                        child: Icon(
                          visual.icon,
                          color: visual.accentColor,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Estado actual',
                              style: textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              stepData.activityType.label,
                              key: const Key('activity_status_label'),
                              style: textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: visual.accentColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Magnitud',
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${stepData.magnitude.toStringAsFixed(2)} m/s²',
                            key: const Key('activity_magnitude_value'),
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SensorMetricTile(
                        icon: Icons.directions_walk,
                        label: 'Pasos',
                        value: '${stepData.stepCount}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SensorMetricTile(
                        icon: Icons.local_fire_department_outlined,
                        label: 'Calorías',
                        value: '${stepData.estimatedCalories.toStringAsFixed(1)} kcal',
                      ),
                    ),
                  ],
                ),
                if (state.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      state.errorMessage!,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('toggle_activity_monitoring_button'),
                        onPressed: () {
                          final ActivityBloc bloc =
                              context.read<ActivityBloc>();
                          if (state.isMonitoring) {
                            bloc.add(const StopActivityMonitoring());
                          } else {
                            bloc.add(const StartActivityMonitoring());
                          }
                        },
                        icon: Icon(
                          state.isMonitoring
                              ? Icons.stop_circle_outlined
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(
                          state.isMonitoring
                              ? 'Detener sensores'
                              : 'Iniciar sensores',
                        ),
                      ),
                    ),
                    if (stepData.stepCount > 0 || state.isMonitoring) ...[
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          context
                              .read<ActivityBloc>()
                              .add(const ResetActivitySession());
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reiniciar'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  key: const Key('configure_emergency_contact_row'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _configureEmergencyContact(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _emergencyContact != null
                              ? Icons.contact_phone_rounded
                              : Icons.person_add_alt_1_outlined,
                          size: 18,
                          color: _emergencyContact != null
                              ? Colors.teal.shade700
                              : colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _emergencyContact != null
                                ? 'Contacto SOS SMS: ${_emergencyContact!.displayLabel}'
                                : 'Configurar contacto de emergencia (SMS)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Tooltip(
                      message:
                          'Prueba en modo debug (la detección principal es por acelerómetro)',
                      child: TextButton.icon(
                        key: const Key('simulate_fall_debug_button'),
                        onPressed: state.fallAlertActive
                            ? null
                            : () {
                                context
                                    .read<ActivityBloc>()
                                    .add(const SimulateFallRequested());
                              },
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.onSurfaceVariant,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: colorScheme.error.withValues(alpha: 0.75),
                        ),
                        label: Text(
                          'Simular Caída',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  _ActivityVisual _visualForActivity(
    ActivityType activity,
    ColorScheme colorScheme,
  ) {
    switch (activity) {
      case ActivityType.stationary:
        return _ActivityVisual(
          icon: Icons.accessibility_new,
          accentColor: colorScheme.secondary,
          backgroundColor: colorScheme.surface,
        );
      case ActivityType.walking:
        return _ActivityVisual(
          icon: Icons.directions_walk,
          accentColor: Colors.teal.shade700,
          backgroundColor: Colors.teal.withValues(alpha: 0.08),
        );
      case ActivityType.running:
        return _ActivityVisual(
          icon: Icons.directions_run,
          accentColor: Colors.deepOrange.shade700,
          backgroundColor: Colors.deepOrange.withValues(alpha: 0.08),
        );
      case ActivityType.fall:
        return _ActivityVisual(
          icon: Icons.warning_amber_rounded,
          accentColor: colorScheme.error,
          backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.55),
        );
    }
  }
}

class _ActivityVisual {
  final IconData icon;
  final Color accentColor;
  final Color backgroundColor;

  const _ActivityVisual({
    required this.icon,
    required this.accentColor,
    required this.backgroundColor,
  });
}

class _SensorMetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SensorMetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                label,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
