import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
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
      barrierColor: AppColors.evergreenDeep.withValues(alpha: 0.55),
      builder: (BuildContext dialogContext) {
        final TextTheme textTheme = Theme.of(dialogContext).textTheme;
        return AlertDialog(
          backgroundColor: AppColors.ivory,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.flareBorder, width: 1.4),
          ),
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.flareTint,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.flareBorder),
                ),
                child: const Icon(
                  Icons.delete_forever_outlined,
                  color: AppColors.flare,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Eliminar sesión',
                  style: textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.evergreen,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            '¿Seguro que deseas eliminar esta sesión de ${session.activityType.label}? Esta acción no se puede deshacer.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.evergreenMuted,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.evergreenMuted,
              ),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_delete_session_button'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flare,
                foregroundColor: AppColors.pureWhite,
              ),
              onPressed: () {
                unawaited(HapticFeedback.mediumImpact());
                Navigator.of(dialogContext).pop(true);
              },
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
                  backgroundColor: AppColors.evergreen,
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
                backgroundColor: AppColors.flare,
              ),
            );
          context.read<HistoryBloc>().add(const ClearHistoryFeedback());
        }
      },
      builder: (BuildContext context, HistoryState state) {
        if (state.isLoading && state.sessions.isEmpty) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.evergreen),
          );
        }

        if (state.status == HistoryStatus.error && state.sessions.isEmpty) {
          return _HistoryErrorView(
            message: state.errorMessage ??
                'No se pudo cargar el historial de actividad.',
            onRetry: () {
              unawaited(HapticFeedback.mediumImpact());
              context.read<HistoryBloc>().add(const LoadWorkoutHistory());
            },
          );
        }

        if (state.sessions.isEmpty) {
          return RefreshIndicator(
            color: AppColors.evergreen,
            backgroundColor: AppColors.ivory,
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
              const LinearProgressIndicator(
                minHeight: 3,
                color: AppColors.evergreen,
                backgroundColor: AppColors.evergreenTint,
              ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.evergreen,
                backgroundColor: AppColors.ivory,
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.evergreen,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.evergreenDeep.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _SummaryStat(
                label: 'Sesiones',
                value: '${state.sessions.length}',
                textTheme: textTheme,
              ),
            ),
            VerticalDivider(
              width: 16,
              thickness: 1,
              color: AppColors.ivory.withValues(alpha: 0.18),
            ),
            Expanded(
              child: _SummaryStat(
                label: 'Pasos totales',
                value: '${state.totalSteps}',
                textTheme: textTheme,
              ),
            ),
            VerticalDivider(
              width: 16,
              thickness: 1,
              color: AppColors.ivory.withValues(alpha: 0.18),
            ),
            Expanded(
              child: _SummaryStat(
                label: 'Distancia',
                value: '${state.totalDistanceKm.toStringAsFixed(2)} km',
                textTheme: textTheme,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final TextTheme textTheme;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.textTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: AppTheme.tabular(
              textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.ivory,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: textTheme.labelSmall?.copyWith(
            color: AppColors.ivory.withValues(alpha: 0.80),
            fontWeight: FontWeight.w600,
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.evergreenTint,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.evergreenBorder),
            ),
            child: const Icon(
              Icons.history_toggle_off,
              size: 34,
              color: AppColors.evergreen,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Aún no tienes sesiones guardadas',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.evergreen,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Inicia un recorrido en el mapa GPS y al finalizarlo se guardará automáticamente aquí.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.evergreenMuted,
              height: 1.4,
            ),
          ),
        ],
      ),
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.flareTint,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.flareBorder, width: 1.3),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: AppColors.flare,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  size: 30,
                  color: AppColors.pureWhite,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'No se pudo cargar el historial',
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.flareDeep,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.flareDeep,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.flare,
                  foregroundColor: AppColors.pureWhite,
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
