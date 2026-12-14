import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
import '../../data/datasources/gps_datasource.dart';
import '../../domain/entities/location_point.dart';

/// [CustomPainter] que renderiza en tiempo real una ruta GPS con punto inicial
/// verde, posición actual azul durante el recorrido y punto final rojo al
/// finalizar, alineándose pixel a pixel con los tiles Web Mercator de
/// OpenStreetMap cuando se proporcionan las coordenadas de viewport.
class RoutePainter extends CustomPainter {
  final List<LocationPoint> points;
  final Color routeColor;
  final Color startPointColor;
  final Color currentPointColor;
  final Color endPointColor;
  final Color gridColor;
  final double strokeWidth;
  final double padding;
  final bool showGrid;
  final bool isRouteFinished;
  final double? mapCenterLat;
  final double? mapCenterLon;
  final int? mapZoom;

  const RoutePainter({
    required this.points,
    this.routeColor = AppColors.evergreen,
    this.startPointColor = Colors.green,
    this.currentPointColor = AppColors.evergreenMid,
    this.endPointColor = Colors.red,
    this.gridColor = const Color(0x1F003D05),
    this.strokeWidth = 4.5,
    this.padding = 28.0,
    this.showGrid = true,
    this.isRouteFinished = true,
    this.mapCenterLat,
    this.mapCenterLon,
    this.mapZoom,
  });

  /// Convierte coordenadas geográficas `(lat, lon)` a coordenadas de píxel
  /// global en proyección Web Mercator (EPSG:3857) para el nivel de [zoom].
  static Offset latLngToWorldPixel(double lat, double lon, int zoom) {
    final double clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final double worldSize = 256.0 * (1 << zoom);
    final double x = (lon + 180.0) / 360.0 * worldSize;
    final double latRad = clampedLat * pi / 180.0;
    final double y =
        (1.0 - log(tan(latRad) + 1.0 / cos(latRad)) / pi) / 2.0 * worldSize;
    return Offset(x, y);
  }

