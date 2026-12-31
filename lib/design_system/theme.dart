import 'package:linux_mobile/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum AppColorPalette {
  play(
    label: 'Play Blue',
    seed: Color(0xFF1A73E8),
    previewAccent: Color(0xFFA8C7FA),
    darkSurface: Color(0xFF131314),
    darkContainer: Color(0xFF1E1F20),
    darkContainerHigh: Color(0xFF28292A),
    lightSurface: Color(0xFFF8F9FA),
  ),
  emerald(
    label: 'Emerald',
    seed: Color(0xFF0F8B6D),
    previewAccent: Color(0xFF7AD8BE),
    darkSurface: Color(0xFF111514),
    darkContainer: Color(0xFF1B201E),
    darkContainerHigh: Color(0xFF252B28),
    lightSurface: Color(0xFFF4F8F6),
  ),
  amethyst(
    label: 'Amethyst',
    seed: Color(0xFF7C4DFF),
    previewAccent: Color(0xFFCBB8FF),
    darkSurface: Color(0xFF141318),
    darkContainer: Color(0xFF1F1D26),
    darkContainerHigh: Color(0xFF2A2734),
    lightSurface: Color(0xFFF7F5FC),
  );

  const AppColorPalette({
    required this.label,
    required this.seed,
    required this.previewAccent,
    required this.darkSurface,
    required this.darkContainer,
    required this.darkContainerHigh,
    required this.lightSurface,
  });

  final String label;
  final Color seed;
  final Color previewAccent;
  final Color darkSurface;
  final Color darkContainer;
  final Color darkContainerHigh;
  final Color lightSurface;

  static AppColorPalette fromName(String? raw) => values.firstWhere(
        (p) => p.name == raw,
        orElse: () => AppColorPalette.play,
      );
}

class AppTheme {
  static final Map<AppColorPalette, ThemeData> _lightCache = {};
  static final Map<AppColorPalette, ThemeData> _darkCache = {};

  static ThemeData light([AppColorPalette palette = AppColorPalette.play]) {
    return _lightCache.putIfAbsent(palette, () {
      final scheme = ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: Brightness.light,
        surface: palette.lightSurface,
        surfaceContainerLow: Colors.white,
      );
      return _base(scheme);
    });
  }

  static ThemeData dark([AppColorPalette palette = AppColorPalette.play]) {
    return _darkCache.putIfAbsent(palette, () {
      final scheme = ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: Brightness.dark,
        surface: palette.darkSurface,
        surfaceContainerLow: palette.darkContainer,
        surfaceContainerHigh: palette.darkContainerHigh,
      );
      return _base(scheme);
    });
  }

  static ThemeData _base(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: scheme.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: scheme.brightness,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              scheme.brightness == Brightness.dark
                  ? Brightness.light
                  : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: AppLayout.card,
          side: BorderSide(color: scheme.subtleBorder),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const RoundedRectangleBorder(
            borderRadius: AppLayout.control,
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: const RoundedRectangleBorder(
            borderRadius: AppLayout.control,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(
          color: scheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.1)
              : scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(
            BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        modalBackgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(
          alpha: scheme.brightness == Brightness.dark ? 0.74 : 0.50,
        ),
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.45),
        dragHandleSize: const Size(38, 4),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          side: BorderSide(color: scheme.subtleBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: scheme.subtleBorder),
        ),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        contentTextStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontSize: 14,
          height: 1.45,
        ),
      ),
      sliderTheme: SliderThemeData(
        // ignore: deprecated_member_use
        year2023: false,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.14),
        valueIndicatorColor: scheme.inverseSurface,
        valueIndicatorTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>(
          (states) => states.contains(WidgetState.selected)
              ? const Icon(Icons.check_rounded, size: 14)
              : const Icon(Icons.close_rounded, size: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: scheme.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: scheme.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.subtleBorder,
        thickness: 1,
        space: 1,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
    );
  }
}
