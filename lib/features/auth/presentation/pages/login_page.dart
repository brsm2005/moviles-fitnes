import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';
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
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.ivory,
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (BuildContext context, AuthState state) {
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
                    backgroundColor: AppColors.evergreen,
                  ),
                );
            } else if (state is AuthError) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.message),
                    backgroundColor: AppColors.flare,
                  ),
                );
            }
          },
          builder: (BuildContext context, AuthState state) {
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
                        child: _BiometricTelemetryEmblem(
                          isLoading: isLoading,
                          isError: isErrorMessage,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'Fitness Tracker',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium?.copyWith(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: AppColors.evergreen,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Protege tus registros de entrenamiento e inicia sesión usando tu huella digital.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.evergreenMuted,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 32),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: biometricUnavailable
                            ? Padding(
                                key: const ValueKey<String>(
                                  'biometric_unavailable_banner',
                                ),
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _AuthStatusBanner(
                                  icon: Icons.info_outline_rounded,
                                  message:
                                      'Verifica que tu dispositivo tenga sensor biométrico y al menos una huella registrada.',
                                  backgroundColor: AppColors.surfaceElevated,
                                  borderColor: AppColors.outline,
                                  accentColor: AppColors.evergreen,
                                  textColor: AppColors.evergreen,
                                  isSmall: true,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: statusMessage != null
                            ? Padding(
                                key: ValueKey<String>(
                                  'auth_status_$statusMessage',
                                ),
                                padding: const EdgeInsets.only(bottom: 20),
                                child: _AuthStatusBanner(
                                  icon: isErrorMessage
                                      ? Icons.error_outline_rounded
                                      : Icons.check_circle_outline_rounded,
                                  message: statusMessage,
                                  backgroundColor: isErrorMessage
                                      ? AppColors.flareTint
                                      : AppColors.evergreenTint,
                                  borderColor: isErrorMessage
                                      ? AppColors.flareBorder
                                      : AppColors.evergreenBorder,
                                  accentColor: isErrorMessage
                                      ? AppColors.flare
                                      : AppColors.evergreen,
                                  textColor: isErrorMessage
                                      ? AppColors.flareDeep
                                      : AppColors.evergreen,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppColors.outline),
                        ),
                        child: TactilePressScale(
                          enabled: !isLoading,
                          child: FilledButton.icon(
                            onPressed: isLoading
                                ? null
                                : () {
                                    unawaited(HapticFeedback.mediumImpact());
                                    context
                                        .read<AuthBloc>()
                                        .add(const AuthenticateRequested());
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.evergreen,
                              foregroundColor: AppColors.ivory,
                              disabledBackgroundColor:
                                  AppColors.evergreen.withValues(alpha: 0.55),
                              disabledForegroundColor: AppColors.ivory,
                              minimumSize: const Size.fromHeight(58),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: AppColors.ivory,
                                    ),
                                  )
                                : const Icon(Icons.fingerprint, size: 24),
                            label: Text(
                              isLoading
                                  ? 'Autenticando...'
                                  : 'Autenticar con Huella',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.1,
                              ),
                            ),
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

class _BiometricTelemetryEmblem extends StatelessWidget {
  final bool isLoading;
  final bool isError;

  const _BiometricTelemetryEmblem({
    required this.isLoading,
    required this.isError,
  });

  @override
  Widget build(BuildContext context) {
    final Color ringAccent = isError ? AppColors.flare : AppColors.evergreen;
    final Color haloTint =
        isError ? AppColors.flareTint : AppColors.evergreenTint;

    return AnimatedScale(
      scale: isLoading ? 1.04 : 1.0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: SizedBox(
        width: 144,
        height: 144,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Anillo exterior de telemetría
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: 144,
              height: 144,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: haloTint.withValues(alpha: 0.45),
                border: Border.all(
                  color: ringAccent.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
            ),
            // Anillo intermedio de precisión
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: haloTint,
                border: Border.all(
                  color: ringAccent.withValues(alpha: 0.30),
                  width: 1.5,
                ),
              ),
            ),
            // Medallón central Evergreen con alto contraste Ivory
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.evergreen,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.evergreen.withValues(alpha: 0.24),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(
                Icons.fingerprint,
                size: 46,
                color: AppColors.ivory,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthStatusBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color backgroundColor;
  final Color borderColor;
  final Color accentColor;
  final Color textColor;
  final bool isSmall;

  const _AuthStatusBanner({
    required this.icon,
    required this.message,
    required this.backgroundColor,
    required this.borderColor,
    required this.accentColor,
    required this.textColor,
    this.isSmall = false,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                message,
                style: (isSmall ? textTheme.bodySmall : textTheme.bodyMedium)
                    ?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
