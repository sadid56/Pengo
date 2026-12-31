import 'package:linux_mobile/design_system/design.dart';
import 'package:material_ui/material_ui.dart';

/// Pure Material 3 tonal hero surface with a subtle theme-aware ambient glow.
class DistroBanner extends StatelessWidget {
  const DistroBanner({super.key, required this.distroId, required this.child});
  final String distroId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: AppLayout.card,
        border: Border.all(color: scheme.subtleBorder),
      ),
      child: ClipRRect(
        borderRadius: AppLayout.card,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: DistroLandscape(
                    distroId,
                    scheme.surfaceContainerLow,
                    accent: scheme.primary,
                    secondary: scheme.tertiary,
                    isDark: scheme.brightness == Brightness.dark,
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Minimal M3 ambient tonal backdrop — follows the active app color palette.
class DistroLandscape extends CustomPainter {
  const DistroLandscape(
    this.id,
    this.surface, {
    this.accent = const Color(0xFF1A73E8),
    this.secondary = const Color(0xFF7C4DFF),
    this.isDark = true,
  });

  final String id;
  final Color surface;
  final Color accent;
  final Color secondary;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final paint = Paint()..color = surface;
    canvas.drawRect(bounds, paint);

    // Subtle M3 top-right primary ambient wash.
    final primaryCenter = Offset(size.width * 0.92, size.height * 0.08);
    final primaryRadius = size.width * 0.72;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: isDark ? 0.14 : 0.09),
            accent.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 1.0],
        ).createShader(
          Rect.fromCircle(center: primaryCenter, radius: primaryRadius),
        ),
    );

    // Ultra-soft bottom-left secondary wash for subtle depth.
    final secondaryCenter = Offset(size.width * 0.08, size.height * 0.96);
    final secondaryRadius = size.width * 0.55;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            secondary.withValues(alpha: isDark ? 0.07 : 0.04),
            secondary.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 1.0],
        ).createShader(
          Rect.fromCircle(center: secondaryCenter, radius: secondaryRadius),
        ),
    );
  }

  @override
  bool shouldRepaint(DistroLandscape old) =>
      old.id != id ||
      old.surface != surface ||
      old.accent != accent ||
      old.secondary != secondary ||
      old.isDark != isDark;
}
