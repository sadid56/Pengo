import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';

/// Material 3 Expressive segmented linear progress bar with pill outer ends,
/// a clean gap with a vertical handle divider, and a subtle trailing stop dot.
///
/// When [value] is null, renders a smooth M3 Expressive indeterminate bar.
class ExpressiveLinearProgressBar extends StatelessWidget {
  const ExpressiveLinearProgressBar({
    super.key,
    this.value,
    this.color,
    this.trackColor,
    this.height = 12,
    this.showDivider = true,
    this.showStopDot = true,
    this.leadingIcon,
    this.trailingIcon,
  });

  /// Fraction between 0.0 and 1.0, or null for indeterminate animation.
  final double? value;
  final Color? color;
  final Color? trackColor;
  final double height;
  final bool showDivider;
  final bool showStopDot;
  final IconData? leadingIcon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = color ?? scheme.primary;
    final track = trackColor ?? scheme.surfaceContainerHighest;

    if (value == null) {
      return _IndeterminateExpressiveBar(
        color: active,
        trackColor: track,
        height: height,
      );
    }

    final clamped = value!.clamp(0.0, 1.0);
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 320),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => _DeterminateExpressiveBar(
        progress: progress,
        color: active,
        trackColor: track,
        height: height,
        showDivider: showDivider,
        showStopDot: showStopDot,
        leadingIcon: leadingIcon,
        trailingIcon: trailingIcon,
      ),
    );
  }
}

