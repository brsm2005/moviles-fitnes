import 'package:geolocator/geolocator.dart';

import '../../domain/entities/location_point.dart';

/// Excepción lanzada cuando los servicios de ubicación (GPS) del dispositivo están desactivados.
class GpsServiceDisabledException implements Exception {
  final String message;

  const GpsServiceDisabledException([
    this.message =
        'El servicio de ubicación (GPS) está desactivado. Actívalo para continuar.',
  ]);

  @override
  String toString() => 'GpsServiceDisabledException: $message';
}

/// Excepción lanzada cuando los permisos de ubicación son denegados.
class GpsPermissionDeniedException implements Exception {
  final String message;
  final bool isPermanentlyDenied;

  const GpsPermissionDeniedException(
    this.message, {
    this.isPermanentlyDenied = false,
  });

  @override
  String toString() => 'GpsPermissionDeniedException: $message';
}

/// Contrato de la fuente de datos GPS en la capa de datos.
abstract class GpsDataSource {
  /// Indica si el servicio de ubicación del dispositivo está habilitado.
  Future<bool> isLocationServiceEnabled();

  /// Consulta el estado actual del permiso de ubicación.
  Future<LocationPermission> checkPermission();

  /// Solicita permiso de ubicación al usuario.
  Future<LocationPermission> requestPermission();

  /// Verifica que el GPS esté activo y los permisos concedidos (solicitándolos si aplica).
  Future<void> ensureLocationReady();

  /// Obtiene la posición GPS actual mapeada a [LocationPoint].
  Future<LocationPoint> getCurrentPosition();

  /// Emite actualizaciones de ubicación en tiempo real mapeadas a [LocationPoint].
  Stream<LocationPoint> getPositionStream();
}

/// Implementación de [GpsDataSource] basada en el plugin `geolocator`.
class GpsDataSourceImpl implements GpsDataSource {
  /// Configuración predeterminada: alta precisión y filtro de distancia de 2 metros.
  static const LocationSettings defaultLocationSettings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 2,
  );

  final LocationSettings _locationSettings;

  const GpsDataSourceImpl({
    this._locationSettings = defaultLocationSettings,
  });

  /// Configuración de ubicación utilizada para las consultas y el stream GPS.
  LocationSettings get locationSettings => _locationSettings;

  /// Mapea un [Position] de `geolocator` a la entidad de dominio [LocationPoint].
  static LocationPoint mapPositionToLocationPoint(Position position) {
    return LocationPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      speed: position.speed < 0 ? 0.0 : position.speed,
      accuracy: position.accuracy < 0 ? 0.0 : position.accuracy,
      timestamp: position.timestamp,
    );
  }

  @override
  Future<bool> isLocationServiceEnabled() {
    return Geolocator.isLocationServiceEnabled();
  }

  @override
  Future<LocationPermission> checkPermission() {
    return Geolocator.checkPermission();
  }

  @override
  Future<LocationPermission> requestPermission() {
    return Geolocator.requestPermission();
  }

  @override
  Future<void> ensureLocationReady() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const GpsServiceDisabledException();
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const GpsPermissionDeniedException(
        'Permiso de ubicación denegado por el usuario.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const GpsPermissionDeniedException(
        'Los permisos de ubicación están denegados permanentemente. Habilítalos desde la configuración del dispositivo.',
        isPermanentlyDenied: true,
      );
    }

    if (permission == LocationPermission.unableToDetermine) {
      throw const GpsPermissionDeniedException(
        'No se pudo determinar el estado de los permisos de ubicación.',
      );
    }
  }

  @override
  Future<LocationPoint> getCurrentPosition() async {
    await ensureLocationReady();
    final Position position = await Geolocator.getCurrentPosition(
      locationSettings: _locationSettings,
    );
    return mapPositionToLocationPoint(position);
  }

  @override
  Stream<LocationPoint> getPositionStream() async* {
    await ensureLocationReady();
    yield* Geolocator.getPositionStream(
      locationSettings: _locationSettings,
    ).map(mapPositionToLocationPoint);
  }
}
