import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/supabase_config.dart';
import 'core/di/injection_container.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/bloc/auth_event.dart';
import 'features/auth/presentation/bloc/auth_state.dart';
import 'features/auth/presentation/pages/login_page.dart';
import 'features/history/presentation/bloc/history_bloc.dart';
import 'features/home/presentation/pages/home_page.dart';
import 'features/steps/presentation/bloc/activity_bloc.dart';
import 'features/tracking/data/datasources/gps_datasource.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  await initDependencies();
  runApp(const FitnessTrackerApp());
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
    final bloc = authBloc;
    return BlocProvider<AuthBloc>(
      create: (_) =>
          (bloc ?? sl<AuthBloc>())..add(const CheckBiometricAvailability()),
      child: MaterialApp(
        title: 'Fitness Tracker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
          useMaterial3: true,
        ),
        home: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, state) {
            if (state is AuthAuthenticated) {
              return HomePage(
                activityBloc: activityBloc,
                historyBloc: historyBloc,
                gpsDataSource: gpsDataSource,
              );
            }
            return const LoginPage();
          },
        ),
      ),
    );
  }
}
