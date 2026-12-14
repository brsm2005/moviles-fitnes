import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../features/steps/domain/entities/step_data.dart';

/// Servicio de síntesis de voz basado en `flutter_tts` configurado en español
/// (`es-ES` con respaldo `es-MX`).
///
/// Anuncia cambios estables de actividad física evitando avisos repetitivos y
/// emite alertas de voz inmediatas y urgentes ante la detección de caídas.
class TtsService {
  static const String defaultLanguage = 'es-ES';
  static const String fallbackLanguage = 'es-MX';
  static const MethodChannel _alertToneChannel = MethodChannel(
    'com.tuinstituto.fitness_tracker/alert_tone',
  );

  static const String walkingMessage = 'Estás caminando';
  static const String runningMessage = 'Estás corriendo';
  static const String stationaryMessage = 'Has dejado de moverte';
  static const String fallDetectedMessage =
      'Se ha detectado una caída, ¿estás bien?';
  static const String urgentFallAlertMessage =
      'No has respondido, ¿estás bien? '
      'Si no respondes abriremos el teléfono con el 911 para tu emergencia.';

  final String preferredLanguage;
  final String secondaryLanguage;
  final double speechRate;
  final double volume;
  final double pitch;

  FlutterTts? _tts;
  bool _isInitialized = false;
  String _activeLanguage;
  ActivityType? _lastAnnouncedActivity;

  TtsService({
    FlutterTts? flutterTts,
    this.preferredLanguage = defaultLanguage,
    this.secondaryLanguage = fallbackLanguage,
    this.speechRate = 0.5,
    this.volume = 1.0,
    this.pitch = 1.0,
  })  : _tts = flutterTts,
        _activeLanguage = preferredLanguage;

  /// Idioma activo configurado en el motor TTS (`es-ES` o `es-MX`).
  String get activeLanguage => _activeLanguage;

  /// Indica si el servicio ya fue inicializado.
  bool get isInitialized => _isInitialized;

  /// Último estado de actividad anunciado en voz alta.
  ActivityType? get lastAnnouncedActivity => _lastAnnouncedActivity;

  /// Devuelve la frase en español correspondiente a cada [ActivityType].
  static String messageForActivity(ActivityType activity) {
    switch (activity) {
      case ActivityType.walking:
        return walkingMessage;
      case ActivityType.running:
        return runningMessage;
      case ActivityType.stationary:
        return stationaryMessage;
      case ActivityType.fall:
        return fallDetectedMessage;
    }
  }

  FlutterTts _ensureInstance() => _tts ??= FlutterTts();

  /// Inicializa `flutter_tts`, selecciona `es-ES` o `es-MX` y configura los
  /// parámetros de voz.
  Future<void> initialize() async {
    if (_isInitialized) return;

    final FlutterTts tts = _ensureInstance();

    String selectedLanguage = preferredLanguage;
    try {
      final dynamic preferredAvailable =
          await tts.isLanguageAvailable(preferredLanguage);
      if (!_isTruthy(preferredAvailable)) {
        final dynamic secondaryAvailable =
            await tts.isLanguageAvailable(secondaryLanguage);
        if (_isTruthy(secondaryAvailable)) {
          selectedLanguage = secondaryLanguage;
        }
      }
    } on MissingPluginException {
      selectedLanguage = preferredLanguage;
    } on PlatformException {
      selectedLanguage = preferredLanguage;
    }

    _activeLanguage = selectedLanguage;

    await _safeCall(() => tts.setLanguage(_activeLanguage));
    await _safeCall(() => tts.setSpeechRate(speechRate));
    await _safeCall(() => tts.setVolume(volume));
    await _safeCall(() => tts.setPitch(pitch));
    await _safeCall(() => tts.awaitSpeakCompletion(false));

    _isInitialized = true;
  }

  /// Anuncia en voz alta un cambio de estado de actividad estable si difiere del
  /// último estado anunciado.
  ///
  /// Retorna `true` si se emitió el anuncio y `false` si se omitió por ser
  /// repetitivo.
  Future<bool> announceActivityChange(ActivityType activity) async {
    if (activity == ActivityType.fall) {
      await announceFallAlert();
      return true;
    }

    if (_lastAnnouncedActivity == activity) {
      return false;
    }

    _lastAnnouncedActivity = activity;
    unawaited(ensureMaxAlertVolume());
    await speak(messageForActivity(activity), interrupt: true);
    return true;
  }

  /// Pronuncia la alerta inicial inmediata al detectar una caída (100% volumen).
  Future<void> announceFallAlert() async {
    unawaited(ensureMaxAlertVolume());
    await speak(fallDetectedMessage, interrupt: true);
  }

  /// Pronuncia la alerta secundaria urgente cuando transcurren 15 segundos sin
  /// respuesta del usuario (100% volumen).
  Future<void> announceUrgentFallAlert() async {
    unawaited(ensureMaxAlertVolume());
    await speak(urgentFallAlertMessage, interrupt: true);
  }

  /// Eleva al 100% el volumen del motor TTS y de los canales de audio de alerta
  /// en Android (`STREAM_MUSIC` y `STREAM_ALARM`) para garantizar audibilidad.
  Future<void> ensureMaxAlertVolume() async {
    try {
      await _alertToneChannel.invokeMethod<bool>('ensureMaxVolume');
    } on MissingPluginException {
      // Permitir pruebas sin canal nativo.
    } on PlatformException {
      // No interrumpir la alerta si el sistema restringe el volumen.
    } catch (_) {
      // Ignorar errores inesperados de audio.
    }

    if (_tts != null) {
      await _safeCall(() => _tts!.setVolume(1.0));
    }
  }

  /// Restaura el volumen del sistema tras confirmar una alerta de caída.
  Future<void> restoreAlertVolume() async {
    try {
      await _alertToneChannel.invokeMethod<bool>('restoreVolume');
    } on MissingPluginException {
      // Ignorar en entornos sin canal nativo.
    } on PlatformException {
      // Ignorar.
    } catch (_) {
      // Ignorar.
    }
  }

  /// Pronuncia un texto arbitrario, inicializando el motor si es necesario.
  Future<void> speak(String text, {bool interrupt = false}) async {
    if (text.trim().isEmpty) return;
    if (!_isInitialized) {
      await initialize();
    }

    final FlutterTts tts = _ensureInstance();
    if (interrupt) {
      await _safeCall(tts.stop);
    }
    await _safeCall(() => tts.speak(text));
  }

  /// Detiene cualquier locución en curso.
  Future<void> stop() async {
    final FlutterTts? tts = _tts;
    if (tts == null) return;
    await _safeCall(tts.stop);
  }

  /// Reinicia el registro del último estado anunciado (por ejemplo, al reiniciar
  /// una sesión de monitoreo).
  void resetLastAnnouncedActivity([ActivityType? initialActivity]) {
    _lastAnnouncedActivity = initialActivity;
  }

  /// Libera recursos deteniendo cualquier reproducción activa.
  Future<void> dispose() async {
    await stop();
    _lastAnnouncedActivity = null;
  }

  bool _isTruthy(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return false;
  }

  Future<void> _safeCall(Future<dynamic> Function() action) async {
    try {
      await action();
    } on MissingPluginException {
      // Permite ejecutar en entornos sin canal nativo registrado (p. ej. tests).
    } on PlatformException {
      // Evita que un error puntual del motor nativo interrumpa el monitoreo.
    }
  }
}
