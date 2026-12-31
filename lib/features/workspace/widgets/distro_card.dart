import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

class DistroCard extends StatelessWidget {
  const DistroCard({
    super.key,
    required this.distro,
    required this.isActive,
    required this.brand,
    required this.version,
    required this.enabled,
    required this.onTap,
    this.isFirst = false,
    this.isLast = false,
    this.downloadProgress,
    this.activeDownloadCount = 0,
  });

  final DistroProfile distro;
  final bool isActive;
  final Color brand;
  final String version;
  final bool enabled;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;
  final double? downloadProgress;
  final int activeDownloadCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    final isDark = theme.brightness == Brightness.dark;
    final bg = isActive
        ? Color.alphaBlend(
            scheme.primary.withValues(alpha: isDark ? 0.11 : 0.08),
            scheme.surfaceContainerLow,
          )
        : scheme.surfaceContainerLow;
    final titleColor = isActive ? scheme.primary : scheme.onSurface;
    final subtitleColor = scheme.onSurfaceVariant;

    return AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 180)),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                DistroLogo(
                  distroId: distro.id,
                  size: 40,
                  highlighted: isActive,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        distro.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$version · ${distro.tagline}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (downloadProgress != null)
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      downloadProgress! > 0
                          ? ExpressiveWavyCircularProgress(
                              value: downloadProgress!,
                              size: 28,
                              strokeWidth: 2.6,
                              amplitude: 1.0,
                              waves: 8,
                              color: scheme.primary,
                              child: Icon(
                                Icons.arrow_downward_rounded,
                                size: 13,
                                color: scheme.primary,
                              ),
                            )
                          : ExpressiveLoadingIndicator(
                              size: 22,
                              color: scheme.primary,
                            ),
                      if (activeDownloadCount > 1)
                        Positioned(
                          right: -5,
                          top: -5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: bg, width: 1.5),
                            ),
                            child: Text(
                              '$activeDownloadCount',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  )
                else
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isActive ? scheme.primary : Colors.transparent,
                      border: Border.all(
                        color:
                            isActive ? scheme.primary : scheme.outlineVariant,
                        width: 1.8,
                      ),
                    ),
                    child: isActive
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: scheme.onPrimary,
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
