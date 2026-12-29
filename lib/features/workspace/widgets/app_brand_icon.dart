import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Renders a package's real icon:
/// 1. Local PNG from the installed guest rootfs (`/usr/share/icons` or `/usr/share/pixmaps`),
/// 2. Live PNG fetched dynamically by package slug from the open-source dashboard-icons CDN,
/// 3. Clean Material 3 monogram/package fallback when offline or for headless CLI packages.
class AppBrandIcon extends StatelessWidget {
  const AppBrandIcon({
    super.key,
    required this.packageName,
    this.localIconPath,
    this.size = 38,
  });

  final String packageName;
  final String? localIconPath;
  final double size;

  static String _iconSlug(String pkg) {
    var s = pkg.trim().toLowerCase();
    for (final suffix in const [
      '-fresh',
      '-still',
      '-qt',
      '-gtk',
      '-free',
      '-esr',
      '-bin',
      '-desktop',
      '-client',
      '-clients',
    ]) {
      if (s.endsWith(suffix) && s.length > suffix.length) {
        s = s.substring(0, s.length - suffix.length);
      }
    }
    return switch (s) {
      'python3' => 'python',
      'golang' => 'go',
      'rustc' => 'rust',
      'sqlitebrowser' => 'sqlite',
      'firefox-esr' => 'firefox',
      _ => s,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final slug = _iconSlug(packageName);
    final url =
        'https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/$slug.png';

    Widget fallback() => Icon(
          Icons.inventory_2_outlined,
          size: size * 0.50,
          color: scheme.primary,
        );

    final Widget image;
    if (localIconPath != null &&
        localIconPath!.isNotEmpty &&
        File(localIconPath!).existsSync()) {
      image = Image.file(
        File(localIconPath!),
        width: size * 0.64,
        height: size * 0.64,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => fallback(),
      );
    } else {
      image = Image.network(
        url,
        width: size * 0.64,
        height: size * 0.64,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => fallback(),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: image,
    );
  }
}
