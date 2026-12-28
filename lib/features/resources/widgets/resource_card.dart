import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';

String formatMemoryMb(double mb) {
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
  return '${mb.toStringAsFixed(0)} MB';
}

String formatSpace(double? mb, bool pending) => mb != null
    ? formatMemoryMb(mb)
    : pending
        ? 'Measuring…'
        : 'Unavailable';

String desktopDisplayName(String id) {
  final profile = DistroProfile.byId(id);
  for (final de in DesktopEnvironment.values) {
    if (profile.containerIdFor(de) == id) {
      return '${profile.name} · ${de.label}';
    }
  }
  return profile.id == id ? profile.name : id;
}

class ResourceCard extends StatelessWidget {
  const ResourceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: scheme.onPrimaryContainer, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (child != null) ...[const SizedBox(height: 16), child!],
          ],
        ),
      ),
    );
  }
}

class ResourceGauge extends StatelessWidget {
  const ResourceGauge({
    super.key,
    required this.label,
    required this.percent,
    required this.color,
    this.caption,
  });

  final String label;
  final double? percent;
  final Color color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final target = (percent ?? 0).clamp(0.0, 100.0).toDouble();
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 350),
    );

    return Column(
      children: [
        SizedBox(
          width: 72,
          height: 72,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: target),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: value / 100,
                    strokeWidth: 7,
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: color,
                  ),
                ),
                Text(
                  percent == null
                      ? '—'
                      : target > 0 && target < 1
                          ? '<1%'
                          : '${value.round()}%',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
        ),
        if (caption != null)
          Text(
            caption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
      ],
    );
  }
}
