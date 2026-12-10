import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

/// Pantalla de inicio de sesión mediante autenticación biométrica.
class LoginPage extends StatelessWidget {
  final VoidCallback? onAuthenticated;

  const LoginPage({
    super.key,
    this.onAuthenticated,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthAuthenticated) {
              onAuthenticated?.call();
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      state.result.message.isNotEmpty
                          ? state.result.message
                          : 'Autenticación biométrica exitosa.',
                    ),
                    backgroundColor: colorScheme.primary,
                  ),
                );
            } else if (state is AuthError) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.message),
                    backgroundColor: colorScheme.error,
                  ),
                );
            }
          },
          builder: (context, state) {
            final bool isLoading = state is AuthLoading;
            final bool biometricUnavailable =
                (state is AuthUnauthenticated && !state.canAuthenticate) ||
                    (state is AuthError && !state.canAuthenticate);

            String? statusMessage;
            bool isErrorMessage = false;

            if (state is AuthError) {
              statusMessage = state.message;
              isErrorMessage = true;
            } else if (state is AuthUnauthenticated &&
                state.message != null &&
                state.message!.isNotEmpty) {
              statusMessage = state.message;
              isErrorMessage = !state.canAuthenticate;
            } else if (state is AuthAuthenticated) {
              statusMessage = state.result.message;
              isErrorMessage = false;
            }

            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.fingerprint,
                            size: 56,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Fitness Tracker',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Protege tus registros de entrenamiento e inicia sesión usando tu huella digital.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (biometricUnavailable)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                color: colorScheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Verifica que tu dispositivo tenga sensor biométrico y al menos una huella registrada.',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (statusMessage != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isErrorMessage
                                ? colorScheme.errorContainer
                                : colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isErrorMessage
                                    ? Icons.error_outline
                                    : Icons.check_circle_outline,
                                color: isErrorMessage
                                    ? colorScheme.onErrorContainer
                                    : colorScheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  statusMessage,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: isErrorMessage
                                        ? colorScheme.onErrorContainer
                                        : colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: isLoading
                            ? null
                            : () {
                                context
                                    .read<AuthBloc>()
                                    .add(const AuthenticateRequested());
                              },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: isLoading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              )
                            : const Icon(Icons.fingerprint, size: 24),
                        label: Text(
                          isLoading
                              ? 'Autenticando...'
                              : 'Autenticar con Huella',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
