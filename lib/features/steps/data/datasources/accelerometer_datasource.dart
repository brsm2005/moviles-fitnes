import 'dart:collection';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

import '../../domain/entities/step_data.dart';

/// Vector 3D unitario utilizado para medir cambios bruscos de orientación en la
/// detección de caídas.
class _OrientationVector {
  final double x;
  final double y;
  final double z;

  const _OrientationVector(this.x, this.y, this.z);

  /// Ángulo en grados entre dos vectores unitarios de orientación.
  double angleDegreesTo(_OrientationVector other) {
    final double dot = (x * other.x + y * other.y + z * other.z).clamp(-1.0, 1.0);
    return acos(dot) * 180.0 / pi;
  }
}

/// Contrato de la fuente de datos del acelerómetro en la capa de datos.
abstract class AccelerometerDataSource {
  /// Emite lecturas procesadas de [StepData] (pasos, actividad confirmada,
  /// magnitud suavizada y alertas de caída) a partir del acelerómetro.
  Stream<StepData> getStepDataStream();

  /// Procesa una muestra individual de [AccelerometerEvent] aplicando el
  /// promedio móvil, clasificación con debounce y detección de caídas.
  StepData processEvent(AccelerometerEvent event);

  /// Reinicia los acumuladores internos (ventana móvil, pasos, debounce y
  /// estado de caída).
  void reset();

  /// Permite reanudar la detección de caídas tras la confirmación del usuario.
  void acknowledgeFall();
}

/// Implementación de [AccelerometerDataSource] basada en `sensors_plus`.
///
/// Reglas implementadas:
/// - Escucha `accelerometerEventStream()` de `sensors_plus` (incluye gravedad
///   ~9.81 m/s²).
/// - Calcula la magnitud resultante $M = \sqrt{x^2 + y^2 + z^2}$ y aplica un
///   promedio móvil de 10 muestras para suavizar el ruido.
/// - Clasifica la actividad en:
///   - `stationary`: `< 10.5 m/s²`
///   - `walking`: `10.5 - 13.5 m/s²`
///   - `running`: `> 13.5 m/s²`
/// - Aplica un debounce de 1.5 segundos (<= 3 s) y exige al menos 3 muestras
///   consecutivas antes de confirmar un cambio de estado.
/// - Detecta caídas combinando un impacto brusco (`> 24.0 m/s²`) seguido de un
///   periodo breve de inmovilidad o cambio brusco de orientación (>= 45°) para
///   filtrar sacudidas falsas.
class AccelerometerDataSourceImpl implements AccelerometerDataSource {
  /// Tamaño de la ventana para el promedio móvil.
  static const int defaultMovingAverageWindowSize = 10;

  /// Umbral inferior para clasificar como caminando (`10.5 m/s²`).
  static const double walkingThreshold = 10.5;

  /// Umbral superior de caminata / inferior de carrera (`13.5 m/s²`).
  static const double runningThreshold = 13.5;

  /// Duración predeterminada de debounce (1.2 segundos, dentro del límite de 3 s).
  static const Duration defaultDebounceDuration = Duration(milliseconds: 1200);

  /// Límite máximo permitido por el reto para el debounce.
  static const Duration maxAllowedDebounceDuration = Duration(seconds: 3);

  /// Cantidad mínima de muestras consecutivas para confirmar cambio de estado.
  static const int defaultMinConsecutiveSamples = 3;

  /// Ventana temporal (1 segundo) para medir la oscilación del acelerómetro
  /// independientemente de la frecuencia real del sensor (15 Hz, 50 Hz o 100 Hz).
  /// Así siempre abarca al menos 1 a 2 pasos completos incluso cuando los valores
  /// brincan entre 7 y 13 m/s² al caminar.
  static const Duration defaultOscillationWindowDuration =
      Duration(milliseconds: 1000);
  static const int _maxOscillationWindowSamples = 200;

  /// Gravedad de referencia y factor de amplificación de la desviación estándar
  /// en la ventana de 1 s:
  /// - Reposo (~9.72-9.74, mano ~9.4-10.1): stdDev <= 0.30 -> < 10.5 (stationary)
  /// - Caminando (oscilando 7-13 u 8-11): stdDev ~0.85-2.6 -> 10.7-12.5 (walking)
  /// - Corriendo (12-28): media > 13.5 y/o stdDev >= 3.6 -> > 13.5 (running)
  static const double _gravityReference = 9.81;
  static const double _oscillationBoostFactor = 1.05;

