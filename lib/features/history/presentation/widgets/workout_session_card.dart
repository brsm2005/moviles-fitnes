import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/workout_session.dart';

/// Tarjeta limpia que muestra un registro histórico de [WorkoutSession] con
/// acciones para editar y eliminar (botón o swipe-to-delete).
class WorkoutSessionCard extends StatelessWidget {
  final WorkoutSession session;
  final VoidCallback onEdit;
  final Future<bool> Function() onConfirmDelete;
  final VoidCallback onDeleted;

  const WorkoutSessionCard({
    super.key,
    required this.session,
    required this.onEdit,
    required this.onConfirmDelete,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final _SessionVisual visual = _visualFor(session.activityType);
    final String formattedDate =
        DateFormat('dd/MM/yyyy · HH:mm').format(session.createdAt.toLocal());
    final String keySuffix = session.id ?? session.createdAt.toIso8601String();

    return Dismissible(
      key: Key('workout_session_dismissible_$keySuffix'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => onConfirmDelete(),
      onDismissed: (_) => onDeleted(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: AppColors.flare,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Eliminar',
              style: textTheme.labelLarge?.copyWith(
                color: AppColors.pureWhite,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.pureWhite,
            ),
          ],
        ),
      ),
      child: Card(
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
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: visual.badgeBg,
                      borderRadius: BorderRadius.circular(14),
                      border: visual.badgeBorder != null
                          ? Border.all(color: visual.badgeBorder!)
                          : null,
                    ),
                    child: Icon(
                      visual.icon,
                      color: visual.badgeFg,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.activityType.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.evergreen,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formattedDate,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabular(
                            textTheme.bodySmall?.copyWith(
                              color: AppColors.evergreenMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('edit_session_button_$keySuffix'),
                    tooltip: 'Editar sesión',
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: AppColors.evergreen,
                      size: 20,
                    ),
                    onPressed: () {
                      unawaited(HapticFeedback.selectionClick());
                      onEdit();
                    },
                  ),
                  IconButton(
                    key: Key('delete_session_button_$keySuffix'),
                    tooltip: 'Eliminar sesión',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.flare,
                      size: 20,
                    ),
                    onPressed: () async {
                      unawaited(HapticFeedback.selectionClick());
                      final bool confirmed = await onConfirmDelete();
                      if (confirmed) {
                        onDeleted();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SessionMetricPill(
                      icon: Icons.directions_walk,
                      label: 'Pasos',
                      value: '${session.steps}',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SessionMetricPill(
                      icon: Icons.straighten,
                      label: 'Distancia',
                      value: '${session.distanceKm.toStringAsFixed(2)} km',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _SessionMetricPill(
                      icon: Icons.timer_outlined,
                      label: 'Duración',
                      value: session.formattedDuration,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SessionMetricPill(
                      icon: Icons.local_fire_department_outlined,
                      label: 'Calorías',
                      value: '${session.calories.toStringAsFixed(0)} kcal',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _FallsBadge(fallsDetected: session.fallsDetected),
                  if (session.averageSpeedKmh > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.ivory,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.speed,
                            size: 14,
                            color: AppColors.evergreen,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                            style: AppTheme.tabular(
                              textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.evergreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (session.notes != null && session.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.ivory,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.sticky_note_2_outlined,
                          size: 16,
                          color: AppColors.evergreen,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          session.notes!.trim(),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.evergreen,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  _SessionVisual _visualFor(WorkoutActivityType type) {
    switch (type) {
      case WorkoutActivityType.walking:
        return const _SessionVisual(
          icon: Icons.directions_walk,
          badgeBg: AppColors.evergreenTint,
          badgeFg: AppColors.evergreen,
          badgeBorder: AppColors.evergreenBorder,
        );
      case WorkoutActivityType.running:
        return const _SessionVisual(
          icon: Icons.directions_run,
          badgeBg: AppColors.flare,
          badgeFg: AppColors.pureWhite,
        );
      case WorkoutActivityType.mixed:
        return const _SessionVisual(
          icon: Icons.fitness_center,
          badgeBg: AppColors.evergreen,
          badgeFg: AppColors.ivory,
        );
    }
  }
}

class _SessionVisual {
  final IconData icon;
  final Color badgeBg;
  final Color badgeFg;
  final Color? badgeBorder;

  const _SessionVisual({
    required this.icon,
    required this.badgeBg,
    required this.badgeFg,
    this.badgeBorder,
  });
}

class _SessionMetricPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SessionMetricPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              Icon(icon, size: 15, color: AppColors.evergreen),
              const SizedBox(width: 5),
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
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTheme.tabular(
                textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.evergreen,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FallsBadge extends StatelessWidget {
  final int fallsDetected;

  const _FallsBadge({required this.fallsDetected});

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasFalls = fallsDetected > 0;

    final Color bgColor =
        hasFalls ? AppColors.flareTint : AppColors.evergreenTint;
    final Color borderColor =
        hasFalls ? AppColors.flare : AppColors.evergreenBorder;
    final Color iconColor = hasFalls ? AppColors.flare : AppColors.evergreen;
    final Color fgColor = hasFalls ? AppColors.flareDeep : AppColors.evergreen;

    final String label = hasFalls
        ? '$fallsDetected ${fallsDetected == 1 ? 'caída detectada' : 'caídas detectadas'}'
        : '0 caídas';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: borderColor,
          width: hasFalls ? 1.2 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasFalls
                ? Icons.warning_amber_rounded
                : Icons.verified_user_outlined,
            size: 14,
            color: iconColor,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTheme.tabular(
              textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
