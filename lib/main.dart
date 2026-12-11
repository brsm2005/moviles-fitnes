import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'core/di/injection_container.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/bloc/auth_event.dart';
import 'features/auth/presentation/bloc/auth_state.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/history/presentation/bloc/history_bloc.dart';
import 'features/home/presentation/pages/home_page.dart';
import 'features/steps/presentation/bloc/activity_bloc.dart';
import 'features/tracking/data/datasources/gps_datasource.dart';

/// URL del proyecto Supabase (BaaS).
/// Reemplaza el valor por defecto o inyéctalo con `--dart-define=SUPABASE_URL=...`.
// ignore: constant_identifier_names
const String SUPABASE_URL = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://TU_PROYECTO.supabase.co',
);

/// Llave pública (anon/publishable) del proyecto Supabase (BaaS).
/// Reemplaza el valor por defecto o inyéctala con `--dart-define=SUPABASE_ANON_KEY=...`.
// ignore: constant_identifier_names
const String SUPABASE_ANON_KEY = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'TU_SUPABASE_ANON_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final ({String url, String anonKey}) credentials =
      await _resolveSupabaseCredentials();

  await Supabase.initialize(
    url: credentials.url,
    publishableKey: credentials.anonKey,
  );

  await initDependencies();
  runApp(const FitnessTrackerApp());
}

Future<({String url, String anonKey})> _resolveSupabaseCredentials() async {
  String url = SUPABASE_URL.trim();
  String anonKey = SUPABASE_ANON_KEY.trim();

  final bool needsEnvFallback = url.isEmpty ||
      url.contains('TU_PROYECTO') ||
      anonKey.isEmpty ||
      anonKey == 'TU_SUPABASE_ANON_KEY';

  if (needsEnvFallback) {
    try {
      final String rawEnv = await rootBundle.loadString('.env');
      final Map<String, String> env = _parseEnv(rawEnv);
      final String? envUrl = env['SUPABASE_URL'];
      final String? envKey =
          env['SUPABASE_ANON_KEY'] ?? env['SUPABASE_PUBLISHABLE_KEY'];
      if (envUrl != null && envUrl.isNotEmpty) {
        url = envUrl;
      }
      if (envKey != null && envKey.isNotEmpty) {
        anonKey = envKey;
      }
    } catch (_) {
      // Si no existe el asset .env, se mantienen las constantes por defecto.
    }
  }

  return (url: url, anonKey: anonKey);
}

Map<String, String> _parseEnv(String content) {
  final Map<String, String> values = <String, String>{};
  for (final String rawLine in content.split('\n')) {
    final String line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final int separator = line.indexOf('=');
    if (separator <= 0) continue;

    final String key = line.substring(0, separator).trim();
    String value = line.substring(separator + 1).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1).trim();
    }
    values[key] = value;
  }
  return values;
}

class FitnessTrackerApp extends StatelessWidget {
  final AuthBloc? authBloc;
  final ActivityBloc? activityBloc;
  final HistoryBloc? historyBloc;
  final GpsDataSource? gpsDataSource;

  const FitnessTrackerApp({
    super.key,
    this.authBloc,
    this.activityBloc,
    this.historyBloc,
    this.gpsDataSource,
  });

  @override
  Widget build(BuildContext context) {
    final AuthBloc? injectedAuthBloc = authBloc;
    return BlocProvider<AuthBloc>(
      create: (_) => (injectedAuthBloc ?? sl<AuthBloc>())
        ..add(const CheckBiometricAvailability()),
      child: MaterialApp(
        title: 'Fitness Tracker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
          useMaterial3: true,
        ),
        home: AuthWrapper(
          activityBloc: activityBloc,
          historyBloc: historyBloc,
          gpsDataSource: gpsDataSource,
        ),
      ),
    );
  }
}

/// Envoltorio de autenticación que exige validación biométrica con Pigeon
/// antes de permitir el ingreso a [HomePage].
class AuthWrapper extends StatelessWidget {
  final ActivityBloc? activityBloc;
  final HistoryBloc? historyBloc;
  final GpsDataSource? gpsDataSource;

  const AuthWrapper({
    super.key,
    this.activityBloc,
    this.historyBloc,
    this.gpsDataSource,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (BuildContext context, AuthState state) {
        if (state is AuthAuthenticated) {
          return HomePage(
            activityBloc: activityBloc,
            historyBloc: historyBloc,
            gpsDataSource: gpsDataSource,
          );
        }
        return const LoginPage();
      },
    );
  }
}
