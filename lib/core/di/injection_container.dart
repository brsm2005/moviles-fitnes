import 'package:get_it/get_it.dart';

import '../../features/auth/data/datasources/biometric_datasource.dart';
import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/usecases/authenticate_user.dart';
import '../../features/auth/presentation/bloc/auth_bloc.dart';
import '../../features/history/data/datasources/workout_history_datasource.dart';
import '../../features/history/data/repositories/workout_history_repository_impl.dart';
import '../../features/history/domain/repositories/workout_history_repository.dart';
import '../../features/history/presentation/bloc/history_bloc.dart';
import '../../features/steps/data/datasources/accelerometer_datasource.dart';
import '../../features/steps/data/repositories/sensor_repository_impl.dart';
import '../../features/steps/domain/repositories/sensor_repository.dart';
import '../../features/steps/presentation/bloc/activity_bloc.dart';
import '../../features/tracking/data/datasources/gps_datasource.dart';
import '../platform/biometric_api.g.dart';
import '../services/background_monitoring_service.dart';
import '../services/emergency_contact_service.dart';
import '../services/tts_service.dart';

final GetIt sl = GetIt.instance;

/// Inicializa las dependencias del proyecto (datasources, repositorios, usecases y BLoCs).
Future<void> initDependencies() async {
  // Platform APIs (Pigeon)
  if (!sl.isRegistered<BiometricHostApi>()) {
    sl.registerLazySingleton<BiometricHostApi>(() => BiometricHostApi());
  }

  // Feature: Auth
  if (!sl.isRegistered<BiometricDataSource>()) {
    sl.registerLazySingleton<BiometricDataSource>(
      () => BiometricDataSourceImpl(api: sl()),
    );
  }

  if (!sl.isRegistered<AuthRepository>()) {
    sl.registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(biometricDataSource: sl()),
    );
  }

  if (!sl.isRegistered<AuthenticateUser>()) {
    sl.registerLazySingleton<AuthenticateUser>(
      () => AuthenticateUser(sl()),
    );
  }

  if (!sl.isRegistered<AuthBloc>()) {
    sl.registerFactory<AuthBloc>(
      () => AuthBloc(authenticateUser: sl()),
    );
  }

  // Core Services (TTS con flutter_tts y contacto de emergencia WhatsApp)
  if (!sl.isRegistered<TtsService>()) {
    sl.registerLazySingleton<TtsService>(() => TtsService());
  }

  if (!sl.isRegistered<EmergencyContactService>()) {
    sl.registerLazySingleton<EmergencyContactService>(
      () => EmergencyContactService(),
    );
  }

  if (!sl.isRegistered<BackgroundMonitoringService>()) {
    sl.registerLazySingleton<BackgroundMonitoringService>(
      () => BackgroundMonitoringService(),
    );
  }

  // Feature: Steps / Sensors (Acelerómetro con sensors_plus + caídas)
  if (!sl.isRegistered<AccelerometerDataSource>()) {
    sl.registerLazySingleton<AccelerometerDataSource>(
      () => AccelerometerDataSourceImpl(),
    );
  }

  if (!sl.isRegistered<SensorRepository>()) {
    sl.registerLazySingleton<SensorRepository>(
      () => SensorRepositoryImpl(accelerometerDataSource: sl()),
    );
  }

  if (!sl.isRegistered<ActivityBloc>()) {
    sl.registerFactory<ActivityBloc>(
      () => ActivityBloc(
        sensorRepository: sl(),
        ttsService: sl(),
        emergencyContactService: sl(),
      ),
    );
  }

  // Feature: Tracking (GPS con geolocator)
  if (!sl.isRegistered<GpsDataSource>()) {
    sl.registerLazySingleton<GpsDataSource>(
      () => const GpsDataSourceImpl(),
    );
  }

  // Feature: History (CRUD en Supabase con supabase_flutter)
  if (!sl.isRegistered<WorkoutHistoryDataSource>()) {
    sl.registerLazySingleton<WorkoutHistoryDataSource>(
      () => const WorkoutHistoryDataSourceImpl(),
    );
  }

  if (!sl.isRegistered<WorkoutHistoryRepository>()) {
    sl.registerLazySingleton<WorkoutHistoryRepository>(
      () => WorkoutHistoryRepositoryImpl(dataSource: sl()),
    );
  }

  if (!sl.isRegistered<HistoryBloc>()) {
    sl.registerFactory<HistoryBloc>(
      () => HistoryBloc(repository: sl()),
    );
  }
}
