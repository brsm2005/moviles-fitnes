import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contacto de emergencia configurado por el usuario para recibir un SMS
/// automático ante una caída sin respuesta.
class EmergencyContact extends Equatable {
  final String name;
  final String phone;

  const EmergencyContact({
    required this.name,
    required this.phone,
  });

  /// Número limpio para envío por SMS (preserva un `+` inicial si existe y
  /// elimina espacios, guiones o paréntesis). Funciona con números locales
  /// (ej. `0991234567`) e internacionales (ej. `+593991234567`).
  String get normalizedSmsPhone {
    final String trimmed = phone.trim();
    final bool hasLeadingPlus = trimmed.startsWith('+');
    final String digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return hasLeadingPlus ? '+$digits' : digits;
  }

  /// Dígitos puros sin prefijo `+`.
  String get digitsOnly => phone.replaceAll(RegExp(r'[^0-9]'), '');

  bool get isValid => digitsOnly.length >= 7;

  String get displayLabel => name.trim().isNotEmpty ? name.trim() : phone.trim();

  @override
  List<Object?> get props => [name, phone];
}

/// Resultado del intento de envío automático de SMS de emergencia.
class EmergencySmsResult extends Equatable {
  final bool success;
  final String message;

  const EmergencySmsResult({
    required this.success,
    required this.message,
  });

  @override
  List<Object?> get props => [success, message];
}

/// Gestiona la persistencia local del contacto de emergencia, el selector nativo
/// de contactos en Android y el envío automático de SMS mediante `SmsManager`.
class EmergencyContactService {
  static const String defaultFallSmsMessage =
      'Este es un mensaje automático de la aplicación Fitness Tracker, '
      'hemos detectado una posible caída del usuario y no ha respondido a la alerta generada en la APP. '
      'Ponte en contacto para confirmar.';

  static const String _prefNameKey = 'emergency_contact_name';
  static const String _prefPhoneKey = 'emergency_contact_phone';

  static const MethodChannel _emergencyChannel = MethodChannel(
    'com.tuinstituto.fitness_tracker/emergency_contact',
  );

  final Future<SharedPreferences> Function() _prefsProvider;
  final Future<bool> Function() _smsPermissionRequester;
  final Future<({double latitude, double longitude})?> Function()
      _locationProvider;

  EmergencyContactService({
    Future<SharedPreferences> Function()? prefsProvider,
    Future<bool> Function()? smsPermissionRequester,
    Future<({double latitude, double longitude})?> Function()? locationProvider,
  })  : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _smsPermissionRequester =
            smsPermissionRequester ?? _defaultRequestSmsPermission,
        _locationProvider = locationProvider ?? _defaultFetchCurrentLocation;

  /// Construye el texto del SMS de caída añadiendo un enlace directo de Google
  /// Maps cuando se dispone de coordenadas GPS.
  static String buildFallSmsMessage({
    String baseMessage = defaultFallSmsMessage,
    double? latitude,
    double? longitude,
  }) {
    if (latitude == null || longitude == null) {
      return baseMessage;
    }
    final String lat = latitude.toStringAsFixed(6);
    final String lon = longitude.toStringAsFixed(6);
    return '$baseMessage Ubicación actual: https://maps.google.com/?q=$lat,$lon';
  }

