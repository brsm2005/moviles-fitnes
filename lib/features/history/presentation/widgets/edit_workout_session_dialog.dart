import 'package:material_ui/material_ui.dart';

import '../../domain/entities/workout_session.dart';

/// Resultado devuelto al confirmar la edición de una sesión.
class WorkoutSessionEditResult {
  final WorkoutActivityType activityType;
  final String? notes;

  const WorkoutSessionEditResult({
    required this.activityType,
    this.notes,
  });
}

/// Abre un diálogo para editar el tipo de actividad y la nota de [session].
Future<WorkoutSessionEditResult?> showEditWorkoutSessionDialog(
  BuildContext context, {
  required WorkoutSession session,
}) {
  return showDialog<WorkoutSessionEditResult>(
    context: context,
    builder: (BuildContext dialogContext) {
      return EditWorkoutSessionDialog(session: session);
    },
  );
}

/// Diálogo para actualizar el tipo de actividad o la nota de una sesión guardada.
class EditWorkoutSessionDialog extends StatefulWidget {
  final WorkoutSession session;

  const EditWorkoutSessionDialog({
    super.key,
    required this.session,
  });

  @override
  State<EditWorkoutSessionDialog> createState() =>
      _EditWorkoutSessionDialogState();
}

class _EditWorkoutSessionDialogState extends State<EditWorkoutSessionDialog> {
  late WorkoutActivityType _selectedType;
  late TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.session.activityType;
    _notesController = TextEditingController(text: widget.session.notes ?? '');
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  IconData _iconForType(WorkoutActivityType type) {
    switch (type) {
      case WorkoutActivityType.walking:
        return Icons.directions_walk;
      case WorkoutActivityType.running:
        return Icons.directions_run;
      case WorkoutActivityType.mixed:
        return Icons.fitness_center;
    }
  }

  void _submit() {
    final String trimmed = _notesController.text.trim();
    Navigator.of(context).pop(
      WorkoutSessionEditResult(
        activityType: _selectedType,
        notes: trimmed.isEmpty ? null : trimmed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Icon(Icons.edit_note_rounded, color: colorScheme.primary),
          const SizedBox(width: 8),
          const Text('Editar sesión'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tipo de actividad',
              style: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WorkoutActivityType.values.map((WorkoutActivityType type) {
                final bool selected = _selectedType == type;
                return ChoiceChip(
                  key: Key('activity_type_chip_${type.name}'),
                  avatar: Icon(
                    _iconForType(type),
                    size: 18,
                    color: selected
                        ? colorScheme.onSecondaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                  label: Text(type.label),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _selectedType = type;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Text(
              'Nota de la sesión',
              style: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit_session_notes_field'),
              controller: _notesController,
              maxLines: 3,
              maxLength: 240,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Ej. Entrenamiento matutino con buen ritmo...',
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_session_edit_button'),
          onPressed: _submit,
          child: const Text('Guardar cambios'),
        ),
      ],
    );
  }
}
