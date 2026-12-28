import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/system_stats.dart';
import 'package:linux_mobile/features/resources/widgets/resource_card.dart';

class DeviceCard extends StatelessWidget {
  const DeviceCard({super.key, required this.stats});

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
      child: Row(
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
    );
  }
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
