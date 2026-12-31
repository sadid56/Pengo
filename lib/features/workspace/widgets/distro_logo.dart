import 'package:material_ui/material_ui.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/design_system/design.dart';

/// Renders the official brand emblem for each supported distribution.
class DistroLogo extends StatelessWidget {
  const DistroLogo({
    super.key,
    required this.distroId,
    this.size = 44,
    this.highlighted = false,
    this.circular = false,
  });

  final String distroId;
  final double size;
  final bool highlighted;
  final bool circular;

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
    final tint = Color.lerp(
      scheme.primary,
      scheme.onSurface,
      scheme.brightness == Brightness.dark ? .36 : .19,
    )!;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        shape: circular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circular ? null : BorderRadius.circular(size * 0.30),
      ),
      child: Image.asset(
        assetFor(distroId),
        fit: BoxFit.contain,
        gaplessPlayback: true,
        cacheWidth:
            (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(32, 256),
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
