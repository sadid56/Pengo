import 'package:linux_mobile/design_system/design.dart';
import 'package:material_ui/material_ui.dart';

/// Clip the composited artwork once so layered paints share one smooth edge.
class DistroBanner extends StatelessWidget {
  const DistroBanner({super.key, required this.distroId, required this.child});
  final String distroId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
        borderRadius: AppLayout.card,
        clipBehavior: Clip.antiAliasWithSaveLayer,
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: AppMotion.duration(
                  context, const Duration(milliseconds: 380)),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              child: RepaintBoundary(
                key: ValueKey(distroId),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: DistroLandscape(distroId,
                      Theme.of(context).colorScheme.surfaceContainerLow),
                ),
              ),
            ),
          ),
          child,
        ]));
  }
}

/// The sky and foreground share the full card bounds. Keep the sun circular
/// when wrapping controls or install progress change the height.
class DistroLandscape extends CustomPainter {
  const DistroLandscape(this.id, this.surface);

  final String id;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final (sky, glow, ridge) = switch (id) {
      'debian' => (0xffb33971, 0xffffbb92, 0xff6d133e),
      'kali' => (0xff292058, 0xff9984e3, 0xff18143c),
      'fedora' => (0xff215abc, 0xff8ee9ef, 0xff143881),
      _ => (0xff0b699a, 0xff74edcf, 0xff093857),
    };
    final bounds = Offset.zero & size;
    final sun = Offset(size.width * .81, size.height * .27);
    final radius = (size.width * .075).clamp(18.0, 36.0);
    final paint = Paint();
    canvas.drawRect(
        bounds,
        paint
          ..shader = RadialGradient(
            colors: [Color(glow), Color(sky)],
            radius: .56,
          ).createShader(
              Rect.fromCircle(center: sun, radius: size.width * .75)));
    canvas.drawCircle(
        sun,
        radius * 2.6,
        paint
          ..shader = const RadialGradient(
            colors: [Colors.white54, Color(0x00ffffff)],
            radius: .5,
          ).createShader(Rect.fromCircle(center: sun, radius: radius * 2.6)));
    paint.shader = null;
    var disc = Path()..addOval(Rect.fromCircle(center: sun, radius: radius));
    if (id == 'kali') {
      final shadow = Rect.fromCircle(
        center: sun.translate(-radius * .45, -radius * .28),
        radius: radius,
      );
      disc =
          Path.combine(PathOperation.difference, disc, Path()..addOval(shadow));
    }
    canvas.drawPath(disc, paint..color = const Color(0xfffff6e5));

    // Overlapping silhouettes continue behind the action row to the lower edge.
    canvas.save();
    canvas.scale(size.width / 360, size.height / 240);
    for (var layer = 0; layer < 5; layer++) {
      final y = 85.0 + layer * 34;
      final shift = layer.isEven ? 0.0 : 38.0;
      final path = Path()..moveTo(0, y + 12);
      switch (id) {
        case 'arch':
          path
            ..lineTo(96, y - 22 + shift)
            ..lineTo(164, y + 4)
            ..lineTo(242 + shift, y - 46)
            ..lineTo(298 + shift, y + 1)
            ..lineTo(360, y - 30);
        case 'kali':
          path
            ..lineTo(96, y - 24 + shift)
            ..lineTo(176, y + 19)
            ..lineTo(225 + shift, y - 11)
            ..lineTo(270 + shift, y + 6)
            ..lineTo(360, y - 26 + shift * .45);
        case 'fedora':
          path
            ..cubicTo(110, y + 58 - shift, 164, y - 72, 234, y - shift * .6)
            ..quadraticBezierTo(311, y + 46, 360, y - 32);
        default:
          path
            ..cubicTo(
                100, y - 68, 191, y + 65 - shift, 286, y + 4 - shift * .55)
            ..quadraticBezierTo(336, y - 28, 360, y - 10 + shift * .5);
      }
      path
        ..lineTo(360, 300)
        ..lineTo(0, 300)
        ..close();
      final tone = Color.lerp(Color(sky), Color(ridge), layer / 4)!;
      canvas.drawPath(
          path,
          paint
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                tone.withValues(alpha: .48 + layer * .1),
                Color(glow).withValues(alpha: .42)
              ],
            ).createShader(Rect.fromLTWH(0, y - 36, 360, 115)));
    }
    canvas.restore();

    // Protect text at the top left without fading the bottom back to a flat surface.
    canvas.drawRect(
        bounds,
        paint
          ..shader = LinearGradient(
            begin: const Alignment(-.58, -.75),
            end: const Alignment(.78, .6),
            colors: [
              surface.withValues(alpha: .97),
              surface.withValues(alpha: .83),
              surface.withValues(alpha: .17),
              surface.withValues(alpha: .08),
            ],
            stops: const [0, .48, .81, 1],
          ).createShader(bounds));
  }

  @override
  bool shouldRepaint(DistroLandscape oldDelegate) =>
      id != oldDelegate.id || surface != oldDelegate.surface;
}