class _DeterminateExpressiveBar extends StatelessWidget {
  const _DeterminateExpressiveBar({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.height,
    required this.showDivider,
    required this.showStopDot,
    this.leadingIcon,
    this.trailingIcon,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double height;
  final bool showDivider;
  final bool showStopDot;
  final IconData? leadingIcon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final outerRadius = Radius.circular(height / 2);
    final innerRadius = Radius.circular(math.min(4.0, height / 3));
    final dividerWidth = showDivider ? 3.5 : 0.0;
    final gap = showDivider ? 11.0 : 5.0;
    final barHeight = showDivider ? height + 6.0 : height;

    return SizedBox(
      height: barHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalW = constraints.maxWidth;
          if (totalW <= 0) return const SizedBox.shrink();

          final hasActive = progress > 0.004;
          final hasInactive = progress < 0.996;
          final usableW = hasActive && hasInactive
              ? math.max(0.0, totalW - gap)
              : totalW;
          final activeW = hasActive
              ? (hasInactive
                  ? (usableW * progress).clamp(height * 0.6, usableW)
                  : totalW)
              : 0.0;
          final inactiveW = hasInactive
              ? math.max(0.0, totalW - activeW - (hasActive ? gap : 0.0))
              : 0.0;

          final onActive = ThemeData.estimateBrightnessForColor(color) ==
                  Brightness.dark
              ? Colors.white
              : scheme.onPrimary;
          final iconSize = (height * 0.58).clamp(11.0, 16.0);

          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Row(
                children: [
                  if (hasActive)
                    Container(
                      width: activeW,
                      height: height,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.horizontal(
                          left: outerRadius,
                          right: hasInactive ? innerRadius : outerRadius,
                        ),
                      ),
                      alignment: Alignment.centerLeft,
                      padding: EdgeInsets.only(left: height * 0.34),
                      child: leadingIcon != null && activeW >= height * 1.45
                          ? Icon(leadingIcon, size: iconSize, color: onActive)
                          : null,
                    ),
                  if (hasActive && hasInactive) SizedBox(width: gap),
                  if (hasInactive)
                    Container(
                      width: inactiveW,
                      height: height,
                      decoration: BoxDecoration(
                        color: trackColor,
                        borderRadius: BorderRadius.horizontal(
                          left: hasActive ? innerRadius : outerRadius,
                          right: outerRadius,
                        ),
                      ),
                      alignment: Alignment.centerRight,
                      padding: EdgeInsets.only(right: height * 0.34),
                      child: trailingIcon != null && inactiveW >= height * 1.45
                          ? Icon(
                              trailingIcon,
                              size: iconSize,
                              color: color.withValues(alpha: 0.78),
                            )
                          : (showStopDot && inactiveW >= height * 0.9)
                              ? Container(
                                  width: (height * 0.32).clamp(3.0, 5.0),
                                  height: (height * 0.32).clamp(3.0, 5.0),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.65),
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : null,
                    ),
                ],
              ),
              if (showDivider && hasActive && hasInactive)
                Positioned(
                  left: activeW + (gap - dividerWidth) / 2,
                  child: Container(
                    width: dividerWidth,
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _IndeterminateExpressiveBar extends StatefulWidget {
  const _IndeterminateExpressiveBar({
    required this.color,
    required this.trackColor,
    required this.height,
  });

  final Color color;
  final Color trackColor;
  final double height;

  @override
  State<_IndeterminateExpressiveBar> createState() =>
      _IndeterminateExpressiveBarState();
}

class _IndeterminateExpressiveBarState
    extends State<_IndeterminateExpressiveBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.of(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0.35;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outer = Radius.circular(widget.height / 2);
    final inner = Radius.circular(math.min(4.0, widget.height / 3));
    const gap = 5.0;

    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_controller.value);
          // Smoothly sweep a pill across the track with dynamic width.
          final pillFraction = 0.26 + 0.16 * math.sin(t * math.pi);
          final start = (t * (1.0 + pillFraction)) - pillFraction;
          final end = start + pillFraction;
          final clampedStart = start.clamp(0.0, 1.0);
          final clampedEnd = end.clamp(0.0, 1.0);

          return LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              if (w <= 0) return const SizedBox.shrink();

              final leftW = math.max(0.0, clampedStart * w - gap);
              final activeLeft = clampedStart * w;
              final activeW = math.max(0.0, (clampedEnd - clampedStart) * w);
              final rightLeft = math.min(w, clampedEnd * w + gap);
              final rightW = math.max(0.0, w - rightLeft);

              return Stack(
                children: [
                  if (leftW > 2)
                    Positioned(
                      left: 0,
                      width: leftW,
                      height: widget.height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.trackColor,
                          borderRadius: BorderRadius.horizontal(
                            left: outer,
                            right: inner,
                          ),
                        ),
                      ),
                    ),
                  if (activeW > 2)
                    Positioned(
                      left: activeLeft,
                      width: activeW,
                      height: widget.height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.color,
                          borderRadius: BorderRadius.circular(widget.height / 2),
                        ),
                      ),
                    ),
                  if (rightW > 2)
                    Positioned(
                      left: rightLeft,
                      width: rightW,
                      height: widget.height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.trackColor,
                          borderRadius: BorderRadius.horizontal(
                            left: inner,
                            right: outer,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Material 3 Expressive multi-shape morphing loading indicator (Play Store /
/// Android 16 style): smoothly morphs through organic polygons while rotating.
class ExpressiveLoadingIndicator extends StatefulWidget {
  const ExpressiveLoadingIndicator({
    super.key,
    this.size = 24,
    this.color,
    this.contained = false,
    this.containerColor,
  });

  /// Overall diameter of the indicator.
  final double size;

  /// Shape fill color. Defaults to [ColorScheme.primary] (or
  /// [ColorScheme.onPrimaryContainer] when [contained] is true).
  final Color? color;

  /// When true, wraps the morphing shape inside an M3 Expressive circular
  /// tonal container (ideal for full-page loading states).
  final bool contained;

  final Color? containerColor;

  @override
  State<ExpressiveLoadingIndicator> createState() =>
      _ExpressiveLoadingIndicatorState();
}

class _ExpressiveLoadingIndicatorState extends State<ExpressiveLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.of(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = widget.color ??
        (widget.contained ? scheme.onPrimaryContainer : scheme.primary);
    final bg = widget.containerColor ?? scheme.primaryContainer;

    final painter = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.contained ? widget.size * 0.66 : widget.size),
          painter: _MorphingShapePainter(
            progress: _controller.value,
            color: fill,
          ),
        ),
      ),
    );

    if (!widget.contained) {
      return SizedBox.square(dimension: widget.size, child: painter);
    }

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: painter,
    );
  }
}

class _MorphingShapePainter extends CustomPainter {
  _MorphingShapePainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  static const int _samples = 96;
  static const int _shapeCount = 6;

  static final List<List<double>> _shapes = _buildShapes();