  /// Umbral calibrado de impacto fuerte para detección de caídas sin caída libre
  /// previa (`> 34 m/s²` ≈ 3.5g). Evita falsos positivos al apoyar el teléfono.
  static const double defaultFallImpactThreshold = 34.0;

  /// Umbral de impacto cuando inmediatamente antes se detectó una caída libre
  /// (`< 6.0 m/s²`), propio de una caída real (`> 28 m/s²`).
  static const double defaultFallImpactAfterFreeFallThreshold = 28.0;

  /// Umbral de aceleración reducida que indica una fase breve de caída libre.
  static const double defaultFreeFallThreshold = 6.0;

  /// Ventana previa al impacto en la que una fase de caída libre sigue vigente.
  static const Duration defaultFreeFallWindow = Duration(milliseconds: 700);

  /// Banda de magnitud cercana a 1g que representa inmovilidad post-impacto.
  static const double defaultFallImmobilityMinMagnitude = 8.2;
  static const double defaultFallImmobilityMaxMagnitude = 11.2;

  /// Cambio mínimo de ángulo (en grados) considerado cambio brusco de orientación.
  static const double defaultFallOrientationChangeDegrees = 55.0;

  /// Ventana máxima tras el impacto para confirmar inmovilidad/orientación.
  static const Duration defaultFallVerificationWindow =
      Duration(milliseconds: 4000);

  /// Duración mínima de inmovilidad post-impacto sin cambio de orientación.
  static const Duration defaultFallImmobilityDuration =
      Duration(milliseconds: 2000);

  /// Duración mínima de inmovilidad cuando además hubo cambio brusco de orientación.
  static const Duration defaultFallImmobilityWithOrientationDuration =
      Duration(milliseconds: 1200);

  /// Muestras mínimas de inmovilidad tras impacto.
  static const int defaultFallImmobilityMinSamples = 4;
  static const int defaultFallImmobilityWithOrientationMinSamples = 3;

  /// Tiempo de enfriamiento para evitar alertas duplicadas por un mismo golpe.
  static const Duration defaultFallCooldown = Duration(seconds: 5);

  /// Umbral mínimo de pico, margen dinámico sobre la media y separación mínima
  /// para contar pasos tanto al caminar (7-13 m/s²) como al correr (12-28 m/s²).
  static const double _stepPeakThreshold = 10.4;
  static const double _stepDynamicMargin = 0.6;
  static const Duration _minStepInterval = Duration(milliseconds: 250);

  final Stream<AccelerometerEvent> Function()? _accelerometerStreamFactory;
  final Duration samplingPeriod;
  final int movingAverageWindowSize;
  final Duration debounceDuration;
  final int minConsecutiveSamples;
  final double fallImpactThreshold;
  final double fallImpactAfterFreeFallThreshold;
  final double freeFallThreshold;
  final Duration freeFallWindow;
  final double fallImmobilityMinMagnitude;
  final double fallImmobilityMaxMagnitude;
  final double fallOrientationChangeDegrees;
  final Duration fallVerificationWindow;
  final Duration fallImmobilityDuration;
  final Duration fallImmobilityWithOrientationDuration;
  final int fallImmobilityMinSamples;
  final int fallImmobilityWithOrientationMinSamples;
  final Duration fallCooldown;
  final DateTime Function()? _clock;

  final ListQueue<double> _magnitudeWindow = ListQueue<double>();
  double _windowSum = 0.0;
  final ListQueue<({DateTime timestamp, double magnitude})> _oscillationWindow =
      ListQueue<({DateTime timestamp, double magnitude})>();
  double _oscillationSum = 0.0;

  ActivityType _confirmedActivity = ActivityType.stationary;
  ActivityType? _candidateActivity;
  int _consecutiveCandidateSamples = 0;
  DateTime? _candidateFirstTimestamp;

  int _stepCount = 0;
  bool _wasAboveStepThreshold = false;
  DateTime? _lastStepTimestamp;

  _OrientationVector? _baselineOrientation;
  DateTime? _lastFreeFallTimestamp;
  bool _pendingFallVerification = false;
  DateTime? _impactTimestamp;
  DateTime? _immobilityStartTimestamp;
  int _immobilitySamples = 0;
  DateTime? _lastFallConfirmedAt;

