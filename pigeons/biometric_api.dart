import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/platform/biometric_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/com/tuinstituto/fitness_tracker/BiometricApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.tuinstituto.fitness_tracker',
    ),
  ),
)
class BiometricAuthResult {
  BiometricAuthResult({
    required this.success,
    this.message,
  });

  bool success;
  String? message;
}

@HostApi()
abstract class BiometricHostApi {
  bool canAuthenticate();

  @async
  BiometricAuthResult authenticate();
}