  /// Calcula el centro geográfico y el nivel de zoom Web Mercator (3..18)
  /// apropiado para encuadrar todos los [points] dentro de [size].
  static ({double centerLat, double centerLon, int zoom}) computeMapViewport(
    List<LocationPoint> points,
    Size size, {
    int defaultZoom = 17,
    int minZoom = 3,
    int maxZoom = 18,
    double padding = 40.0,
  }) {
    if (points.isEmpty) {
      return (centerLat: 0.0, centerLon: 0.0, zoom: defaultZoom);
    }
    if (points.length == 1) {
      return (
        centerLat: points.first.latitude,
        centerLon: points.first.longitude,
        zoom: defaultZoom.clamp(minZoom, maxZoom),
      );
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLon = points.first.longitude;
    double maxLon = points.first.longitude;

    for (final LocationPoint p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }

    final double centerLat = (minLat + maxLat) / 2.0;
    final double centerLon = (minLon + maxLon) / 2.0;
    final double usableWidth = max(60.0, size.width - padding * 2);
    final double usableHeight = max(60.0, size.height - padding * 2);

    int chosenZoom = minZoom;
    for (int z = defaultZoom.clamp(minZoom, maxZoom); z >= minZoom; z--) {
      final Offset topLeft = latLngToWorldPixel(maxLat, minLon, z);
      final Offset bottomRight = latLngToWorldPixel(minLat, maxLon, z);
      final double spanX = (bottomRight.dx - topLeft.dx).abs();
      final double spanY = (bottomRight.dy - topLeft.dy).abs();

      if (spanX <= usableWidth && spanY <= usableHeight) {
        chosenZoom = z;
        break;
      }
    }

    return (
      centerLat: centerLat,
      centerLon: centerLon,
      zoom: chosenZoom,
    );
  }

  /// Proyecta [points] al canvas usando la misma proyección Web Mercator que
  /// los tiles del mapa de calles.
  static List<Offset> projectPointsOnMap(
    List<LocationPoint> points,
    Size size, {
    required double centerLat,
    required double centerLon,
    required int zoom,
  }) {
    if (points.isEmpty) return const [];
    final Offset centerWorld = latLngToWorldPixel(centerLat, centerLon, zoom);
    final double viewLeft = centerWorld.dx - size.width / 2.0;
    final double viewTop = centerWorld.dy - size.height / 2.0;

    return points.map((LocationPoint p) {
      final Offset world = latLngToWorldPixel(p.latitude, p.longitude, zoom);
      return Offset(world.dx - viewLeft, world.dy - viewTop);
    }).toList();
  }

  /// Proyecta coordenadas geográficas ([LocationPoint]) al plano 2D del canvas
  /// con el norte hacia arriba y corrección de aspecto por latitud.
  static List<Offset> projectPoints(
    List<LocationPoint> points,
    Size size, {
    double padding = 28.0,
  }) {
    if (points.isEmpty) return const [];

    final Offset center = Offset(size.width / 2, size.height / 2);
    if (points.length == 1) {
      return [center];
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
    }

    final double avgLatRad = ((minLat + maxLat) / 2.0) * pi / 180.0;
    final double cosLat = cos(avgLatRad).abs().clamp(0.01, 1.0);

    final List<double> rawXs = points.map((p) => p.longitude * cosLat).toList();
    final List<double> rawYs = points.map((p) => p.latitude).toList();

    double minX = rawXs.first;
    double maxX = rawXs.first;
    double minY = rawYs.first;
    double maxY = rawYs.first;

    for (int i = 1; i < points.length; i++) {
      if (rawXs[i] < minX) minX = rawXs[i];
      if (rawXs[i] > maxX) maxX = rawXs[i];
      if (rawYs[i] < minY) minY = rawYs[i];
      if (rawYs[i] > maxY) maxY = rawYs[i];
    }

    final double spanX = maxX - minX;
    final double spanY = maxY - minY;
    const double epsilon = 1e-9;

    if (spanX < epsilon && spanY < epsilon) {
      return List<Offset>.filled(points.length, center);
    }

    final double usableWidth = max(1.0, size.width - padding * 2);
    final double usableHeight = max(1.0, size.height - padding * 2);

    final double scale;
    if (spanX < epsilon) {
      scale = usableHeight / spanY;
    } else if (spanY < epsilon) {
      scale = usableWidth / spanX;
    } else {
      scale = min(usableWidth / spanX, usableHeight / spanY);
    }

    final double contentWidth = spanX * scale;
    final double contentHeight = spanY * scale;
    final double offsetX = (size.width - contentWidth) / 2.0;
    final double offsetY = (size.height - contentHeight) / 2.0;

    return List<Offset>.generate(points.length, (int i) {
      final double x = offsetX + (rawXs[i] - minX) * scale;
      final double y = offsetY + contentHeight - (rawYs[i] - minY) * scale;
      return Offset(x, y);
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (showGrid) {
      _drawGrid(canvas, size);
    }

    if (points.isEmpty) return;

    final List<Offset> projected =
        (mapCenterLat != null && mapCenterLon != null && mapZoom != null)
            ? projectPointsOnMap(
                points,
                size,
                centerLat: mapCenterLat!,
                centerLon: mapCenterLon!,
                zoom: mapZoom!,
              )
            : projectPoints(
                points,
                size,
                padding: padding,
              );

    if (projected.length >= 2) {
      final Path path = Path()..moveTo(projected.first.dx, projected.first.dy);
      for (int i = 1; i < projected.length; i++) {
        path.lineTo(projected[i].dx, projected[i].dy);
      }

      // Trazo suave de resplandor bajo la ruta principal.
      final Paint glowPaint = Paint()
        ..color = routeColor.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 5.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      canvas.drawPath(path, glowPaint);

      // Trazo principal de la ruta.
      final Paint linePaint = Paint()
        ..color = routeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      canvas.drawPath(path, linePaint);
    }

    // Punto inicial en verde (marcado al comenzar el recorrido).
    _drawMarker(canvas, projected.first, startPointColor);

    // Mientras el recorrido está en curso, se muestra la posición actual en azul;
    // el marcador rojo de Fin solo se coloca al finalizar el recorrido.
    if (isRouteFinished) {
      if (projected.length >= 2) {
        _drawMarker(canvas, projected.last, endPointColor);
      } else {
        _drawFinishRing(canvas, projected.first, endPointColor);
      }
    } else if (projected.length >= 2) {
      _drawMarker(canvas, projected.last, currentPointColor);
    }
  }

  void _drawGrid(Canvas canvas, Size size) {
    final Paint gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    const double step = 32.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _drawMarker(Canvas canvas, Offset center, Color color) {
    // Halo semitransparente exterior.
    final Paint haloPaint = Paint()
      ..color = color.withValues(alpha: 0.26)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(center, 13.0, haloPaint);

    // Borde blanco de contraste.
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(center, 8.5, borderPaint);

    // Núcleo del marcador.
    final Paint dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(center, 6.2, dotPaint);
  }

  void _drawFinishRing(Canvas canvas, Offset center, Color color) {
    final Paint ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..isAntiAlias = true;
    canvas.drawCircle(center, 11.5, ringPaint);
  }

  @override
  bool shouldRepaint(covariant RoutePainter oldDelegate) {
    return !listEquals(oldDelegate.points, points) ||
        oldDelegate.routeColor != routeColor ||
        oldDelegate.startPointColor != startPointColor ||
        oldDelegate.currentPointColor != currentPointColor ||
        oldDelegate.endPointColor != endPointColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.padding != padding ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.isRouteFinished != isRouteFinished ||
        oldDelegate.mapCenterLat != mapCenterLat ||
        oldDelegate.mapCenterLon != mapCenterLon ||
        oldDelegate.mapZoom != mapZoom;
  }
}

/// Widget que muestra un mapa real de calles (OpenStreetMap) y dibuja encima la
/// ruta GPS en tiempo real mediante [CustomPaint] ([RoutePainter]), junto con
/// Distancia (km), Tiempo, Velocidad promedio (km/h) y Calorías.
class RouteMapWidget extends StatefulWidget {
  final Route? route;
  final GpsDataSource? gpsDataSource;
  final bool isTracking;
  final Duration? elapsedTime;
  final double mapHeight;
  final bool showControls;
  final ValueChanged<Route>? onRouteUpdated;
  final VoidCallback? onTrackingStarted;
  final ValueChanged<Route>? onTrackingFinished;
  final ValueChanged<bool>? onTrackingStateChanged;

  const RouteMapWidget({
    super.key,
    this.route,
    this.gpsDataSource,
    this.isTracking = false,
    this.elapsedTime,
    this.mapHeight = 260.0,
    bool? showControls,
    this.onRouteUpdated,
    this.onTrackingStarted,
    this.onTrackingFinished,
    this.onTrackingStateChanged,
  }) : showControls = showControls ?? (gpsDataSource != null);

  /// Formatea una [Duration] en formato `HH:MM:SS`.
  static String formatDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.clamp(0, 359999);
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  State<RouteMapWidget> createState() => _RouteMapWidgetState();
}

class _RouteMapWidgetState extends State<RouteMapWidget> {
  /// Precisión GPS máxima aceptada (en metros) para añadir puntos en ruta.
  /// Evita que lecturas imprecisas en interiores generen rayas falsas.
  static const double _maxAcceptableAccuracyMeters = 30.0;

  /// Desplazamiento mínimo absoluto (en metros) para considerar movimiento real.
  static const double _minMovementMeters = 5.0;

  /// Distancia mínima (en metros) para evaluar un salto GPS anómalo.
  static const double _minTeleportDistanceMeters = 200.0;

  /// Salto máximo absoluto permitido entre dos puntos consecutivos (50 km).
  static const double _maxSingleStepMeters = 50000.0;

  /// Velocidad máxima plausible entre dos puntos consecutivos (km/h).
  /// Permite pruebas en emulador a 4X sin aceptar teletransportaciones GPS.
  static const double _maxPlausibleJumpSpeedKmh = 180.0;

  Route _internalRoute = const Route();
  bool _internalTracking = false;
  DateTime? _trackingStartedAt;
  Duration _liveElapsed = Duration.zero;
  String? _errorMessage;
  int _zoomDelta = 0;

  StreamSubscription<LocationPoint>? _positionSubscription;
  Timer? _elapsedTimer;

  bool get _isControlled => widget.route != null && widget.gpsDataSource == null;

  Route get _effectiveRoute => _isControlled ? widget.route! : _internalRoute;

  bool get _effectiveIsTracking =>
      _isControlled ? widget.isTracking : _internalTracking;

  Duration get _effectiveDuration {
    if (widget.elapsedTime != null) {
      return widget.elapsedTime!;
    }
    if (!_isControlled && _internalTracking && _trackingStartedAt != null) {
      return _liveElapsed;
    }
    return _effectiveRoute.duration;
  }

  double get _effectiveAverageSpeed {
    final int durationMs = _effectiveDuration.inMilliseconds;
    if (durationMs <= 0) return 0.0;
    final double hours = durationMs / 3600000.0;
    return _effectiveRoute.distanceKm / hours;
  }

  @override
  void initState() {
    super.initState();
    if (widget.route != null) {
      _internalRoute = widget.route!;
    }
  }

  @override
  void didUpdateWidget(covariant RouteMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.route != null && widget.route != oldWidget.route) {
      _internalRoute = widget.route!;
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _elapsedTimer?.cancel();
    super.dispose();
  }

  Future<void> _startTracking() async {
    final GpsDataSource? dataSource = widget.gpsDataSource;
    if (dataSource == null || _internalTracking) return;

    widget.onTrackingStarted?.call();
    widget.onTrackingStateChanged?.call(true);

    setState(() {
      _errorMessage = null;
      _internalTracking = true;
      _trackingStartedAt = DateTime.now();
      _liveElapsed = Duration.zero;
      _zoomDelta = 0;
      _internalRoute = Route(startTime: _trackingStartedAt);
    });

    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_internalTracking || _trackingStartedAt == null) return;
      setState(() {
        _liveElapsed = DateTime.now().difference(_trackingStartedAt!);
      });
    });

    try {
      await dataSource.ensureLocationReady();

      final LocationPoint initialPoint = await dataSource.getCurrentPosition();
      if (!mounted || !_internalTracking) return;
      _appendPoint(initialPoint);

      _positionSubscription = dataSource.getPositionStream().listen(
        (LocationPoint point) {
          if (!mounted || !_internalTracking) return;
          _appendPoint(point);
        },
        onError: (Object error) {
          if (!mounted) return;
          _stopTracking(errorMessage: _formatError(error));
        },
      );
    } catch (error) {
      if (!mounted) return;
      _stopTracking(errorMessage: _formatError(error));
    }
  }

  bool _isAnomalousJump(LocationPoint previous, LocationPoint next) {
    final double deltaMeters = previous.distanceTo(next);
    if (deltaMeters >= _maxSingleStepMeters) {
      return true;
    }
    if (deltaMeters < _minTeleportDistanceMeters) {
      return false;
    }

    final int diffMs =
        next.timestamp.difference(previous.timestamp).abs().inMilliseconds;
    final double elapsedSeconds = max(1.0, diffMs / 1000.0);
    final double speedKmh = (deltaMeters / 1000.0) / (elapsedSeconds / 3600.0);
    return speedKmh > _maxPlausibleJumpSpeedKmh;
  }

  /// Filtra la deriva (ruido GPS) cuando el teléfono está quieto o con mala
  /// señal en interiores para evitar trazos en zigzag y distancia falsa.
  bool _isStationaryDrift(LocationPoint previous, LocationPoint next) {
    if (next.accuracy > _maxAcceptableAccuracyMeters) {
      return true;
    }

    final double deltaMeters = previous.distanceTo(next);
    final double dynamicThreshold = next.accuracy > 0
        ? max(_minMovementMeters, min(next.accuracy * 0.85, 18.0))
        : _minMovementMeters;

    if (deltaMeters < dynamicThreshold) {
      return true;
    }

    if (next.accuracy > 8.0 &&
        next.speed < 0.4 &&
        deltaMeters < next.accuracy * 1.2) {
      return true;
    }

    return false;
  }

  void _appendPoint(LocationPoint point) {
    if (_internalRoute.points.isNotEmpty) {
      final LocationPoint previous = _internalRoute.points.last;
      if (_isAnomalousJump(previous, point)) {
        if (_internalRoute.points.length == 1) {
          // El primer punto era una ubicación cacheada obsoleta (p. ej. ubicación
          // por defecto del emulador antes de reproducir la ruta): reemplazarlo.
          final DateTime restartedAt = DateTime.now();
          setState(() {
            _trackingStartedAt = restartedAt;
            _liveElapsed = Duration.zero;
            _internalRoute = Route(
              points: [point],
              startTime: restartedAt,
            );
          });
          widget.onRouteUpdated?.call(_internalRoute);
        }
        return;
      }

      if (_isStationaryDrift(previous, point)) {
        return;
      }
    }

    setState(() {
      _internalRoute = _internalRoute.addPoint(point);
    });
    widget.onRouteUpdated?.call(_internalRoute);
  }

  void _stopTracking({String? errorMessage}) {
    final bool wasTracking = _internalTracking;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;

    setState(() {
      _internalTracking = false;
      if (_internalRoute.points.isNotEmpty) {
        final DateTime now = DateTime.now();
        final DateTime lastPointTime = _internalRoute.points.last.timestamp;
        final DateTime effectiveEnd =
            lastPointTime.isAfter(now) ? lastPointTime : now;
        _internalRoute = _internalRoute.copyWith(endTime: effectiveEnd);
      }
      if (errorMessage != null) {
        _errorMessage = errorMessage;
      }
    });
    widget.onRouteUpdated?.call(_internalRoute);
    if (wasTracking) {
      widget.onTrackingStateChanged?.call(false);
    }

    if (wasTracking && errorMessage == null) {
      widget.onTrackingFinished?.call(_internalRoute);
    }
  }

  void _resetRoute() {
    final bool wasTracking = _internalTracking;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;

    setState(() {
      _internalTracking = false;
      _trackingStartedAt = null;
      _liveElapsed = Duration.zero;
      _errorMessage = null;
      _zoomDelta = 0;
      _internalRoute = const Route();
    });
    widget.onRouteUpdated?.call(_internalRoute);
    if (wasTracking) {
      widget.onTrackingStateChanged?.call(false);
    }
  }

  String _formatError(Object error) {
    if (error is GpsServiceDisabledException) return error.message;
    if (error is GpsPermissionDeniedException) return error.message;
    return 'Error al obtener la ubicación GPS: $error';
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppTelemetryTheme? telemetry =
        Theme.of(context).extension<AppTelemetryTheme>();
    final Route route = _effectiveRoute;
    final Duration duration = _effectiveDuration;
    final double averageSpeed = _effectiveAverageSpeed;
    final bool isRouteFinished =
        !_effectiveIsTracking && route.points.isNotEmpty && route.endTime != null;

    final Color routeStrokeColor = telemetry?.evergreen ?? AppColors.evergreen;
    final Color startDotColor = telemetry?.evergreen ?? Colors.green;
    final Color currentDotColor =
        telemetry?.evergreenMid ?? AppColors.evergreenMid;
    final Color endDotColor = telemetry?.flare ?? Colors.red;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Encabezado con estado en vivo o finalizado.
            Row(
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
                    Icons.route,
                    color: AppColors.evergreen,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Mapa de Ruta',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.evergreen,
                    ),
                  ),
                ),
                if (_effectiveIsTracking) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.evergreenTint,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.evergreenBorder),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LivePulseDot(
                          color: AppColors.evergreen,
                          size: 7.5,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'En vivo',
                          style: TextStyle(
                            color: AppColors.evergreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (isRouteFinished) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.flareTint,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.flareBorder),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.flag_rounded,
                          size: 13,
                          color: AppColors.flare,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Finalizado',
                          style: TextStyle(
                            color: AppColors.flareDeep,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            // Mapa real de calles (OpenStreetMap) + trazado CustomPaint con RoutePainter.
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: widget.mapHeight,
                decoration: BoxDecoration(
                  color: AppColors.ivory,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.outline, width: 1.1),
                ),
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final Size viewportSize = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    final bool hasPoints = route.points.isNotEmpty;
                    final ({double centerLat, double centerLon, int zoom})
                        baseViewport = RoutePainter.computeMapViewport(
                      route.points,
                      viewportSize,
                    );
                    final int effectiveZoom =
                        (baseViewport.zoom + _zoomDelta).clamp(3, 18);

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasPoints)
                          _OsmMapTileLayer(
                            key: const Key('osm_map_tile_layer'),
                            centerLat: baseViewport.centerLat,
                            centerLon: baseViewport.centerLon,
                            zoom: effectiveZoom,
                            viewportSize: viewportSize,
                          ),

                        CustomPaint(
                          key: const Key('route_map_custom_paint'),
                          painter: RoutePainter(
                            points: route.points,
                            routeColor: routeStrokeColor,
                            startPointColor: startDotColor,
                            currentPointColor: currentDotColor,
                            endPointColor: endDotColor,
                            gridColor: AppColors.outline.withValues(
                              alpha: 0.45,
                            ),
                            showGrid: !hasPoints,
                            isRouteFinished: isRouteFinished,
                            mapCenterLat:
                                hasPoints ? baseViewport.centerLat : null,
                            mapCenterLon:
                                hasPoints ? baseViewport.centerLon : null,
                            mapZoom: hasPoints ? effectiveZoom : null,
                          ),
                          size: Size.infinite,
                        ),

                        if (!hasPoints)
                          Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: AppColors.evergreenTint,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.evergreenBorder,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.gps_fixed,
                                      size: 26,
                                      color: AppColors.evergreen,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _effectiveIsTracking
                                        ? 'Esperando señal GPS...'
                                        : 'Inicia el recorrido para marcar tu punto de Inicio',
                                    textAlign: TextAlign.center,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: AppColors.evergreenMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Leyenda de Inicio, Actual (en vivo) y Fin.
                        Positioned(
                          left: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.ivory.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.outline),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.evergreenDeep
                                      .withValues(alpha: 0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _LegendDot(
                                  color: startDotColor,
                                  label: 'Inicio',
                                ),
                                if (_effectiveIsTracking) ...[
                                  const SizedBox(width: 10),
                                  _LegendDot(
                                    color: currentDotColor,
                                    label: 'Actual',
                                  ),
                                ],
                                const SizedBox(width: 10),
                                _LegendDot(
                                  color: endDotColor,
                                  label: 'Fin',
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Atribución de OpenStreetMap cuando se muestran tiles reales.
                        if (hasPoints)
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.ivory.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.outline.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                              child: Text(
                                '© OpenStreetMap',
                                style: textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  color: AppColors.evergreenMuted,
                                ),
                              ),
                            ),
                          ),

                        // Indicador cardinal Norte y controles de zoom.
                        Positioned(
                          right: 10,
                          top: 10,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.ivory.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.outline),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.evergreenDeep
                                          .withValues(alpha: 0.08),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  'N',
                                  style: textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.evergreen,
                                  ),
                                ),
                              ),
                              if (hasPoints) ...[
                                const SizedBox(height: 6),
                                _MapZoomButton(
                                  icon: Icons.add,
                                  tooltip: 'Acercar mapa',
                                  onPressed: effectiveZoom < 18
                                      ? () {
                                          unawaited(
                                            HapticFeedback.selectionClick(),
                                          );
                                          setState(() => _zoomDelta += 1);
                                        }
                                      : null,
                                ),
                                const SizedBox(height: 4),
                                _MapZoomButton(
                                  icon: Icons.remove,
                                  tooltip: 'Alejar mapa',
                                  onPressed: effectiveZoom > 3
                                      ? () {
                                          unawaited(
                                            HapticFeedback.selectionClick(),
                                          );
                                          setState(() => _zoomDelta -= 1);
                                        }
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.flareTint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.flareBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_off_outlined,
                      color: AppColors.flare,
                      size: 19,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.flareDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Cuadrícula 2x2 de métricas: Distancia, Tiempo, Velocidad promedio, Calorías.
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    icon: Icons.straighten,
                    label: 'Distancia',
                    value: '${route.distanceKm.toStringAsFixed(2)} km',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.timer_outlined,
                    label: 'Tiempo',
                    value: RouteMapWidget.formatDuration(duration),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    icon: Icons.speed,
                    label: 'Velocidad promedio',
                    value: '${averageSpeed.toStringAsFixed(1)} km/h',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.local_fire_department_outlined,
                    label: 'Calorías',
                    value: '${route.estimatedCalories.toStringAsFixed(0)} kcal',
                  ),
                ),
              ],
            ),

            if (widget.showControls && widget.gpsDataSource != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TactilePressScale(
                      child: FilledButton.icon(
                        onPressed: () {
                          unawaited(HapticFeedback.mediumImpact());
                          if (_internalTracking) {
                            _stopTracking();
                          } else {
                            _startTracking();
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: _internalTracking
                              ? AppColors.flare
                              : AppColors.evergreen,
                          foregroundColor: _internalTracking
                              ? AppColors.pureWhite
                              : AppColors.ivory,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: Icon(
                          _internalTracking
                              ? Icons.flag_outlined
                              : Icons.play_arrow_rounded,
                          size: 20,
                        ),
                        label: Text(
                          _internalTracking
                              ? 'Finalizar recorrido'
                              : 'Iniciar recorrido',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  if (route.points.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        unawaited(HapticFeedback.selectionClick());
                        _resetRoute();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.evergreen,
                        backgroundColor: AppColors.ivory,
                        side: const BorderSide(color: AppColors.outlineStrong),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text(
                        'Reiniciar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.evergreen,
              ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.ivory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.evergreen),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.evergreenMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTheme.tabular(
                textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.evergreen,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Capa de tiles reales de OpenStreetMap proyectados en Web Mercator para
/// mostrar calles, avenidas y referencias reales bajo la ruta GPS.
class _OsmMapTileLayer extends StatelessWidget {
  static const double _tileSize = 256.0;
  static const Map<String, String> _tileHeaders = <String, String>{
    'User-Agent': 'FitnessTrackerApp/1.0 (Android; Flutter)',
  };

  final double centerLat;
  final double centerLon;
  final int zoom;
  final Size viewportSize;

  const _OsmMapTileLayer({
    super.key,
    required this.centerLat,
    required this.centerLon,
    required this.zoom,
    required this.viewportSize,
  });

  @override
  Widget build(BuildContext context) {
    if (viewportSize.width <= 0 || viewportSize.height <= 0) {
      return const SizedBox.shrink();
    }

    final int tilesPerAxis = 1 << zoom;
    final Offset centerWorld =
        RoutePainter.latLngToWorldPixel(centerLat, centerLon, zoom);
    final double viewLeft = centerWorld.dx - viewportSize.width / 2.0;
    final double viewTop = centerWorld.dy - viewportSize.height / 2.0;

    final int minTileX = (viewLeft / _tileSize).floor();
    final int maxTileX = ((viewLeft + viewportSize.width) / _tileSize).floor();
    final int minTileY =
        (viewTop / _tileSize).floor().clamp(0, tilesPerAxis - 1);
    final int maxTileY = ((viewTop + viewportSize.height) / _tileSize)
        .floor()
        .clamp(0, tilesPerAxis - 1);

    final List<Widget> tiles = <Widget>[];
    for (int tx = minTileX; tx <= maxTileX; tx++) {
      final int wrappedX = ((tx % tilesPerAxis) + tilesPerAxis) % tilesPerAxis;
      for (int ty = minTileY; ty <= maxTileY; ty++) {
        final double left = tx * _tileSize - viewLeft;
        final double top = ty * _tileSize - viewTop;
        final String url =
            'https://tile.openstreetmap.org/$zoom/$wrappedX/$ty.png';

        tiles.add(
          Positioned(
            left: left,
            top: top,
            width: _tileSize,
            height: _tileSize,
            child: Image.network(
              url,
              headers: _tileHeaders,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        );
      }
    }

    return ColoredBox(
      color: AppColors.surfaceContainer,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: tiles,
      ),
    );
  }
}

class _MapZoomButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _MapZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.ivory.withValues(alpha: 0.94),
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.outline),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 16,
              color: onPressed != null
                  ? AppColors.evergreen
                  : AppColors.evergreenMuted.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }
}
