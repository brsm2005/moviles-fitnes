import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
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
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Eliminar',
              style: textTheme.labelLarge?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.delete_outline_rounded,
              color: colorScheme.onErrorContainer,
            ),
          ],
        ),
      ),
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: visual.accentColor.withValues(alpha: 0.14),
                    child: Icon(
                      visual.icon,
                      color: visual.accentColor,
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
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formattedDate,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('edit_session_button_$keySuffix'),
                    tooltip: 'Editar sesión',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    key: Key('delete_session_button_$keySuffix'),
                    tooltip: 'Eliminar sesión',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: colorScheme.error,
                    ),
                    onPressed: () async {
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
              Row(
                children: [
                  _FallsBadge(fallsDetected: session.fallsDetected),
                  if (session.averageSpeedKmh > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.speed,
                            size: 14,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${session.averageSpeedKmh.toStringAsFixed(1)} km/h',
                            style: textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (session.notes != null && session.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          session.notes!.trim(),
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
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
        return _SessionVisual(
          icon: Icons.directions_walk,
          accentColor: Colors.teal.shade700,
        );
      case WorkoutActivityType.running:
        return _SessionVisual(
          icon: Icons.directions_run,
          accentColor: Colors.deepOrange.shade700,
        );
      case WorkoutActivityType.mixed:
        return _SessionVisual(
          icon: Icons.fitness_center,
          accentColor: Colors.indigo.shade600,
        );
    }
  }
}

class _SessionVisual {
  final IconData icon;
  final Color accentColor;

  const _SessionVisual({
    required this.icon,
    required this.accentColor,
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              Icon(icon, size: 15, color: colorScheme.primary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasFalls = fallsDetected > 0;

    final Color bgColor = hasFalls
        ? colorScheme.errorContainer
        : Colors.teal.withValues(alpha: 0.10);
    final Color fgColor = hasFalls
        ? colorScheme.onErrorContainer
        : Colors.teal.shade800;

    final String label = hasFalls
        ? '$fallsDetected ${fallsDetected == 1 ? 'caída detectada' : 'caídas detectadas'}'
        : '0 caídas';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasFalls
                ? Icons.warning_amber_rounded
                : Icons.verified_user_outlined,
            size: 14,
            color: fgColor,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}
