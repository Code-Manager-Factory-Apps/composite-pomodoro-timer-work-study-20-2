import 'package:material_ui/material_ui.dart';

/// Semantic color tokens for the Composite Pomodoro Timer's calm editorial
/// light and dark themes.
@immutable
class PomodoroPalette extends ThemeExtension<PomodoroPalette> {
  const PomodoroPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.workAccent,
    required this.studyAccent,
    required this.screenBreakAccent,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color workAccent;
  final Color studyAccent;
  final Color screenBreakAccent;

  static const PomodoroPalette light = PomodoroPalette(
    canvas: Color(0xFFF7F5F0),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEFECE5),
    border: Color(0xFFE2DDD3),
    inkPrimary: Color(0xFF1C1B19),
    inkSecondary: Color(0xFF5E5A52),
    workAccent: Color(0xFF3D5A80),
    studyAccent: Color(0xFF2F6F5E),
    screenBreakAccent: Color(0xFFC85A32),
  );

  static const PomodoroPalette dark = PomodoroPalette(
    canvas: Color(0xFF141312),
    surface: Color(0xFF1E1C1A),
    surfaceMuted: Color(0xFF282522),
    border: Color(0xFF322E2A),
    inkPrimary: Color(0xFFF2EFE9),
    inkSecondary: Color(0xFFA8A298),
    workAccent: Color(0xFF3D5A80),
    studyAccent: Color(0xFF2F6F5E),
    screenBreakAccent: Color(0xFFC85A32),
  );

  /// Soft translucent background tint for a given timer accent.
  Color softTint(Color accent, {double alpha = 0.12}) =>
      accent.withValues(alpha: alpha);

  @override
  PomodoroPalette copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? workAccent,
    Color? studyAccent,
    Color? screenBreakAccent,
  }) {
    return PomodoroPalette(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      workAccent: workAccent ?? this.workAccent,
      studyAccent: studyAccent ?? this.studyAccent,
      screenBreakAccent: screenBreakAccent ?? this.screenBreakAccent,
    );
  }

  @override
  PomodoroPalette lerp(covariant ThemeExtension<PomodoroPalette>? other, double t) {
    if (other is! PomodoroPalette) return this;
    return PomodoroPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      workAccent: Color.lerp(workAccent, other.workAccent, t)!,
      studyAccent: Color.lerp(studyAccent, other.studyAccent, t)!,
      screenBreakAccent:
          Color.lerp(screenBreakAccent, other.screenBreakAccent, t)!,
    );
  }
}

/// Editorial light and dark Material 3 themes with tabular numeric typography.
abstract final class AppTheme {
  static const Color workAccent = Color(0xFF3D5A80);
  static const Color studyAccent = Color(0xFF2F6F5E);
  static const Color screenBreakAccent = Color(0xFFC85A32);

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Large countdown numeral style with fixed-width tabular figures.
  static TextStyle countdownStyle(
    BuildContext context, {
    double fontSize = 52,
    Color? color,
  }) {
    final palette = paletteOf(context);
    return TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      letterSpacing: -1.5,
      height: 1.05,
      color: color ?? palette.inkPrimary,
      fontFeatures: tabularFigures,
    );
  }

  /// Compact tabular numeral style for counters, targets (e.g. 3 / 6), and logs.
  static TextStyle numericLabelStyle(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    final palette = paletteOf(context);
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: 1.25,
      color: color ?? palette.inkPrimary,
      fontFeatures: tabularFigures,
    );
  }

  static PomodoroPalette paletteOf(BuildContext context) {
    final ext = Theme.of(context).extension<PomodoroPalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? PomodoroPalette.dark
        : PomodoroPalette.light;
  }

  static ThemeData get light => _buildTheme(
        brightness: Brightness.light,
        palette: PomodoroPalette.light,
      );

  static ThemeData get dark => _buildTheme(
        brightness: Brightness.dark,
        palette: PomodoroPalette.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required PomodoroPalette palette,
  }) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: workAccent,
      onPrimary: Colors.white,
      primaryContainer: workAccent.withValues(alpha: isDark ? 0.24 : 0.14),
      onPrimaryContainer: isDark ? const Color(0xFFD0E0F5) : const Color(0xFF15253B),
      secondary: studyAccent,
      onSecondary: Colors.white,
      secondaryContainer: studyAccent.withValues(alpha: isDark ? 0.24 : 0.14),
      onSecondaryContainer: isDark ? const Color(0xFFC8EDE2) : const Color(0xFF0E3329),
      tertiary: screenBreakAccent,
      onTertiary: Colors.white,
      tertiaryContainer:
          screenBreakAccent.withValues(alpha: isDark ? 0.24 : 0.14),
      onTertiaryContainer: isDark ? const Color(0xFFFFD8CB) : const Color(0xFF4D1A08),
      error: isDark ? const Color(0xFFE57373) : const Color(0xFFB3261E),
      onError: Colors.white,
      surface: palette.surface,
      onSurface: palette.inkPrimary,
      surfaceContainerHighest: palette.surfaceMuted,
      onSurfaceVariant: palette.inkSecondary,
      outline: palette.border,
      outlineVariant: palette.border.withValues(alpha: 0.6),
      shadow: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
      scrim: Colors.black.withValues(alpha: 0.5),
      inverseSurface:
          isDark ? PomodoroPalette.light.surface : PomodoroPalette.dark.surface,
      onInverseSurface: isDark
          ? PomodoroPalette.light.inkPrimary
          : PomodoroPalette.dark.inkPrimary,
      inversePrimary: workAccent,
    );

    final baseText =
        (isDark ? Typography.material2021().white : Typography.material2021().black)
            .apply(
      bodyColor: palette.inkPrimary,
      displayColor: palette.inkPrimary,
    );

    final textTheme = baseText.copyWith(
      displayLarge: baseText.displayLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: -1.5,
        fontFeatures: tabularFigures,
      ),
      displayMedium: baseText.displayMedium?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: -1.0,
        fontFeatures: tabularFigures,
      ),
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        height: 1.45,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        color: palette.inkSecondary,
        height: 1.45,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        fontFeatures: tabularFigures,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvas,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.canvas,
        foregroundColor: palette.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: palette.inkPrimary,
          fontSize: 20,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: BorderSide(color: palette.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.surfaceMuted,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.inkPrimary : palette.inkSecondary,
          );
        }),
      ),
    );
  }
}
