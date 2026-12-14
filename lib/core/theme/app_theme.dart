import 'package:material_ui/material_ui.dart';

/// Paleta exclusiva "Outdoor Performance & Safety Telemetry" basada en
/// Ivory (#FAFAF8), Evergreen (#003D05), Flare (#FF4B00) y sus variantes tonales.
abstract final class AppColors {
  // Base Ivory & superficies tonales derivadas
  static const Color ivory = Color(0xFFFAFAF8);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF3F5F0);
  static const Color surfaceElevated = Color(0xFFF1F3EE);
  static const Color surfaceContainer = Color(0xFFE8ECE6);
  static const Color surfaceContainerHigh = Color(0xFFDEE4DB);
  static const Color outline = Color(0xFFC9D2C6);
  static const Color outlineStrong = Color(0xFF93A590);

  // Evergreen (#003D05) y variantes tonales deportivas
  static const Color evergreen = Color(0xFF003D05);
  static const Color evergreenDeep = Color(0xFF002803);
  static const Color evergreenMid = Color(0xFF14581B);
  static const Color evergreenMuted = Color(0xFF3A5C3D);
  static const Color evergreenTint = Color(0xFFE4EFE5);
  static const Color evergreenBorder = Color(0xFFB5CEB7);

  // Flare (#FF4B00) y variantes tonales de alerta crítica / alta intensidad
  static const Color flare = Color(0xFFFF4B00);
  static const Color flareDeep = Color(0xFFB53500);
  static const Color flareTint = Color(0xFFFFF0EB);
  static const Color flareContainer = Color(0xFFFFE1D6);
  static const Color flareBorder = Color(0xFFFFB294);
}

/// Extensión de tema para acceder de forma semántica a los tokens de
/// telemetría deportiva y seguridad.
@immutable
class AppTelemetryTheme extends ThemeExtension<AppTelemetryTheme> {
  final Color ivory;
  final Color evergreen;
  final Color evergreenMid;
  final Color evergreenMuted;
  final Color evergreenTint;
  final Color flare;
  final Color flareDeep;
  final Color flareTint;
  final Color flareBorder;
  final Color surfaceCard;
  final Color surfaceTile;
  final Color borderSubtle;

  const AppTelemetryTheme({
    required this.ivory,
    required this.evergreen,
    required this.evergreenMid,
    required this.evergreenMuted,
    required this.evergreenTint,
    required this.flare,
    required this.flareDeep,
    required this.flareTint,
    required this.flareBorder,
    required this.surfaceCard,
    required this.surfaceTile,
    required this.borderSubtle,
  });

  static const AppTelemetryTheme light = AppTelemetryTheme(
    ivory: AppColors.ivory,
    evergreen: AppColors.evergreen,
    evergreenMid: AppColors.evergreenMid,
    evergreenMuted: AppColors.evergreenMuted,
    evergreenTint: AppColors.evergreenTint,
    flare: AppColors.flare,
    flareDeep: AppColors.flareDeep,
    flareTint: AppColors.flareTint,
    flareBorder: AppColors.flareBorder,
    surfaceCard: AppColors.surfaceElevated,
    surfaceTile: AppColors.ivory,
    borderSubtle: AppColors.outline,
  );

  @override
  AppTelemetryTheme copyWith({
    Color? ivory,
    Color? evergreen,
    Color? evergreenMid,
    Color? evergreenMuted,
    Color? evergreenTint,
    Color? flare,
    Color? flareDeep,
    Color? flareTint,
    Color? flareBorder,
    Color? surfaceCard,
    Color? surfaceTile,
    Color? borderSubtle,
  }) {
    return AppTelemetryTheme(
      ivory: ivory ?? this.ivory,
      evergreen: evergreen ?? this.evergreen,
      evergreenMid: evergreenMid ?? this.evergreenMid,
      evergreenMuted: evergreenMuted ?? this.evergreenMuted,
      evergreenTint: evergreenTint ?? this.evergreenTint,
      flare: flare ?? this.flare,
      flareDeep: flareDeep ?? this.flareDeep,
      flareTint: flareTint ?? this.flareTint,
      flareBorder: flareBorder ?? this.flareBorder,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceTile: surfaceTile ?? this.surfaceTile,
      borderSubtle: borderSubtle ?? this.borderSubtle,
    );
  }