  AccelerometerDataSourceImpl({
    this._accelerometerStreamFactory,
    this.samplingPeriod = SensorInterval.uiInterval,
    this.movingAverageWindowSize = defaultMovingAverageWindowSize,
    this.debounceDuration = defaultDebounceDuration,
    this.minConsecutiveSamples = defaultMinConsecutiveSamples,
    this.fallImpactThreshold = defaultFallImpactThreshold,
    this.fallImpactAfterFreeFallThreshold =
        defaultFallImpactAfterFreeFallThreshold,
    this.freeFallThreshold = defaultFreeFallThreshold,
    this.freeFallWindow = defaultFreeFallWindow,
    this.fallImmobilityMinMagnitude = defaultFallImmobilityMinMagnitude,
    this.fallImmobilityMaxMagnitude = defaultFallImmobilityMaxMagnitude,
    this.fallOrientationChangeDegrees = defaultFallOrientationChangeDegrees,
    this.fallVerificationWindow = defaultFallVerificationWindow,
    this.fallImmobilityDuration = defaultFallImmobilityDuration,
    this.fallImmobilityWithOrientationDuration =
        defaultFallImmobilityWithOrientationDuration,
    this.fallImmobilityMinSamples = defaultFallImmobilityMinSamples,
    this.fallImmobilityWithOrientationMinSamples =
        defaultFallImmobilityWithOrientationMinSamples,
    this.fallCooldown = defaultFallCooldown,
    this._clock,
  })  : assert(movingAverageWindowSize > 0),
        assert(debounceDuration <= maxAllowedDebounceDuration),
        assert(minConsecutiveSamples >= 3);

  /// Calcula la magnitud vectorial resultante $M = \sqrt{x^2 + y^2 + z^2}$.
  static double calculateMagnitude(double x, double y, double z) {
    return sqrt(x * x + y * y + z * z);
  }

  /// Clasifica una magnitud suavizada según los umbrales del reto:
  /// - `< 10.5 m/s²`: [ActivityType.stationary]
  /// - `10.5 - 13.5 m/s²`: [ActivityType.walking]
  /// - `> 13.5 m/s²`: [ActivityType.running]
  static ActivityType classifyMagnitude(double smoothedMagnitude) {
    if (smoothedMagnitude < walkingThreshold) {
      return ActivityType.stationary;
    }
    if (smoothedMagnitude <= runningThreshold) {
      return ActivityType.walking;
    }
    return ActivityType.running;
  }

  /// Estado de actividad estable actual (sin considerar eventos puntuales de caída).
  ActivityType get currentConfirmedActivity => _confirmedActivity;

  /// Cantidad de pasos acumulados en la sesión actual.
  int get stepCount => _stepCount;

  /// Último promedio móvil calculado sobre la ventana de hasta 10 muestras.
  double get currentSmoothedMagnitude =>
      _magnitudeWindow.isEmpty ? 0.0 : _windowSum / _magnitudeWindow.length;

  /// Indica si hay un impacto brusco pendiente de verificación de caída.
  bool get hasPendingFallVerification => _pendingFallVerification;

  @override
  Stream<StepData> getStepDataStream() {
    final Stream<AccelerometerEvent> source = _accelerometerStreamFactory != null
        ? _accelerometerStreamFactory()
        : accelerometerEventStream(samplingPeriod: samplingPeriod);

    return source.map(processEvent);
  }

