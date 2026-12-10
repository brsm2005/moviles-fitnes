import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuración e inicialización de Supabase (BaaS).
///
/// Las credenciales se pueden inyectar en tiempo de compilación mediante:
/// `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static String get effectiveKey =>
      publishableKey.trim().isNotEmpty ? publishableKey.trim() : anonKey.trim();

  static bool _isInitialized = false;

  /// Indica si se proporcionaron URL y llave pública válidas para Supabase.
  static bool get isConfigured => url.trim().isNotEmpty && effectiveKey.isNotEmpty;

  /// Indica si [Supabase.initialize] completó correctamente en esta ejecución.
  static bool get isInitialized => _isInitialized;

  /// Inicializa [Supabase] una sola vez si existen credenciales configuradas.
  static Future<bool> initialize({
    String? overrideUrl,
    String? overrideAnonKey,
  }) async {
    if (_isInitialized) return true;

    final String effectiveUrl = (overrideUrl ?? url).trim();
    final String key = (overrideAnonKey ?? effectiveKey).trim();

    if (effectiveUrl.isEmpty || key.isEmpty) {
      return false;
    }

    await Supabase.initialize(
      url: effectiveUrl,
      publishableKey: key,
    );
    _isInitialized = true;
    return true;
  }

  /// Devuelve la instancia activa de [SupabaseClient] si Supabase fue inicializado.
  static SupabaseClient? get clientOrNull {
    if (!_isInitialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }
}
