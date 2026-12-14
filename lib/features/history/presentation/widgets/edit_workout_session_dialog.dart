import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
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
    barrierColor: AppColors.evergreenDeep.withValues(alpha: 0.55),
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
    unawaited(HapticFeedback.mediumImpact());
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: AppColors.ivory,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.outline),
      ),
      title: Row(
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
              Icons.edit_note_rounded,
              color: AppColors.evergreen,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Editar sesión',
              style: textTheme.titleLarge?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.evergreen,
              ),
            ),
          ),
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
                fontWeight: FontWeight.w700,
                color: AppColors.evergreenMuted,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WorkoutActivityType.values.map((WorkoutActivityType type) {
                final bool selected = _selectedType == type;
                final bool isRunning = type == WorkoutActivityType.running;
                final Color activeBg =
                    isRunning ? AppColors.flare : AppColors.evergreen;
                final Color activeFg =
                    isRunning ? AppColors.pureWhite : AppColors.ivory;

                return ChoiceChip(
                  key: Key('activity_type_chip_${type.name}'),
                  showCheckmark: false,
                  backgroundColor: AppColors.surfaceElevated,
                  selectedColor: activeBg,
                  side: BorderSide(
                    color: selected ? activeBg : AppColors.outline,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  avatar: Icon(
                    _iconForType(type),
                    size: 18,
                    color: selected ? activeFg : AppColors.evergreen,
                  ),
                  label: Text(
                    type.label,
                    style: TextStyle(
                      color: selected ? activeFg : AppColors.evergreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) {
                    unawaited(HapticFeedback.selectionClick());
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
                fontWeight: FontWeight.w700,
                color: AppColors.evergreenMuted,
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
                fillColor: AppColors.pureWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: AppColors.evergreen,
                    width: 1.8,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.evergreenMuted,
          ),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_session_edit_button'),
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.evergreen,
            foregroundColor: AppColors.ivory,
          ),
          child: const Text('Guardar cambios'),
        ),
      ],
    );
  }
}