  static List<List<double>> _buildShapes() {
    List<double> sample(double Function(double theta) radiusFn) {
      return List<double>.generate(_samples, (i) {
        final theta = (2 * math.pi * i) / _samples;
        return radiusFn(theta);
      });
    }

    return [
      // 0: 8-lobe soft burst (Play Store flower/cookie)
      sample((t) => 0.80 + 0.16 * math.cos(8 * t)),
      // 1: 4-leaf clover
      sample((t) => 0.76 + 0.21 * math.cos(4 * t)),
      // 2: Soft rounded square (squircle)
      sample((t) {
        final c = math.cos(t).abs();
        final s = math.sin(t).abs();
        final denom = math.pow(math.pow(c, 3.2) + math.pow(s, 3.2), 1 / 3.2);
        return (0.82 / denom).clamp(0.60, 0.96);
      }),
      // 3: 6-lobe scallop
      sample((t) => 0.79 + 0.17 * math.cos(6 * t)),
      // 4: Soft expressive pill / oval
      sample((t) => 0.75 + 0.22 * math.cos(2 * t)),
      // 5: 5-lobe soft star cookie
      sample((t) => 0.79 + 0.17 * math.cos(5 * t)),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) / 2;
    if (radius <= 0) return;

    final scaled = progress * _shapeCount;
    final fromIdx = scaled.floor() % _shapeCount;
    final toIdx = (fromIdx + 1) % _shapeCount;
    final localT = Curves.easeInOutCubic.transform(scaled - scaled.floor());

    // Continuous rotation + expressive quarter-turn kick per morph.
    final rotation =
        progress * 2 * math.pi + (fromIdx + localT) * (math.pi / 3);

    final fromShape = _shapes[fromIdx];
    final toShape = _shapes[toIdx];

    final path = Path();
    for (var i = 0; i < _samples; i++) {
      final theta = (2 * math.pi * i) / _samples + rotation;
      final r = (fromShape[i] + (toShape[i] - fromShape[i]) * localT) * radius;
      final x = size.width / 2 + r * math.cos(theta);
      final y = size.height / 2 + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MorphingShapePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Material 3 Expressive wavy (squiggly) linear progress bar — continuous
/// animated sine-wave active stroke, vertical pill divider, flat inactive
/// track, and trailing stop dot. Ideal for downloads and deletion progress.
class ExpressiveWavyLinearProgressBar extends StatefulWidget {
  const ExpressiveWavyLinearProgressBar({
    super.key,
    this.value,
    this.color,
    this.trackColor,
    this.height = 20,
    this.strokeWidth = 4.2,
    this.amplitude = 3.2,
    this.wavelength = 26.0,
    this.showDivider = true,
  });

  /// Fraction between 0.0 and 1.0, or null for indeterminate wavy sweep.
  final double? value;
  final Color? color;
  final Color? trackColor;
  final double height;
  final double strokeWidth;
  final double amplitude;
  final double wavelength;
  final bool showDivider;

  @override
  State<ExpressiveWavyLinearProgressBar> createState() =>
      _ExpressiveWavyLinearProgressBarState();
}

class _ExpressiveWavyLinearProgressBarState
    extends State<ExpressiveWavyLinearProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.of(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = widget.color ?? scheme.primary;
    final track = trackColorOrDefault(widget.trackColor, scheme);

    if (widget.value == null) {
      return RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _WavyLinearPainter(
                progress: null,
                phase: _controller.value * 2 * math.pi,
                sweep: _controller.value,
                color: active,
                trackColor: track,
                strokeWidth: widget.strokeWidth,
                amplitude: widget.amplitude,
                wavelength: widget.wavelength,
                showDivider: false,
              ),
            ),
          ),
        ),
      );
    }

    final clamped = widget.value!.clamp(0.0, 1.0);
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 260),
    );

    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: clamped),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, animatedValue, _) => AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _WavyLinearPainter(
                progress: animatedValue,
                phase: _controller.value * 2 * math.pi,
                sweep: 0,
                color: active,
                trackColor: track,
                strokeWidth: widget.strokeWidth,
                amplitude: widget.amplitude,
                wavelength: widget.wavelength,
                showDivider: widget.showDivider,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color trackColorOrDefault(Color? custom, ColorScheme scheme) =>
      custom ?? scheme.surfaceContainerHighest;
}

class _WavyLinearPainter extends CustomPainter {
  _WavyLinearPainter({
    required this.progress,
    required this.phase,
    required this.sweep,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.amplitude,
    required this.wavelength,
    required this.showDivider,
  });

  final double? progress;
  final double phase;
  final double sweep;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final double amplitude;
  final double wavelength;
  final bool showDivider;

