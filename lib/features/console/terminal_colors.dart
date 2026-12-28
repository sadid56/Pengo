import 'package:linux_mobile/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Keep explicit ANSI black and white available for full-screen applications.
TerminalTheme terminalColors(ColorScheme scheme) {
  Color accent(Color color) => Color.lerp(color, scheme.onSurface, .18)!;
  final cyan = scheme.brightness == Brightness.dark
      ? Colors.cyan.shade200
      : Colors.cyan.shade900;
  return TerminalTheme(
    foreground: scheme.onSurface,
    background: scheme.surfaceContainerLow,
    cursor: scheme.primary,
    selection: scheme.primary.withValues(alpha: .26),
    black: Colors.black,
    white: Colors.white70,
    brightBlack: scheme.onSurfaceVariant,
    brightWhite: Colors.white,
    red: scheme.error,
    green: scheme.success,
    yellow: scheme.warning,
    blue: scheme.primary,
    magenta: scheme.tertiary,
    cyan: cyan,
    brightRed: accent(scheme.error),
    brightGreen: accent(scheme.success),
    brightYellow: accent(scheme.warning),
    brightBlue: accent(scheme.primary),
    brightMagenta: accent(scheme.tertiary),
    brightCyan: accent(cyan),
    searchHitBackground: scheme.secondaryContainer,
    searchHitBackgroundCurrent: scheme.primaryContainer,
    searchHitForeground: scheme.onPrimaryContainer,
  );
}
