import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';

class DeviceCard extends StatelessWidget {
  const DeviceCard({super.key, required this.stats, this.history = const []});
  final List<DeviceStats> history;

  final SystemStats stats;

  @override
  Widget build(BuildContext context) {
    final device = stats.device;
    final scheme = Theme.of(context).colorScheme;
    return ResourceCard(
      icon: Icons.smartphone_rounded,
      title: 'Device',
      subtitle:
          '${formatMemoryMb(device.ramTotalMb)} RAM · ${formatMemoryMb(device.storageTotalGb * 1024)} storage',
      child: Column(children: [
        Row(
          children: [
            Expanded(
              child: ResourceGauge(
                label: switch (device.cpuSource) {
                  'app' => 'App CPU',
                  'estimate' => 'CPU (est.)',
                  _ => 'CPU',
                },
                percent: device.cpuPercent,
                caption: '${device.cores} cores',
                color: scheme.primary,
              ),
            ),
            Expanded(
              child: ResourceGauge(
                label: 'RAM',
                percent: device.ramPercent,
                color: scheme.success,
                caption: formatMemoryMb(device.ramUsedMb),
              ),
            ),
          ],
        ),
        if (history.length >= 2) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Last ${history.length} readings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ChartLegendDot(label: 'CPU', color: scheme.primary),
                    const SizedBox(width: 10),
                    _ChartLegendDot(label: 'RAM', color: scheme.success),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 60,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final tick in const ['100%', '50%', '0%'])
                            Text(
                              tick,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontSize: 9.5,
                                    height: 1.0,
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.72),
                                  ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            size: const Size(double.infinity, 60),
                            painter: _UsagePlot(
                              history,
                              scheme.primary,
                              scheme.success,
                              scheme.outlineVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ]),
    );
  }
}

class _ChartLegendDot extends StatelessWidget {
  const _ChartLegendDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

class _UsagePlot extends CustomPainter {
  _UsagePlot(this.samples, this.cpu, this.ram, this.grid);
  final List<DeviceStats> samples;
  final Color cpu, ram, grid;

  @override
  void paint(Canvas canvas, Size size) {
    const padV = 6.0;
    const padR = 5.0;
    final chartW = (size.width - padR).clamp(1.0, double.infinity);
    final chartH = (size.height - padV * 2).clamp(1.0, double.infinity);

    // Subtle dashed horizontal grid lines at 100%, 50%, 0%.
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = padV + chartH * frac;
      const dash = 4.0;
      const gap = 4.0;
      var x = 0.0;
      while (x < chartW) {
        final end = (x + dash).clamp(0.0, chartW);
        canvas.drawLine(Offset(x, y), Offset(end, y), gridPaint);
        x += dash + gap;
      }
    }

    void drawSeries(Color color, double? Function(DeviceStats) read) {
      final points = <Offset>[];
      for (final (i, sample) in samples.indexed) {
        final v = read(sample);
        if (v == null) continue;
        final x = chartW * i / (samples.length - 1);
        final y = padV + chartH * (1 - v.clamp(0.0, 100.0) / 100.0);
        points.add(Offset(x, y));
      }
      if (points.length < 2) return;

      final linePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      // Soft gradient area fill beneath the smooth curve.
      final fillPath = Path.from(linePath)
        ..lineTo(points.last.dx, padV + chartH)
        ..lineTo(points.first.dx, padV + chartH)
        ..close();
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, padV, chartW, chartH));
      canvas.drawPath(fillPath, fillPaint);

      // Smooth stroke.
      final strokePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, strokePaint);

      // Live indicator dot on the latest reading.
      final last = points.last;
      canvas.drawCircle(
        last,
        5.5,
        Paint()..color = color.withValues(alpha: 0.22),
      );
      canvas.drawCircle(last, 3.0, Paint()..color = color);
    }

    drawSeries(ram, (s) => s.ramTotalMb > 0 ? s.ramPercent : null);
    drawSeries(cpu, (s) => s.cpuPercent);
  }

  @override
  bool shouldRepaint(_UsagePlot old) =>
      old.samples != samples ||
      old.cpu != cpu ||
      old.ram != ram ||
      old.grid != grid;
}

class ContainerCard extends StatelessWidget {
  const ContainerCard({super.key, required this.stats});

  final SystemStats stats;

  double? _share(double? used, double total) =>
      used == null || total <= 0 ? null : used * 100 / total;

  @override
  Widget build(BuildContext context) {
    final linux = stats.linux;
    final device = stats.device;
    final scheme = Theme.of(context).colorScheme;
    final name = linux.containerId == null
        ? 'Running'
        : '${desktopDisplayName(linux.containerId!)} · Running';
    return ResourceCard(
      icon: Icons.view_in_ar_rounded,
      title: 'Container',
      subtitle: linux.running ? name : 'No desktop running',
      child: linux.running
          ? Row(
              children: [
                Expanded(
                  child: ResourceGauge(
                    label: 'RAM',
                    percent: _share(linux.ramMb, device.ramTotalMb),
                    color: scheme.success,
                    caption: formatSpace(linux.ramMb, false),
                  ),
                ),
                Expanded(
                  child: ResourceGauge(
                    label: 'Storage',
                    percent:
                        _share(linux.storageMb, device.storageTotalGb * 1024),
                    color: scheme.tertiary,
                    caption: formatSpace(linux.storageMb, linux.measuring),
                  ),
                ),
              ],
            )
          : null,
    );
  }
}

class ResourceErrorCard extends StatelessWidget {
  const ResourceErrorCard({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: AppLayout.gridGap),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
