import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/design_system/design.dart';

/// Renders the official brand emblem for each supported distribution.
class DistroLogo extends StatelessWidget {
  const DistroLogo({
    super.key,
    required this.distroId,
    this.size = 44,
    this.highlighted = false,
  });

  final String distroId;
  final double size;
  final bool highlighted;

  static Color brandColorFor(String distroId) =>
      Color(DistroProfile.byId(distroId).brandColorValue);

  static String assetFor(String distroId) {
    final id = DistroProfile.byId(distroId).id;
    return switch (id) {
      'debian' => 'assets/distros/debian.png',
      'kali' => 'assets/distros/kali.png',
      'fedora' => 'assets/distros/fedora.png',
      _ => 'assets/distros/arch.png',
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = brandColorFor(distroId);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = highlighted
        ? brand.withValues(alpha: isDark ? 0.24 : 0.16)
        : scheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.72 : 0.8);

    return AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 200)),
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(
          color: highlighted
              ? brand.withValues(alpha: 0.55)
              : scheme.outlineVariant.withValues(alpha: 0.35),
          width: highlighted ? 1.5 : 1.0,
        ),
      ),
      child: Image.asset(
        assetFor(distroId),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            DistroProfile.byId(distroId).shortName.substring(0, 1),
            style: TextStyle(
              fontSize: size * 0.42,
              fontWeight: FontWeight.w800,
              color: scheme.brandInk(brand),
            ),
          ),
        ),
      ),
    );
  }
}
