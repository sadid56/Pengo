import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/core/models/display_config.dart';

/// Small illustrations of the launcher, panels and window layout.
class DesktopPreview extends StatelessWidget {
  const DesktopPreview({super.key, required this.desktop});

  final DesktopEnvironment desktop;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CustomPaint(
          size: const Size(72, 52), painter: _PreviewPainter(desktop)),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  const _PreviewPainter(this.desktop);
  final DesktopEnvironment desktop;

  @override
  void paint(Canvas canvas, Size size) {
    final (sky, accent) = switch (desktop) {
      DesktopEnvironment.openbox => (0xff064e5d, 0xff41dfb2),
      DesktopEnvironment.xfce4 => (0xff29388a, 0xff60baff),
      DesktopEnvironment.lxqt => (0xff046a89, 0xff72e6f6),
      DesktopEnvironment.plasmaMobile => (0xff552493, 0xffff808d),
      DesktopEnvironment.phosh => (0xff37175d, 0xffbf86ff),
    };
    const bounds = Rect.fromLTWH(0, 0, 72, 52);
    final paint = Paint();
    canvas.drawRect(
        bounds,
        paint
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(sky), Color(accent)],
          ).createShader(bounds));
    paint.shader = null;
    canvas.drawPath(
        Path()
          ..moveTo(0, 40)
          ..quadraticBezierTo(44, 38, 72, 4)
          ..lineTo(72, 52)
          ..lineTo(0, 52)
          ..close(),
        paint..color = Colors.white24);
    canvas.drawPath(
        Path()
          ..moveTo(0, 21)
          ..lineTo(72, 46)
          ..lineTo(72, 52)
          ..lineTo(0, 52)
          ..close(),
        paint..color = Colors.black12);

    void box(double x, double y, double w, double h, Color color,
        [double r = 1]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
          paint..color = color);
    }

    const ink = Color(0xff1d253a);
    const colors = [
      Color(0xffffc96c),
      Color(0xff72e6bd),
      Color(0xff8abfff),
      Color(0xffff94ac),
      Colors.white
    ];
    void apps(double x, double y, int count, double edge, double gap) {
      for (var i = 0; i < count; i++) {
        box(x + i * (edge + gap), y, edge, edge, colors[i % colors.length],
            edge * .3);
      }
    }

    void panel(double y) {
      box(0, y, 72, 6, ink, 0);
      apps(3, y + 1, 3, 4, 2);
      box(60, y + 2, 9, 2, Colors.white70);
    }

    void window(double x, double y) {
      box(x, y + 2, 32, 21, Colors.black26, 3);
      box(x, y, 32, 21, Colors.white, 3);
      box(x + 3, y + 3, 14, 2, Color(sky));
      box(x + 26, y + 3, 3, 3, Color(accent));
      box(x + 3, y + 8, 8, 10, Color(accent));
      box(x + 14, y + 9, 14, 2, Colors.black26);
      box(x + 14, y + 14, 9, 2, Colors.black12);
    }

    switch (desktop) {
      case DesktopEnvironment.openbox:
        apps(15, 10, 4, 7, 5);
        apps(15, 22, 4, 7, 5);
        box(12, 38, 48, 10, Colors.black54, 5);
        apps(17, 40, 5, 6, 2);
      case DesktopEnvironment.xfce4:
        panel(0);
        window(21, 13);
        box(16, 41, 40, 8, ink, 3);
        apps(20, 43, 5, 4, 3);
      case DesktopEnvironment.lxqt:
        panel(46);
        box(4, 13, 25, 32, Colors.white, 2);
        for (var i = 0; i < 4; i++) {
          box(7, 16 + i * 7.0, 5, 5, Color(sky));
          box(14, 17 + i * 7.0, 11, 2, Colors.black26);
        }
      case DesktopEnvironment.plasmaMobile:
        window(29, 8);
        window(11, 18);
        panel(46);
      case DesktopEnvironment.phosh:
        box(22, 3, 28, 46, ink, 5);
        box(31, 7, 10, 2, Colors.white54);
        for (var i = 0; i < 3; i++) {
          apps(26, 14 + i * 8.0, 3, 5, 2.5);
        }
        box(30, 44, 12, 1.5, Colors.white);
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter oldDelegate) =>
      desktop != oldDelegate.desktop;
}
