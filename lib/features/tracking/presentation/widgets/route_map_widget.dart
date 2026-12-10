import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import '../../data/datasources/gps_datasource.dart';
import '../../domain/entities/location_point.dart';

/// [CustomPainter] que renderiza en tiempo real una ruta GPS con punto inicial
/// verde y punto final rojo, preservando las proporciones geográficas.
class RoutePainter extends CustomPainter {
  final List<LocationPoint> points;
  final Color routeColor;
  final Color startPointColor;
  final Color endPointColor;
  final Color gridColor;
  final double strokeWidth;
  final double padding;

  const RoutePainter({
    required this.points,
    this.routeColor = const Color(0xFF00897B),
    this.startPointColor = Colors.green,
    this.endPointColor = Colors.red,
    this.gridColor = const Color(0x1F000000),
    this.strokeWidth = 4.0,
    this.padding = 28.0,
  });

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
    _drawGrid(canvas, size);

    if (points.isEmpty) return;

    final List<Offset> projected = projectPoints(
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
        ..color = routeColor.withValues(alpha: 0.22)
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

    // Punto inicial en verde.
    _drawMarker(canvas, projected.first, startPointColor);

    // Punto final en rojo cuando hay al menos dos puntos en la ruta.
    if (projected.length >= 2) {
      _drawMarker(canvas, projected.last, endPointColor);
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

  @override
  bool shouldRepaint(covariant RoutePainter oldDelegate) {
    return !listEquals(oldDelegate.points, points) ||
        oldDelegate.routeColor != routeColor ||
        oldDelegate.startPointColor != startPointColor ||
        oldDelegate.endPointColor != endPointColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.padding != padding;
  }
}

/// Widget que dibuja la ruta GPS en tiempo real mediante [CustomPaint] ([RoutePainter])
/// y muestra las métricas de Distancia (km), Tiempo, Velocidad promedio (km/h) y Calorías.
///
/// Puede operar de dos maneras:
/// 1. Modo controlado: pasando una instancia reactiva de [route] (por ejemplo desde un BLoC).
/// 2. Modo autónomo en tiempo real: pasando [gpsDataSource] para iniciar/detener el
///    seguimiento directamente desde el stream GPS de `geolocator`.
class RouteMapWidget extends StatefulWidget {
  final Route? route;
  final GpsDataSource? gpsDataSource;
  final bool isTracking;
  final Duration? elapsedTime;
  final double mapHeight;
  final bool showControls;
  final ValueChanged<Route>? onRouteUpdated;

  const RouteMapWidget({
    super.key,
    this.route,
    this.gpsDataSource,
    this.isTracking = false,
    this.elapsedTime,
    this.mapHeight = 260.0,
    bool? showControls,
    this.onRouteUpdated,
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
  Route _internalRoute = const Route();
  bool _internalTracking = false;
  DateTime? _trackingStartedAt;
  Duration _liveElapsed = Duration.zero;
  String? _errorMessage;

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

    setState(() {
      _errorMessage = null;
      _internalTracking = true;
      _trackingStartedAt = DateTime.now();
      _liveElapsed = Duration.zero;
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

  void _appendPoint(LocationPoint point) {
    setState(() {
      _internalRoute = _internalRoute.addPoint(point);
    });
    widget.onRouteUpdated?.call(_internalRoute);
  }

  void _stopTracking({String? errorMessage}) {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;

    setState(() {
      _internalTracking = false;
      if (_internalRoute.points.isNotEmpty) {
        _internalRoute = _internalRoute.copyWith(endTime: DateTime.now());
      }
      if (errorMessage != null) {
        _errorMessage = errorMessage;
      }
    });
    widget.onRouteUpdated?.call(_internalRoute);
  }

  void _resetRoute() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;

    setState(() {
      _internalTracking = false;
      _trackingStartedAt = null;
      _liveElapsed = Duration.zero;
      _errorMessage = null;
      _internalRoute = const Route();
    });
    widget.onRouteUpdated?.call(_internalRoute);
  }

  String _formatError(Object error) {
    if (error is GpsServiceDisabledException) return error.message;
    if (error is GpsPermissionDeniedException) return error.message;
    return 'Error al obtener la ubicación GPS: $error';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Route route = _effectiveRoute;
    final Duration duration = _effectiveDuration;
    final double averageSpeed = _effectiveAverageSpeed;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Encabezado con estado en vivo y leyenda Inicio / Fin.
            Row(
              children: [
                Icon(Icons.route, color: colorScheme.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mapa de Ruta',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_effectiveIsTracking)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: Colors.green),
                        SizedBox(width: 6),
                        Text(
                          'En vivo',
                          style: TextStyle(
                            color: Colors.green,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Lienzo CustomPaint con RoutePainter.
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: widget.mapHeight,
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      key: const Key('route_map_custom_paint'),
                      painter: RoutePainter(
                        points: route.points,
                        routeColor: colorScheme.primary,
                        gridColor: colorScheme.outlineVariant.withValues(
                          alpha: 0.45,
                        ),
                      ),
                      size: Size.infinite,
                    ),

                    if (route.points.isEmpty)
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.gps_fixed,
                              size: 36,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _effectiveIsTracking
                                  ? 'Esperando señal GPS...'
                                  : 'Sin puntos de ruta registrados',
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Leyenda de punto inicial verde y punto final rojo.
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surface.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _LegendDot(color: Colors.green, label: 'Inicio'),
                            SizedBox(width: 12),
                            _LegendDot(color: Colors.red, label: 'Fin'),
                          ],
                        ),
                      ),
                    ),

                    // Indicador cardinal Norte.
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colorScheme.surface.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: Text(
                          'N',
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_off_outlined,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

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
                    child: FilledButton.icon(
                      onPressed: _internalTracking
                          ? () => _stopTracking()
                          : _startTracking,
                      icon: Icon(
                        _internalTracking
                            ? Icons.stop_circle_outlined
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        _internalTracking
                            ? 'Detener recorrido'
                            : 'Iniciar recorrido',
                      ),
                    ),
                  ),
                  if (route.points.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _resetRoute,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reiniciar'),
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
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
