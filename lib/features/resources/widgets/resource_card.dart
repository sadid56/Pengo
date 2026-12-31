import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/distro_profile.dart';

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
                IconBadge(icon: icon, color: scheme.primary),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final target = (percent ?? 0).clamp(0.0, 100.0).toDouble();
    return Column(
      children: [
        ExpressiveWavyCircularProgress(
          value: percent == null ? 0.0 : target / 100.0,
          size: 86,
          strokeWidth: 5.5,
          amplitude: 2.3,
          waves: 11,
          color: color,
          child: TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: AppMotion.duration(
                  context, const Duration(milliseconds: 360)),
              curve: Curves.easeOutCubic,
              builder: (context, number, _) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    percent == null
                        ? '—'
                        : number > 0 && number < 1
                            ? '<1%'
                            : '${number.round()}%',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ))),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (caption != null)
          Text(
            caption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
