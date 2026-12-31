import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';

class OverviewSection extends StatelessWidget {
  const OverviewSection({super.key, required this.stats});

  final SystemStats stats;

  @override
  Widget build(BuildContext context) {
    final device = stats.device;
    final storage = stats.storage;
    final colors = Theme.of(context).colorScheme;
    final cards = [
      _StatTile(
        'Free storage',
        device.storageTotalGb > 0
            ? formatMemoryMb(device.storageFreeGb * 1024)
            : 'Unavailable',
        Icons.storage_rounded,
        colors.primary,
      ),
      _StatTile(
        'App storage',
        formatSpace(storage.appMb, storage.measuring),
        Icons.folder_rounded,
        colors.tertiary,
      ),
      _StatTile(
        'Available RAM',
        device.ramTotalMb > 0
            ? formatMemoryMb(
                (device.ramTotalMb - device.ramUsedMb)
                    .clamp(0, device.ramTotalMb)
                    .toDouble(),
              )
            : 'Unavailable',
        Icons.memory_rounded,
        colors.success,
      ),
      _StatTile(
        'Installed desktops',
        '${storage.installed.length}',
        Icons.desktop_windows_rounded,
        colors.warning,
      ),
    ];
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 720 * scale
          ? 4
          : width >= 280 * scale
              ? 2
              : 1;
      final tileWidth = (width - (columns - 1) * AppLayout.gridGap) / columns;
      return Wrap(
        spacing: AppLayout.gridGap,
        runSpacing: AppLayout.gridGap,
        children: [
          for (final card in cards) SizedBox(width: tileWidth, child: card),
        ],
      );
    });
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value, this.icon, this.color);

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: AppLayout.tile,
        color: Color.alphaBlend(
          color.withValues(alpha: .09),
          scheme.surfaceContainerLow,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppLayout.gridGap),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