  static Future<({double latitude, double longitude})?>
      _defaultFetchCurrentLocation() async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      final LocationPermission permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }

      try {
        final Position current = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        );
        return (latitude: current.latitude, longitude: current.longitude);
      } catch (_) {
        // Si el GPS tarda demasiado en interiores, usar la última posición conocida.
        final Position? lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          return (latitude: lastKnown.latitude, longitude: lastKnown.longitude);
        }
        return null;
      }
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _defaultRequestSmsPermission() async {
    try {
      final PermissionStatus current = await Permission.sms.status;
      if (current.isGranted) return true;
      final PermissionStatus requested = await Permission.sms.request();
      return requested.isGranted;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Solicita el permiso `SEND_SMS` al usuario de forma anticipada (al guardar
  /// el contacto de emergencia) para que el envío automático funcione sin
  /// requerir interacción durante una caída.
  Future<bool> requestSmsPermission() => _smsPermissionRequester();

  /// Carga el contacto de emergencia guardado localmente, o `null` si no existe.
  Future<EmergencyContact?> loadContact() async {
    try {
      final SharedPreferences prefs = await _prefsProvider();
      final String name = (prefs.getString(_prefNameKey) ?? '').trim();
      final String phone = (prefs.getString(_prefPhoneKey) ?? '').trim();
      if (phone.isEmpty) return null;
      return EmergencyContact(name: name, phone: phone);
    } catch (_) {
      return null;
    }
  }

  /// Guarda o actualiza el contacto de emergencia en el dispositivo.
  Future<void> saveContact(EmergencyContact contact) async {
    final SharedPreferences prefs = await _prefsProvider();
    await prefs.setString(_prefNameKey, contact.name.trim());
    await prefs.setString(_prefPhoneKey, contact.phone.trim());
  }

  /// Elimina el contacto de emergencia guardado.
  Future<void> clearContact() async {
    final SharedPreferences prefs = await _prefsProvider();
    await prefs.remove(_prefNameKey);
    await prefs.remove(_prefPhoneKey);
  }

  /// Abre el selector nativo de contactos del teléfono (sin requerir permiso
  /// peligroso `READ_CONTACTS` en Android) y devuelve el contacto elegido.
  Future<EmergencyContact?> pickContactFromDevice() async {
    try {
      final Map<dynamic, dynamic>? raw = await _emergencyChannel
          .invokeMethod<Map<dynamic, dynamic>>('pickContact');
      if (raw == null) return null;
      final String name = (raw['name'] as String? ?? '').trim();
      final String phone = (raw['phone'] as String? ?? '').trim();
      if (phone.isEmpty) return null;
      return EmergencyContact(name: name, phone: phone);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Envía automáticamente un SMS en segundo plano al [contact] de emergencia
  /// mediante el `SmsManager` nativo de Android (funciona incluso sin internet),
  /// adjuntando la ubicación actual del usuario cuando el GPS está disponible.
  Future<EmergencySmsResult> sendAutomaticFallSms(
    EmergencyContact contact, {
    String message = defaultFallSmsMessage,
    bool includeLocation = true,
  }) async {
    if (!contact.isValid) {
      return const EmergencySmsResult(
        success: false,
        message: 'El número del contacto de emergencia no es válido.',
      );
    }

    final bool granted = await requestSmsPermission();
    if (!granted) {
      return const EmergencySmsResult(
        success: false,
        message:
            'No se pudo enviar el SMS automático: falta el permiso de SMS.',
      );
    }

    ({double latitude, double longitude})? coordinates;
    if (includeLocation) {
      try {
        coordinates = await _locationProvider();
      } catch (_) {
        coordinates = null;
      }
    }

    final String fullMessage = buildFallSmsMessage(
      baseMessage: message,
      latitude: coordinates?.latitude,
      longitude: coordinates?.longitude,
    );

    try {
      final bool? sent = await _emergencyChannel.invokeMethod<bool>(
        'sendSms',
        <String, dynamic>{
          'phone': contact.normalizedSmsPhone,
          'message': fullMessage,
        },
      );

      if (sent == true) {
        return EmergencySmsResult(
          success: true,
          message: coordinates != null
              ? 'Se envió un SMS automático con tu ubicación a ${contact.displayLabel}.'
              : 'Se envió un SMS automático de alerta a ${contact.displayLabel}.',
        );
      }

      return const EmergencySmsResult(
        success: false,
        message: 'No se pudo enviar el SMS automático de emergencia.',
      );
    } on PlatformException catch (error) {
      return EmergencySmsResult(
        success: false,
        message: error.message ??
            'No se pudo enviar el SMS automático de emergencia.',
      );
    } on MissingPluginException {
      return const EmergencySmsResult(
        success: false,
        message: 'El envío automático de SMS solo está disponible en Android.',
      );
    } catch (error) {
      return EmergencySmsResult(
        success: false,
        message: 'No se pudo enviar el SMS automático: $error',
      );
    }
  }
}
