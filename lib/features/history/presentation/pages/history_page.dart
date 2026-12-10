import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/workout_session.dart';
import '../bloc/history_bloc.dart';
import '../bloc/history_event.dart';
import '../bloc/history_state.dart';
import '../widgets/edit_workout_session_dialog.dart';
import '../widgets/workout_session_card.dart';

/// Pantalla/pestaña que lista el historial de sesiones guardadas en Supabase
/// y permite editar o eliminar registros.
class HistoryPage extends StatefulWidget {
  final bool autoLoad;
  final bool showCreateFeedback;

  const HistoryPage({
    super.key,
    this.autoLoad = true,
    this.showCreateFeedback = true,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  @override
  void initState() {
    super.initState();
    if (widget.autoLoad) {
      final HistoryBloc bloc = context.read<HistoryBloc>();
      if (bloc.state.status == HistoryStatus.initial) {
        bloc.add(const LoadWorkoutHistory());
      }
    }
  }

  Future<void> _handleEdit(
    BuildContext context,
    WorkoutSession session,
  ) async {
    final String? id = session.id;
    if (id == null || id.isEmpty) return;

    final HistoryBloc bloc = context.read<HistoryBloc>();
    final WorkoutSessionEditResult? result = await showEditWorkoutSessionDialog(
      context,
      session: session,
    );

    if (result == null) return;

    bloc.add(
      UpdateWorkoutSession(
        id: id,
        activityType: result.activityType,
        notes: result.notes,
      ),
    );
  }

  Future<bool> _confirmDelete(
    BuildContext context,
    WorkoutSession session,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Icon(Icons.delete_forever_outlined, color: colorScheme.error),
              const SizedBox(width: 8),
              const Text('Eliminar sesión'),
            ],
          ),
          content: Text(
            '¿Seguro que deseas eliminar esta sesión de ${session.activityType.label}? Esta acción no se puede deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_delete_session_button'),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
  }

  void _deleteSession(BuildContext context, WorkoutSession session) {
    final String? id = session.id;
    if (id == null || id.isEmpty) return;
    context.read<HistoryBloc>().add(DeleteWorkoutSession(id));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return BlocConsumer<HistoryBloc, HistoryState>(
      listenWhen: (HistoryState previous, HistoryState current) =>
          previous.successMessage != current.successMessage ||
          previous.errorMessage != current.errorMessage,
      listener: (BuildContext context, HistoryState state) {
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        if (state.successMessage != null) {
          final bool isCreateFeedback = state.lastCreatedSession != null;
          if (!isCreateFeedback || widget.showCreateFeedback) {
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.successMessage!),
                  backgroundColor: colorScheme.primary,
                ),
              );
            context.read<HistoryBloc>().add(const ClearHistoryFeedback());
          }
        } else if (state.errorMessage != null && state.sessions.isNotEmpty) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                backgroundColor: colorScheme.error,
              ),
            );
          context.read<HistoryBloc>().add(const ClearHistoryFeedback());
        }
      },
      builder: (BuildContext context, HistoryState state) {
        if (state.isLoading && state.sessions.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state.status == HistoryStatus.error && state.sessions.isEmpty) {
          return _HistoryErrorView(
            message: state.errorMessage ??
                'No se pudo cargar el historial de actividad.',
            onRetry: () {
              context.read<HistoryBloc>().add(const LoadWorkoutHistory());
            },
          );
        }

        if (state.sessions.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async {
              context.read<HistoryBloc>().add(const LoadWorkoutHistory());
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: const [
                SizedBox(height: 64),
                _HistoryEmptyView(),
              ],
            ),
          );
        }

        return Column(
          children: [
            if (state.isSubmitting)
              const LinearProgressIndicator(minHeight: 3),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  context.read<HistoryBloc>().add(const LoadWorkoutHistory());
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  itemCount: state.sessions.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (BuildContext context, int index) {
                    if (index == 0) {
                      return _HistorySummaryHeader(state: state);
                    }
                    final WorkoutSession session = state.sessions[index - 1];
                    return WorkoutSessionCard(
                      session: session,
                      onEdit: () => _handleEdit(context, session),
                      onConfirmDelete: () => _confirmDelete(context, session),
                      onDeleted: () => _deleteSession(context, session),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HistorySummaryHeader extends StatelessWidget {
  final HistoryState state;

  const _HistorySummaryHeader({required this.state});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SummaryStat(
              label: 'Sesiones',
              value: '${state.sessions.length}',
              textTheme: textTheme,
              colorScheme: colorScheme,
            ),
          ),
          Expanded(
            child: _SummaryStat(
              label: 'Pasos totales',
              value: '${state.totalSteps}',
              textTheme: textTheme,
              colorScheme: colorScheme,
            ),
          ),
          Expanded(
            child: _SummaryStat(
              label: 'Distancia',
              value: '${state.totalDistanceKm.toStringAsFixed(2)} km',
              textTheme: textTheme,
              colorScheme: colorScheme,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.textTheme,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          style: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

class _HistoryEmptyView extends StatelessWidget {
  const _HistoryEmptyView();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 36,
          backgroundColor: colorScheme.surfaceContainerHighest,
          child: Icon(
            Icons.history_toggle_off,
            size: 36,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Aún no tienes sesiones guardadas',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Registra tu actividad con los sensores o el mapa GPS y presiona "Finalizar y Guardar Sesión".',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _HistoryErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _HistoryErrorView({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: colorScheme.error,
            ),
            const SizedBox(height: 14),
            Text(
              'No se pudo cargar el historial',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
