import 'package:get_it/get_it.dart';

import '../../features/auth/data/datasources/biometric_datasource.dart';
import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/domain/usecases/authenticate_user.dart';
import '../../features/auth/presentation/bloc/auth_bloc.dart';
import '../../features/tracking/data/datasources/gps_datasource.dart';
import '../platform/biometric_api.g.dart';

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

  // Feature: Tracking (GPS con geolocator)
  if (!sl.isRegistered<GpsDataSource>()) {
    sl.registerLazySingleton<GpsDataSource>(
      () => const GpsDataSourceImpl(),
    );
  }
}
