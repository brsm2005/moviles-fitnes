import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/services/emergency_contact_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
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
  final VoidCallback? onManualStartSensors;
  final VoidCallback? onManualStopSensors;

  const ActivityMonitorWidget({
    super.key,
    this.ttsService,
    this.emergencyContactService,
    this.fallAlertTimeout = FallAlertDialog.defaultTimeoutDuration,
    this.onManualStartSensors,
    this.onManualStopSensors,
  });

  @override
  State<ActivityMonitorWidget> createState() => _ActivityMonitorWidgetState();
}

class _ActivityMonitorWidgetState extends State<ActivityMonitorWidget>
    with WidgetsBindingObserver {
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
    WidgetsBinding.instance.addObserver(this);
    _loadEmergencyContact();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && mounted) {
      final ActivityBloc bloc = context.read<ActivityBloc>();
      if (bloc.state.fallAlertActive && !_isFallDialogOpen) {
        _openFallDialog(context);
      }
    }
  }

  Future<void> _loadEmergencyContact() async {
    final EmergencyContact? saved = await _contactService.loadContact();
    if (!mounted) return;
    setState(() {
      _emergencyContact = saved;
    });
  }

  Future<void> _configureEmergencyContact(BuildContext context) async {
    unawaited(HapticFeedback.selectionClick());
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
            backgroundColor: AppColors.evergreen,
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
                    textColor: AppColors.ivory,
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
      activityBloc: bloc,
      ttsService: effectiveTtsService,
      emergencyContact: _emergencyContact,
      emergencyContactService: _contactService,
      timeoutDuration: widget.fallAlertTimeout,
      // ActivityBloc gestiona los temporizadores, sonidos y alertas en primer y segundo plano.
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return BlocConsumer<ActivityBloc, ActivityState>(
      listenWhen: (ActivityState previous, ActivityState current) =>
          previous.fallAlertActive != current.fallAlertActive,
      listener: (BuildContext context, ActivityState state) {
        if (state.fallAlertActive) {
          _openFallDialog(context);
        } else if (_isFallDialogOpen) {
          final NavigatorState navigator =
              Navigator.of(context, rootNavigator: true);
          if (navigator.canPop()) {
            navigator.pop(true);
          }
        }
      },
      builder: (BuildContext context, ActivityState state) {
        final StepData stepData = state.stepData;
        final _ActivityVisual visual = _visualForActivity(stepData.activityType);

        return Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.evergreenTint,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppColors.evergreenBorder),
                      ),
                      child: const Icon(
                        Icons.sensors,
                        color: AppColors.evergreen,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Sensores y Actividad',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.evergreen,
                        ),
                      ),
                    ),
                    if (state.isMonitoring) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.evergreenTint,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.evergreenBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LivePulseDot(
                              color: AppColors.evergreen,
                              size: 7.5,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Activo',
                              style: TextStyle(
                                color: AppColors.evergreen,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: visual.backgroundColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: visual.borderColor,
                      width: visual.emphasizedBorder ? 1.5 : 1.1,
                    ),
                  ),
                  child: Row(
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder:
                            (Widget child, Animation<double> animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.86, end: 1.0)
                                  .animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: Container(
                          key: ValueKey<ActivityType>(stepData.activityType),
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: visual.iconBgColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            visual.icon,
                            color: visual.iconFgColor,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Estado actual',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.evergreenMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              style: (textTheme.titleLarge ?? const TextStyle())
                                  .copyWith(
                                fontWeight: FontWeight.w800,
                                color: visual.labelColor,
                                letterSpacing: -0.3,
                              ),
                              child: Text(
                                stepData.activityType.label,
                                key: const Key('activity_status_label'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ivory,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: visual.borderColor.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Magnitud',
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.evergreenMuted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${stepData.magnitude.toStringAsFixed(2)} m/s²',
                              key: const Key('activity_magnitude_value'),
                              style: AppTheme.tabular(
                                textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.evergreen,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                        value:
                            '${stepData.estimatedCalories.toStringAsFixed(1)} kcal',
                      ),
                    ),
                  ],
                ),
                if (state.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.flareTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.flareBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: AppColors.flare,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.flareDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TactilePressScale(
                        child: FilledButton.icon(
                          key: const Key('toggle_activity_monitoring_button'),
                          onPressed: () {
                            unawaited(HapticFeedback.mediumImpact());
                            final ActivityBloc bloc =
                                context.read<ActivityBloc>();
                            if (state.isMonitoring) {
                              bloc.add(const StopActivityMonitoring());
                              widget.onManualStopSensors?.call();
                            } else {
                              bloc.add(const StartActivityMonitoring());
                              widget.onManualStartSensors?.call();
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: state.isMonitoring
                                ? AppColors.evergreenDeep
                                : AppColors.evergreen,
                            foregroundColor: AppColors.ivory,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: Icon(
                            state.isMonitoring
                                ? Icons.stop_circle_outlined
                                : Icons.play_arrow_rounded,
                            size: 20,
                          ),
                          label: Text(
                            state.isMonitoring
                                ? 'Detener sensores'
                                : 'Iniciar sensores',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    if (stepData.stepCount > 0 || state.isMonitoring) ...[
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          unawaited(HapticFeedback.selectionClick());
                          context
                              .read<ActivityBloc>()
                              .add(const ResetActivitySession());
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.evergreen,
                          backgroundColor: AppColors.ivory,
                          side: const BorderSide(
                            color: AppColors.outlineStrong,
                          ),
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text(
                          'Reiniciar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('configure_emergency_contact_row'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _configureEmergencyContact(context),
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: _emergencyContact != null
                            ? AppColors.evergreenTint.withValues(alpha: 0.7)
                            : AppColors.ivory,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _emergencyContact != null
                              ? AppColors.evergreenBorder
                              : AppColors.outline,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: _emergencyContact != null
                                  ? AppColors.evergreen
                                  : AppColors.surfaceContainer,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              _emergencyContact != null
                                  ? Icons.contact_phone_rounded
                                  : Icons.person_add_alt_1_outlined,
                              size: 15,
                              color: _emergencyContact != null
                                  ? AppColors.ivory
                                  : AppColors.evergreen,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _emergencyContact != null
                                  ? 'Contacto SOS SMS: ${_emergencyContact!.displayLabel}'
                                  : 'Configurar contacto de emergencia (SMS)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.evergreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: AppColors.evergreenMuted,
                          ),
                        ],
                      ),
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
                                unawaited(HapticFeedback.heavyImpact());
                                context
                                    .read<ActivityBloc>()
                                    .add(const SimulateFallRequested());
                              },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.evergreenMuted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.flare,
                        ),
                        label: Text(
                          'Simular Caída',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.evergreenMuted,
                            fontWeight: FontWeight.w700,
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

  _ActivityVisual _visualForActivity(ActivityType activity) {
    switch (activity) {
      case ActivityType.stationary:
        return const _ActivityVisual(
          icon: Icons.accessibility_new,
          iconBgColor: AppColors.surfaceContainer,
          iconFgColor: AppColors.evergreen,
          labelColor: AppColors.evergreen,
          backgroundColor: AppColors.ivory,
          borderColor: AppColors.outline,
        );
      case ActivityType.walking:
        return const _ActivityVisual(
          icon: Icons.directions_walk,
          iconBgColor: AppColors.evergreen,
          iconFgColor: AppColors.ivory,
          labelColor: AppColors.evergreen,
          backgroundColor: AppColors.evergreenTint,
          borderColor: AppColors.evergreenBorder,
        );
      case ActivityType.running:
        return const _ActivityVisual(
          icon: Icons.directions_run,
          iconBgColor: AppColors.flare,
          iconFgColor: AppColors.pureWhite,
          labelColor: AppColors.flareDeep,
          backgroundColor: AppColors.flareTint,
          borderColor: AppColors.flareBorder,
          emphasizedBorder: true,
        );
      case ActivityType.fall:
        return const _ActivityVisual(
          icon: Icons.warning_amber_rounded,
          iconBgColor: AppColors.flare,
          iconFgColor: AppColors.pureWhite,
          labelColor: AppColors.flareDeep,
          backgroundColor: AppColors.flareTint,
          borderColor: AppColors.flare,
          emphasizedBorder: true,
        );
    }
  }
}

class _ActivityVisual {
  final IconData icon;
  final Color iconBgColor;
  final Color iconFgColor;
  final Color labelColor;
  final Color backgroundColor;
  final Color borderColor;
  final bool emphasizedBorder;

  const _ActivityVisual({
    required this.icon,
    required this.iconBgColor,
    required this.iconFgColor,
    required this.labelColor,
    required this.backgroundColor,
    required this.borderColor,
    this.emphasizedBorder = false,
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.ivory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.evergreen),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.evergreenMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTheme.tabular(
                textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.evergreen,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