  @override
  StepData processEvent(AccelerometerEvent event) {
    final DateTime timestamp = _clock != null ? _clock() : event.timestamp;
    final double rawMagnitude = calculateMagnitude(event.x, event.y, event.z);
    final double smoothedMagnitude = _updateMovingAverage(rawMagnitude);

    // 1. Evaluar detección de caídas (impacto > 24 m/s² + inmovilidad/orientación).
    final bool fallConfirmed = _evaluateFallDetection(
      x: event.x,
      y: event.y,
      z: event.z,
      rawMagnitude: rawMagnitude,
      timestamp: timestamp,
    );

    if (fallConfirmed) {
      // Cancelar cualquier transición de actividad en curso ante una caída.
      _resetCandidate();
      return StepData(
        stepCount: _stepCount,
        activityType: ActivityType.fall,
        magnitude: smoothedMagnitude,
      );
    }

    // 2. Clasificar combinando promedio móvil (10 muestras) y desviación estándar
    //    de los últimos 1.0 s (captura oscilación real de caminata 7-13 m/s² sin
    //    saltar a carrera ni resetearse al bajar a 7-8 m/s²), aplicando debounce.
    final double oscillationStdDev = _updateOscillationStdDev(
      rawMagnitude,
      timestamp,
    );
    final double effectiveMagnitude = max(
      smoothedMagnitude,
      _gravityReference + oscillationStdDev * _oscillationBoostFactor,
    );
    final ActivityType rawClass = classifyMagnitude(effectiveMagnitude);
    _updateConfirmedActivity(rawClass, timestamp);

    // 3. Actualizar conteo de pasos mediante detección de picos dinámicos.
    _updateStepCount(rawMagnitude, smoothedMagnitude, timestamp);

    return StepData(
      stepCount: _stepCount,
      activityType: _confirmedActivity,
      magnitude: smoothedMagnitude,
    );
  }

  double _updateMovingAverage(double rawMagnitude) {
    _magnitudeWindow.addLast(rawMagnitude);
    _windowSum += rawMagnitude;

    while (_magnitudeWindow.length > movingAverageWindowSize) {
      _windowSum -= _magnitudeWindow.removeFirst();
    }

    return _windowSum / _magnitudeWindow.length;
  }

  /// Mantiene una ventana temporal de 1.0 s y devuelve su desviación estándar
  /// para medir de forma estable la oscilación del paso/brazo a cualquier tasa
  /// de muestreo del dispositivo.
  double _updateOscillationStdDev(double rawMagnitude, DateTime timestamp) {
    _oscillationWindow.addLast((timestamp: timestamp, magnitude: rawMagnitude));
    _oscillationSum += rawMagnitude;

    while (_oscillationWindow.length > _maxOscillationWindowSamples ||
        (_oscillationWindow.length > 1 &&
            timestamp.difference(_oscillationWindow.first.timestamp) >
                defaultOscillationWindowDuration)) {
      _oscillationSum -= _oscillationWindow.removeFirst().magnitude;
    }

    if (_oscillationWindow.length < 2) return 0.0;

    final double mean = _oscillationSum / _oscillationWindow.length;
    double sumSquaredDiff = 0.0;
    for (final entry in _oscillationWindow) {
      final double diff = entry.magnitude - mean;
      sumSquaredDiff += diff * diff;
    }
    return sqrt(sumSquaredDiff / _oscillationWindow.length);
  }

  void _updateConfirmedActivity(
    ActivityType classified,
    DateTime timestamp,
  ) {
    if (classified == _confirmedActivity) {
      _resetCandidate();
      return;
    }

    if (classified != _candidateActivity) {
      _candidateActivity = classified;
      _consecutiveCandidateSamples = 1;
      _candidateFirstTimestamp = timestamp;
      return;
    }

    _consecutiveCandidateSamples += 1;
    final DateTime startedAt = _candidateFirstTimestamp ?? timestamp;
    final Duration elapsed = timestamp.difference(startedAt);

    if (_consecutiveCandidateSamples >= minConsecutiveSamples &&
        elapsed >= debounceDuration) {
      _confirmedActivity = classified;
      _resetCandidate();
    }
  }

  void _resetCandidate() {
    _candidateActivity = null;
    _consecutiveCandidateSamples = 0;
    _candidateFirstTimestamp = null;
  }

  void _updateStepCount(
    double rawMagnitude,
    double smoothedMagnitude,
    DateTime timestamp,
  ) {
    if (_confirmedActivity != ActivityType.walking &&
        _confirmedActivity != ActivityType.running) {
      _wasAboveStepThreshold = false;
      return;
    }

    // Al caminar (~9.8 m/s² de media), el umbral es 10.4 m/s².
    // Al correr (valores 12-28 m/s²), el umbral sube dinámicamente con la media
    // para seguir detectando picos aunque la señal no baje de 12 m/s².
    final double dynamicThreshold = max(
      _stepPeakThreshold,
      smoothedMagnitude + _stepDynamicMargin,
    );
    final bool isAbove = rawMagnitude >= dynamicThreshold;
    if (isAbove && !_wasAboveStepThreshold) {
      final bool intervalElapsed = _lastStepTimestamp == null ||
          timestamp.difference(_lastStepTimestamp!) >= _minStepInterval;
      if (intervalElapsed) {
        _stepCount += 1;
        _lastStepTimestamp = timestamp;
      }
    }
    _wasAboveStepThreshold = isAbove;
  }

