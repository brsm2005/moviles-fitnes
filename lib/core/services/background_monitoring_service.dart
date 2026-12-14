import 'dart:async';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Modos de operación en segundo plano seleccionables por el usuario.
enum BackgroundMonitoringMode {
  /// Los sensores y el mapa funcionan en segundo plano solo cuando se inicia un
  /// recorrido; sin recorrido, los sensores operan únicamente dentro de la app.
  automatic,

  /// Los sensores de actividad permanecen activos en segundo plano incluso sin
  /// un recorrido iniciado y las alertas llegan como notificaciones de la app.
  alwaysOn,
}

extension BackgroundMonitoringModeX on BackgroundMonitoringMode {
  String get storageValue {
    switch (this) {
      case BackgroundMonitoringMode.automatic:
        return 'automatic';
      case BackgroundMonitoringMode.alwaysOn:
        return 'always_on';
    }
  }

  String get label {
    switch (this) {
      case BackgroundMonitoringMode.automatic:
        return 'Automático';
      case BackgroundMonitoringMode.alwaysOn:
        return 'Siempre encendido';
    }
  }

  static BackgroundMonitoringMode fromStorage(String? value) {
    if (value == BackgroundMonitoringMode.alwaysOn.storageValue) {
      return BackgroundMonitoringMode.alwaysOn;
    }
    return BackgroundMonitoringMode.automatic;
  }
}

/// Resultado de la solicitud de permisos necesarios para segundo plano.
class BackgroundPermissionsResult {
  final bool notificationsGranted;
  final bool activityRecognitionGranted;

  const BackgroundPermissionsResult({
    required this.notificationsGranted,
    required this.activityRecognitionGranted,
  });
}

/// Coordina el modo de segundo plano persistido, los permisos de notificaciones
/// y actividad, y la comunicación con el Foreground Service nativo de Android.
class BackgroundMonitoringService {
  static const String channelName =
      'com.tuinstituto.fitness_tracker/background_monitoring';
  static const String prefModeKey = 'background_monitoring_mode';

  final MethodChannel _channel;
  final Future<SharedPreferences> Function() _prefsProvider;
  final Future<bool> Function() _notificationPermissionRequester;
  final Future<bool> Function() _activityPermissionRequester;

  final StreamController<void> _fallAcknowledgeController =
      StreamController<void>.broadcast();

  bool _handlerAttached = false;