  void _drawWave(Canvas canvas, double startX, double endX, double cy, Paint paint) {
    if (endX - startX <= 1.0) return;
    final path = Path();
    const step = 1.5;
    var first = true;
    for (var x = startX; x <= endX; x += step) {
      final y = cy + amplitude * math.sin((2 * math.pi * x / wavelength) - phase);
      if (first) {
        path.moveTo(x, y);
        first = false;
      } else {
        path.lineTo(x, y);
      }
    }
    final endY = cy + amplitude * math.sin((2 * math.pi * endX / wavelength) - phase);
    path.lineTo(endX, endY);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final cy = size.height / 2;
    final pad = strokeWidth / 2 + 1.0;
    final usable = math.max(0.0, size.width - pad * 2);

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    if (progress == null) {
      // Indeterminate gliding wavy pill.
      final t = Curves.easeInOutCubic.transform(sweep);
      final pillFrac = 0.34 + 0.14 * math.sin(t * math.pi);
      final rawStart = t * (1.0 + pillFrac) - pillFrac;
      final startX = pad + rawStart.clamp(0.0, 1.0) * usable;
      final endX = pad + (rawStart + pillFrac).clamp(0.0, 1.0) * usable;
      const gap = 8.0;

      if (startX - gap > pad + 2) {
        canvas.drawLine(Offset(pad, cy), Offset(startX - gap, cy), trackPaint);
      }
      _drawWave(canvas, startX, endX, cy, activePaint);
      if (endX + gap < size.width - pad - 2) {
        canvas.drawLine(
          Offset(endX + gap, cy),
          Offset(size.width - pad, cy),
          trackPaint,
        );
      }
      return;
    }

    final p = progress!.clamp(0.0, 1.0);
    final gap = showDivider ? 14.0 : 8.0;
    final splitX = pad + usable * p;

    if (p <= 0.005) {
      canvas.drawLine(Offset(pad, cy), Offset(size.width - pad, cy), trackPaint);
      canvas.drawCircle(Offset(size.width - pad, cy), strokeWidth * 0.45, dotPaint);
      return;
    }

    if (p >= 0.995) {
      _drawWave(canvas, pad, size.width - pad, cy, activePaint);
      return;
    }

    final activeEnd = math.max(pad, splitX - gap / 2);
    final inactiveStart = math.min(size.width - pad, splitX + gap / 2);

    _drawWave(canvas, pad, activeEnd, cy, activePaint);

    if (showDivider) {
      final dividerPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      final divH = math.min(size.height, strokeWidth * 3.8);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(splitX, cy),
          width: 3.0,
          height: divH,
        ),
        const Radius.circular(999),
      );
      canvas.drawRRect(rect, dividerPaint);
    }

    if (inactiveStart < size.width - pad - 2) {
      canvas.drawLine(
        Offset(inactiveStart, cy),
        Offset(size.width - pad, cy),
        trackPaint,
      );
      canvas.drawCircle(
        Offset(size.width - pad, cy),
        strokeWidth * 0.45,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavyLinearPainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.sweep != sweep ||
      old.color != color ||
      old.trackColor != trackColor;
}

/// Material 3 Expressive wavy circular progress indicator — sinusoidal active
/// arc with rounded caps, clean angular gap, and smooth flat inactive track.
class ExpressiveWavyCircularProgress extends StatelessWidget {
  const ExpressiveWavyCircularProgress({
    super.key,
    required this.value,
    this.size = 84,
    this.strokeWidth = 5.5,
    this.amplitude = 2.4,
    this.waves = 12,
    this.color,
    this.trackColor,
    this.child,
  });

  /// Fraction between 0.0 and 1.0.
  final double value;
  final double size;
  final double strokeWidth;
  final double amplitude;
  final int waves;
  final Color? color;
  final Color? trackColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = color ?? scheme.primary;
    final track = trackColor ?? scheme.surfaceContainerHighest;
    final clamped = value.clamp(0.0, 1.0);
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 420),
    );

    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clamped),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, _) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _WavyCircularPainter(
                    progress: animatedValue,
                    phase: animatedValue * 2 * math.pi,
                    color: active,
                    trackColor: track,
                    strokeWidth: strokeWidth,
                    amplitude: amplitude,
                    waves: waves,
                  ),
                ),
              ),
            ),
            if (child != null) child!,
          ],
        ),
      ),
    );
  }
}

class _WavyCircularPainter extends CustomPainter {
  _WavyCircularPainter({
    required this.progress,
    required this.phase,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.amplitude,
    required this.waves,
  });

  final double progress;
  final double phase;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final double amplitude;
  final int waves;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius =
        math.min(size.width, size.height) / 2 - strokeWidth / 2 - amplitude - 1;
    if (baseRadius <= 0) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    const startAngle = -math.pi / 2;
    final p = progress.clamp(0.0, 1.0);

    if (p <= 0.004) {
      canvas.drawCircle(center, baseRadius, trackPaint);
      return;
    }

    final sweepAngle = 2 * math.pi * p;
    final gapAngle = p >= 0.992 ? 0.0 : (strokeWidth + 6.0) / baseRadius;

    // Draw flat inactive track arc when not full.
    final trackSweep = 2 * math.pi - sweepAngle - gapAngle * 2;
    if (trackSweep > 0.04) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: baseRadius),
        startAngle + sweepAngle + gapAngle,
        trackSweep,
        false,
        trackPaint,
      );
    }

    // Draw wavy active arc.
    final steps = math.max(24, (sweepAngle * baseRadius / 1.8).round());
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final theta = startAngle + sweepAngle * frac;
      // Smoothly taper amplitude at very tiny percentages.
      final ampScale = (p * 8.0).clamp(0.25, 1.0);
      final r = baseRadius +
          amplitude * ampScale * math.sin(waves * (theta - startAngle) - phase);
      final x = center.dx + r * math.cos(theta);
      final y = center.dy + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, activePaint);
  }

  @override
  bool shouldRepaint(_WavyCircularPainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.color != color ||
      old.trackColor != trackColor;
}