  @override
  AppTelemetryTheme lerp(ThemeExtension<AppTelemetryTheme>? other, double t) {
    if (other is! AppTelemetryTheme) return this;
    return AppTelemetryTheme(
      ivory: Color.lerp(ivory, other.ivory, t) ?? ivory,
      evergreen: Color.lerp(evergreen, other.evergreen, t) ?? evergreen,
      evergreenMid:
          Color.lerp(evergreenMid, other.evergreenMid, t) ?? evergreenMid,
      evergreenMuted:
          Color.lerp(evergreenMuted, other.evergreenMuted, t) ?? evergreenMuted,
      evergreenTint:
          Color.lerp(evergreenTint, other.evergreenTint, t) ?? evergreenTint,
      flare: Color.lerp(flare, other.flare, t) ?? flare,
      flareDeep: Color.lerp(flareDeep, other.flareDeep, t) ?? flareDeep,
      flareTint: Color.lerp(flareTint, other.flareTint, t) ?? flareTint,
      flareBorder: Color.lerp(flareBorder, other.flareBorder, t) ?? flareBorder,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t) ?? surfaceCard,
      surfaceTile: Color.lerp(surfaceTile, other.surfaceTile, t) ?? surfaceTile,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
    );
  }
}

/// Tema centralizado de la aplicación Fitness Tracker.
abstract final class AppTheme {
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(
      fontFeatures: tabularFigures,
    );
  }

  static ColorScheme get colorScheme => const ColorScheme(
        brightness: Brightness.light,
        primary: AppColors.evergreen,
        onPrimary: AppColors.ivory,
        primaryContainer: AppColors.evergreenTint,
        onPrimaryContainer: AppColors.evergreen,
        secondary: AppColors.evergreenMid,
        onSecondary: AppColors.ivory,
        secondaryContainer: AppColors.surfaceContainer,
        onSecondaryContainer: AppColors.evergreen,
        tertiary: AppColors.flare,
        onTertiary: AppColors.pureWhite,
        tertiaryContainer: AppColors.flareTint,
        onTertiaryContainer: AppColors.flareDeep,
        error: AppColors.flare,
        onError: AppColors.pureWhite,
        errorContainer: AppColors.flareTint,
        onErrorContainer: AppColors.flareDeep,
        surface: AppColors.ivory,
        onSurface: AppColors.evergreen,
        surfaceDim: AppColors.surfaceContainer,
        surfaceBright: AppColors.pureWhite,
        surfaceContainerLowest: AppColors.pureWhite,
        surfaceContainerLow: AppColors.surfaceElevated,
        surfaceContainer: AppColors.surfaceContainer,
        surfaceContainerHigh: AppColors.surfaceContainerHigh,
        surfaceContainerHighest: AppColors.surfaceContainerHigh,
        onSurfaceVariant: AppColors.evergreenMuted,
        outline: AppColors.outlineStrong,
        outlineVariant: AppColors.outline,
        shadow: AppColors.evergreenDeep,
        scrim: AppColors.evergreenDeep,
        inverseSurface: AppColors.evergreen,
        onInverseSurface: AppColors.ivory,
        inversePrimary: AppColors.evergreenTint,
      );

  static ThemeData get lightTheme {
    final ColorScheme scheme = colorScheme;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.ivory,
      extensions: const <ThemeExtension<dynamic>>[
        AppTelemetryTheme.light,
      ],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          height: 1.15,
        ),
        headlineSmall: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
        ),
        titleSmall: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: TextStyle(
          color: AppColors.evergreen,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          color: AppColors.evergreenMuted,
          height: 1.35,
        ),
        labelLarge: TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
        labelMedium: TextStyle(
          color: AppColors.evergreenMuted,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        labelSmall: TextStyle(
          color: AppColors.evergreenMuted,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.25,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.evergreen,
        foregroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ivory,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: AppColors.ivory),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        indicatorColor: AppColors.evergreen,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color:
                  selected ? AppColors.evergreen : AppColors.evergreenMuted,
              letterSpacing: 0.1,
            );
          },
        ),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return IconThemeData(
              size: 22,
              color: selected ? AppColors.ivory : AppColors.evergreenMuted,
            );
          },
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.outline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.evergreen,
          foregroundColor: AppColors.ivory,
          disabledBackgroundColor: AppColors.surfaceContainer,
          disabledForegroundColor: AppColors.evergreenMuted,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.evergreen,
          side: const BorderSide(color: AppColors.outlineStrong, width: 1.2),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.evergreen,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.pureWhite,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: const TextStyle(
          color: AppColors.evergreenMuted,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          color: AppColors.evergreenMuted.withValues(alpha: 0.72),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.evergreen, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.flare, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceElevated,
        selectedColor: AppColors.evergreen,
        disabledColor: AppColors.surfaceContainer,
        side: const BorderSide(color: AppColors.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: const TextStyle(
          color: AppColors.evergreen,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: AppColors.ivory,
          fontWeight: FontWeight.w700,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.evergreen,
        linearTrackColor: AppColors.surfaceContainerHigh,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.evergreen,
        contentTextStyle: const TextStyle(
          color: AppColors.ivory,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outline,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