  bool _evaluateFallDetection({
    required double x,
    required double y,
    required double z,
    required double rawMagnitude,
    required DateTime timestamp,
  }) {
    final _OrientationVector? currentOrientation =
        rawMagnitude > 0.1
            ? _OrientationVector(
                x / rawMagnitude,
                y / rawMagnitude,
                z / rawMagnitude,
              )
            : null;

    if (!_pendingFallVerification) {
      // Guardar orientación de referencia antes de un posible impacto.
      if (currentOrientation != null &&
          rawMagnitude >= fallImmobilityMinMagnitude &&
          rawMagnitude <= runningThreshold) {
        _baselineOrientation = currentOrientation;
      }

      // Registrar fase breve de caída libre (< 6.0 m/s²) previa al impacto.
      if (rawMagnitude < freeFallThreshold) {
        _lastFreeFallTimestamp = timestamp;
      }

      final bool hadRecentFreeFall = _lastFreeFallTimestamp != null &&
          timestamp.difference(_lastFreeFallTimestamp!) <= freeFallWindow;

      final bool inCooldown = _lastFallConfirmedAt != null &&
          timestamp.difference(_lastFallConfirmedAt!) < fallCooldown;

      final double requiredImpact = hadRecentFreeFall
          ? fallImpactAfterFreeFallThreshold
          : fallImpactThreshold;

      if (!inCooldown && rawMagnitude > requiredImpact) {
        _pendingFallVerification = true;
        _impactTimestamp = timestamp;
        _immobilityStartTimestamp = null;
        _immobilitySamples = 0;
        _lastFreeFallTimestamp = null;
      }

      return false;
    }

    // Ya hubo un impacto brusco: verificar inmovilidad y/o cambio de orientación.
    final Duration sinceImpact = timestamp.difference(_impactTimestamp!);
    if (sinceImpact > fallVerificationWindow) {
      // Expiró la ventana sin inmovilidad: descartado como sacudida falsa.
      _clearPendingFall();
      return false;
    }

    final bool isImmobileSample = rawMagnitude >= fallImmobilityMinMagnitude &&
        rawMagnitude <= fallImmobilityMaxMagnitude;

    if (!isImmobileSample) {
      // Sigue habiendo movimiento brusco o sacudida continua: reiniciar conteo.
      _immobilityStartTimestamp = null;
      _immobilitySamples = 0;
      return false;
    }

    _immobilityStartTimestamp ??= timestamp;
    _immobilitySamples += 1;

    final Duration stillDuration =
        timestamp.difference(_immobilityStartTimestamp!);

    final bool orientationChanged = _baselineOrientation != null &&
        currentOrientation != null &&
        _baselineOrientation!.angleDegreesTo(currentOrientation) >=
            fallOrientationChangeDegrees;

    final bool confirmedWithOrientation = orientationChanged &&
        _immobilitySamples >= fallImmobilityWithOrientationMinSamples &&
        stillDuration >= fallImmobilityWithOrientationDuration;

    final bool confirmedByImmobility =
        _immobilitySamples >= fallImmobilityMinSamples &&
            stillDuration >= fallImmobilityDuration;

    if (confirmedWithOrientation || confirmedByImmobility) {
      _clearPendingFall();
      _lastFallConfirmedAt = timestamp;
      return true;
    }

    return false;
  }

  void _clearPendingFall() {
    _pendingFallVerification = false;
    _impactTimestamp = null;
    _immobilityStartTimestamp = null;
    _immobilitySamples = 0;
  }

  @override
  void acknowledgeFall() {
    _clearPendingFall();
    _lastFallConfirmedAt = null;
  }

  @override
  void reset() {
    _magnitudeWindow.clear();
    _windowSum = 0.0;
    _oscillationWindow.clear();
    _oscillationSum = 0.0;
    _confirmedActivity = ActivityType.stationary;
    _resetCandidate();
    _stepCount = 0;
    _wasAboveStepThreshold = false;
    _lastStepTimestamp = null;
    _baselineOrientation = null;
    _lastFreeFallTimestamp = null;
    _clearPendingFall();
    _lastFallConfirmedAt = null;
  }
}
