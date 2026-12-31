import 'package:material_ui/material_ui.dart';

export 'expressive_indicators.dart';

/// Layout shared by the four tabs and their bottom sheets.
abstract final class AppLayout {
  static const gutter = 18.0;
  static const pageTop = 6.0;
  static const page = EdgeInsets.fromLTRB(gutter, pageTop, gutter, 32);
  static const sheet = EdgeInsets.fromLTRB(gutter, 4, gutter, 20);
  static const row = EdgeInsets.symmetric(horizontal: 14, vertical: 12);
  static const sectionGap = SizedBox(height: 22);
  static const cardGap = SizedBox(height: 14);
  static const gridGap = 10.0;
  static const card = BorderRadius.all(Radius.circular(24));
  static const tile = BorderRadius.all(Radius.circular(20));
  static const control = BorderRadius.all(Radius.circular(16));
  static const transition = Duration(milliseconds: 180);
}

extension AppColors on ColorScheme {
  // Keep brand fills intact while giving small text and icons more contrast.
  Color brandInk(Color brand) =>
      Color.lerp(brand, onSurface, brightness == Brightness.dark ? .4 : .28)!;

  Color get success => brightness == Brightness.dark
      ? const Color(0xff78dfbb)
      : const Color(0xff087354);
  Color get warning => brightness == Brightness.dark
      ? const Color(0xffffd382)
      : const Color(0xff875500);
  Color get subtleBorder => brightness == Brightness.dark
      ? Colors.white.withValues(alpha: .08)
      : outlineVariant.withValues(alpha: .45);
}

abstract final class AppCopy {
  static const backgroundTitle = 'Background downloads';
  static const backgroundHint = 'Allow background activity during installation';
}

/// Global opt-in micro-animation switch, also honoring OS Reduce Motion.
class AppMotion extends InheritedWidget {
  const AppMotion({super.key, required this.enabled, required super.child});

  final bool enabled;

  static bool of(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<AppMotion>();
    final systemDisabled =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return (widget?.enabled ?? true) && !systemDisabled;
  }

  static Duration duration(BuildContext context, Duration normal) =>
      of(context) ? normal : Duration.zero;

  @override
  bool updateShouldNotify(AppMotion oldWidget) => enabled != oldWidget.enabled;
}
