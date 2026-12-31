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
          const SizedBox(height: 14),
          Text('Last ${history.length} readings',
              style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          RepaintBoundary(
              child: CustomPaint(
                  size: const Size(double.infinity, 62),
                  painter: _UsagePlot(history, scheme.primary, scheme.success,
                      scheme.outlineVariant))),
        ],
      ]),
    );
  }
}

class _UsagePlot extends CustomPainter {
  _UsagePlot(this.samples, this.cpu, this.ram, this.grid);
  final List<DeviceStats> samples;
  final Color cpu, ram, grid;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = grid;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    void series(Color color, double? Function(DeviceStats) read) {
      final path = Path();
      bool start = true;
      for (final (i, sample) in samples.indexed) {
        final v = read(sample);
        if (v == null) {
          start = true;
          continue;
        }
        final x = size.width * i / (samples.length - 1);
        final y = size.height * (1 - v.clamp(0, 100) / 100);
        if (start) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        start = false;
      }
      canvas.drawPath(path, paint..color = color);
    }

    series(cpu, (s) => s.cpuPercent);
    series(ram, (s) => s.ramTotalMb > 0 ? s.ramPercent : null);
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
