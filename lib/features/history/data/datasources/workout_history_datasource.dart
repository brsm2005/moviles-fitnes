import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/workout_session.dart';
import '../models/workout_session_model.dart';

/// Excepción controlada para errores de acceso al historial en Supabase.
class WorkoutHistoryException implements Exception {
  final String message;
  final Object? cause;

  const WorkoutHistoryException(this.message, {this.cause});

  @override
  String toString() => message;
}

/// Contrato de acceso a datos para operaciones CRUD de sesiones de entrenamiento.
abstract class WorkoutHistoryDataSource {
  /// Inserta una nueva sesión en `workout_sessions` y devuelve el registro creado.
  Future<WorkoutSessionModel> createSession(WorkoutSessionModel session);

  /// Obtiene todas las sesiones ordenadas por `created_at` descendente.
  Future<List<WorkoutSessionModel>> getSessions();

  /// Actualiza el tipo de actividad y/o la nota de una sesión existente.
  Future<WorkoutSessionModel> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  });

  /// Elimina una sesión existente por su identificador.
  Future<void> deleteSession(String id);
}

/// Implementación de [WorkoutHistoryDataSource] usando `supabase_flutter`.
class WorkoutHistoryDataSourceImpl implements WorkoutHistoryDataSource {
  static const String tableName = 'workout_sessions';

  final SupabaseClient? _client;
  final SupabaseClient Function()? _clientProvider;

  const WorkoutHistoryDataSourceImpl({
    this._client,
    this._clientProvider,
  });

  SupabaseClient _resolveClient() {
    final SupabaseClient? directClient = _client;
    if (directClient != null) return directClient;

    final SupabaseClient Function()? provider = _clientProvider;
    if (provider != null) return provider();

    try {
      return Supabase.instance.client;
    } catch (error) {
      throw WorkoutHistoryException(
        'Supabase no está inicializado. Configura SUPABASE_URL y SUPABASE_ANON_KEY para usar el historial en la nube.',
        cause: error,
      );
    }
  }

  @override
  Future<WorkoutSessionModel> createSession(WorkoutSessionModel session) async {
    try {
      final SupabaseClient client = _resolveClient();
      final Map<String, dynamic> response = await client
          .from(tableName)
          .insert(session.toInsertJson())
          .select()
          .single();

      return WorkoutSessionModel.fromJson(response);
    } on WorkoutHistoryException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WorkoutHistoryException(
        'Error al guardar la sesión en Supabase: ${error.message}',
        cause: error,
      );
    } catch (error) {
      throw WorkoutHistoryException(
        'No se pudo guardar la sesión de entrenamiento: $error',
        cause: error,
      );
    }
  }

  @override
  Future<List<WorkoutSessionModel>> getSessions() async {
    try {
      final SupabaseClient client = _resolveClient();
      final List<dynamic> response = await client
          .from(tableName)
          .select()
          .order('created_at', ascending: false);

      return response
          .map(
            (dynamic row) => WorkoutSessionModel.fromJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
    } on WorkoutHistoryException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WorkoutHistoryException(
        'Error al cargar el historial desde Supabase: ${error.message}',
        cause: error,
      );
    } catch (error) {
      throw WorkoutHistoryException(
        'No se pudo obtener el historial de sesiones: $error',
        cause: error,
      );
    }
  }

  @override
  Future<WorkoutSessionModel> updateSession({
    required String id,
    required WorkoutActivityType activityType,
    String? notes,
  }) async {
    if (id.trim().isEmpty) {
      throw const WorkoutHistoryException(
        'El identificador de la sesión es obligatorio para actualizar.',
      );
    }

    final String? normalizedNotes =
        (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null;

    try {
      final SupabaseClient client = _resolveClient();
      final Map<String, dynamic> response = await client
          .from(tableName)
          .update(<String, dynamic>{
            'activity_type': activityType.label,
            'notes': normalizedNotes,
          })
          .eq('id', id)
          .select()
          .single();

      return WorkoutSessionModel.fromJson(response);
    } on WorkoutHistoryException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WorkoutHistoryException(
        'Error al actualizar la sesión en Supabase: ${error.message}',
        cause: error,
      );
    } catch (error) {
      throw WorkoutHistoryException(
        'No se pudo actualizar la sesión de entrenamiento: $error',
        cause: error,
      );
    }
  }

  @override
  Future<void> deleteSession(String id) async {
    if (id.trim().isEmpty) {
      throw const WorkoutHistoryException(
        'El identificador de la sesión es obligatorio para eliminar.',
      );
    }

    try {
      final SupabaseClient client = _resolveClient();
      await client.from(tableName).delete().eq('id', id);
    } on WorkoutHistoryException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WorkoutHistoryException(
        'Error al eliminar la sesión en Supabase: ${error.message}',
        cause: error,
      );
    } catch (error) {
      throw WorkoutHistoryException(
        'No se pudo eliminar la sesión de entrenamiento: $error',
        cause: error,
      );
    }
  }
}