  BackgroundMonitoringService({
    MethodChannel? channel,
    Future<SharedPreferences> Function()? prefsProvider,
    Future<bool> Function()? notificationPermissionRequester,
    Future<bool> Function()? activityPermissionRequester,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _notificationPermissionRequester =
            notificationPermissionRequester ?? _defaultRequestNotifications,
        _activityPermissionRequester =
            activityPermissionRequester ?? _defaultRequestActivityRecognition;

  /// Stream emitido cuando el usuario toca "Sí, estoy bien" desde la
  /// notificación nativa de caída.
  Stream<void> get onFallAcknowledgedFromNotification {
    _attachMethodCallHandler();
    return _fallAcknowledgeController.stream;
  }

  void _attachMethodCallHandler() {
    if (_handlerAttached) return;
    _handlerAttached = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onFallAcknowledgedFromNotification') {
        if (!_fallAcknowledgeController.isClosed) {
          _fallAcknowledgeController.add(null);
        }
      }
      return null;
    });
  }

  static Future<bool> _defaultRequestNotifications() async {
    try {
      final PermissionStatus current = await Permission.notification.status;
      if (current.isGranted) return true;
      final PermissionStatus requested = await Permission.notification.request();
      return requested.isGranted;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _defaultRequestActivityRecognition() async {
    try {
      final PermissionStatus current =
          await Permission.activityRecognition.status;
      if (current.isGranted) return true;
      final PermissionStatus requested =
          await Permission.activityRecognition.request();
      return requested.isGranted;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Carga el modo de segundo plano guardado localmente (por defecto: automático).
  Future<BackgroundMonitoringMode> loadMode() async {
    try {
      final SharedPreferences prefs = await _prefsProvider();
      return BackgroundMonitoringModeX.fromStorage(
        prefs.getString(prefModeKey),
      );
    } catch (_) {
      return BackgroundMonitoringMode.automatic;
    }
  }

  /// Persiste la preferencia de modo de segundo plano elegida por el usuario.
  Future<void> saveMode(BackgroundMonitoringMode mode) async {
    try {
      final SharedPreferences prefs = await _prefsProvider();
      await prefs.setString(prefModeKey, mode.storageValue);
    } catch (_) {
      // No interrumpir el flujo si SharedPreferences no está disponible.
    }
  }

  /// Solicita permiso de notificaciones (Android 13+) y, cuando aplica,
  /// reconocimiento de actividad física para el servicio en segundo plano.
  Future<BackgroundPermissionsResult> requestPermissions({
    required bool forAlwaysOn,
  }) async {
    final bool notificationsGranted = await _notificationPermissionRequester();
    final bool activityGranted = forAlwaysOn
        ? await _activityPermissionRequester()
        : true;
    return BackgroundPermissionsResult(
      notificationsGranted: notificationsGranted,
      activityRecognitionGranted: activityGranted,
    );
  }

  /// Inicia el Foreground Service nativo con la notificación persistente.
  Future<bool> startService({
    required String title,
    required String body,
    required bool includeLocation,
  }) async {
    _attachMethodCallHandler();
    return _invokeBool(
      'startService',
      <String, dynamic>{
        'title': title,
        'body': body,
        'includeLocation': includeLocation,
      },
    );
  }

  /// Actualiza el contenido y tipo del Foreground Service en curso.
  Future<bool> updateService({
    required String title,
    required String body,
    required bool includeLocation,
  }) async {
    _attachMethodCallHandler();
    return _invokeBool(
      'updateService',
      <String, dynamic>{
        'title': title,
        'body': body,
        'includeLocation': includeLocation,
      },
    );
  }

  /// Detiene el Foreground Service nativo y retira su notificación persistente.
  Future<bool> stopService() {
    return _invokeBool('stopService');
  }

  /// Indica si el Foreground Service nativo está activo actualmente.
  Future<bool> isServiceRunning() {
    return _invokeBool('isServiceRunning');
  }

  /// Muestra una notificación de alerta por cambio de actividad en segundo plano.
  Future<bool> showActivityAlertNotification({
    required String title,
    required String body,
  }) {
    return _invokeBool(
      'showActivityAlertNotification',
      <String, dynamic>{
        'title': title,
        'body': body,
      },
    );
  }

  /// Muestra o actualiza una notificación de alta prioridad ante una caída.
  Future<bool> showFallAlertNotification({
    required String title,
    required String body,
    bool urgent = false,
  }) {
    _attachMethodCallHandler();
    return _invokeBool(
      'showFallAlertNotification',
      <String, dynamic>{
        'title': title,
        'body': body,
        'urgent': urgent,
      },
    );
  }

  /// Cancela la notificación de caída cuando el usuario confirma estar bien.
  Future<void> cancelFallAlertNotification() async {
    await _invokeBool('cancelFallAlertNotification');
  }

  /// Verifica si quedó una confirmación de caída pendiente desde la notificación.
  Future<bool> consumePendingFallAcknowledge() {
    return _invokeBool('consumePendingFallAcknowledge');
  }

  Future<bool> _invokeBool(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    try {
      final bool? result =
          await _channel.invokeMethod<bool>(method, arguments);
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> dispose() async {
    if (_handlerAttached) {
      _channel.setMethodCallHandler(null);
      _handlerAttached = false;
    }
    if (!_fallAcknowledgeController.isClosed) {
      await _fallAcknowledgeController.close();
    }
  }
}
