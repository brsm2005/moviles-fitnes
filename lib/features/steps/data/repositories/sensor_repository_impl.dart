import '../../domain/entities/step_data.dart';
import '../../domain/repositories/sensor_repository.dart';
import '../datasources/accelerometer_datasource.dart';

/// Implementación de [SensorRepository] respaldada por [AccelerometerDataSource].
class SensorRepositoryImpl implements SensorRepository {
  final AccelerometerDataSource _accelerometerDataSource;

  const SensorRepositoryImpl({
    required this._accelerometerDataSource,
  });

  @override
  Stream<StepData> watchStepData() {
    return _accelerometerDataSource.getStepDataStream();
  }

  @override
  void resetSensors() {
    _accelerometerDataSource.reset();
  }

  @override
  void acknowledgeFall() {
    _accelerometerDataSource.acknowledgeFall();
  }
}
