import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/background_monitoring_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/telemetry_widgets.dart';

/// Tarjeta con botón deslizante (Switch) para alternar entre modo de segundo
/// plano **Automático** (solo al iniciar un recorrido) y **Siempre encendido**
/// (sensores activos en segundo plano con alertas como notificaciones).
class BackgroundModeCard extends StatelessWidget {
  final BackgroundMonitoringMode mode;
  final bool isBackgroundServiceActive;
  final bool isRouteTracking;
  final ValueChanged<BackgroundMonitoringMode> onModeChanged;

  const BackgroundModeCard({
    super.key,
    required this.mode,
    required this.isBackgroundServiceActive,
    required this.isRouteTracking,
    required this.onModeChanged,
  });

  bool get _isAlwaysOn => mode == BackgroundMonitoringMode.alwaysOn;

  void _selectMode(BackgroundMonitoringMode target) {
    if (target == mode) return;
    unawaited(HapticFeedback.selectionClick());
    onModeChanged(target);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isAlwaysOn = _isAlwaysOn;

    final String statusBadgeLabel = isRouteTracking
        ? '2.º plano · Recorrido + Sensores'
        : '2.º plano · Sensores';

    final String description;
    if (isAlwaysOn) {
      description = isRouteTracking
          ? 'Siempre encendido + recorrido activo: sensores, mapa y alertas por notificación siguen activos en segundo plano.'
          : 'Siempre encendido: los sensores de actividad permanecen activos en segundo plano aunque no haya recorrido, con alertas por notificación.';
    } else {
      description = isRouteTracking
          ? 'Modo automático con recorrido activo: sensores y mapa funcionando en segundo plano hasta finalizar el recorrido.'
          : 'Modo automático: los sensores y el mapa pasan a segundo plano al iniciar un recorrido. Sin recorrido, los sensores solo funcionan dentro de la app.';
    }

    return Card(
      key: const Key('background_mode_card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isAlwaysOn ? AppColors.evergreenTint : AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isAlwaysOn ? AppColors.evergreenBorder : AppColors.outline,
          width: isAlwaysOn ? 1.3 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isAlwaysOn
                        ? AppColors.evergreen
                        : AppColors.evergreenTint,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: isAlwaysOn
                          ? AppColors.evergreen
                          : AppColors.evergreenBorder,
                    ),
                  ),
                  child: Icon(
                    isAlwaysOn
                        ? Icons.notifications_active_rounded
                        : Icons.motion_photos_auto_rounded,
                    color:
                        isAlwaysOn ? AppColors.ivory : AppColors.evergreen,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Segundo Plano',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.evergreen,
                    ),
                  ),
                ),
                if (isBackgroundServiceActive) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      key: const Key('background_service_active_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.ivory,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.evergreenBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LivePulseDot(
                            color: AppColors.evergreen,
                            size: 7.0,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              statusBadgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.evergreen,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.ivory,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isAlwaysOn
                      ? AppColors.evergreenBorder
                      : AppColors.outline,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          _selectMode(BackgroundMonitoringMode.automatic),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Automático',
                          textAlign: TextAlign.left,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            fontSize: 13,
                            fontWeight: !isAlwaysOn
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: !isAlwaysOn
                                ? AppColors.evergreen
                                : AppColors.evergreenMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Switch(
                    key: const Key('background_mode_switch'),
                    value: isAlwaysOn,
                    activeThumbColor: AppColors.ivory,
                    activeTrackColor: AppColors.evergreen,
                    inactiveThumbColor: AppColors.evergreen,
                    inactiveTrackColor: AppColors.surfaceContainerHigh,
                    trackOutlineColor: WidgetStateProperty.resolveWith<Color?>(
                      (Set<WidgetState> states) =>
                          states.contains(WidgetState.selected)
                              ? AppColors.evergreen
                              : AppColors.outlineStrong,
                    ),
                    onChanged: (bool enabled) {
                      _selectMode(
                        enabled
                            ? BackgroundMonitoringMode.alwaysOn
                            : BackgroundMonitoringMode.automatic,
                      );
                    },
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          _selectMode(BackgroundMonitoringMode.alwaysOn),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Siempre encendido',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            fontSize: 13,
                            fontWeight: isAlwaysOn
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isAlwaysOn
                                ? AppColors.evergreen
                                : AppColors.evergreenMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              description,
              key: const Key('background_mode_description'),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.evergreenMuted,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
