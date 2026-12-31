import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

class DistroCard extends StatefulWidget {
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
  });

  final DistroProfile distro;
  final bool isActive;
  final Color brand;
  final String version;
  final bool enabled;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;

  @override
  State<DistroCard> createState() => _DistroCardState();
}

class _DistroCardState extends State<DistroCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(covariant DistroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && AppMotion.of(context)) {
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final motion = AppMotion.of(context);
    final id = widget.distro.id;
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: widget.isFirst ? outer : inner,
      bottom: widget.isLast ? outer : inner,
    );

    final bg = widget.isActive
        ? scheme.secondaryContainer
        : scheme.surfaceContainerLow;
    final titleColor =
        widget.isActive ? scheme.onSecondaryContainer : scheme.onSurface;
    final subtitleColor = widget.isActive
        ? scheme.onSecondaryContainer.withValues(alpha: 0.78)
        : scheme.onSurfaceVariant;

    return AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 200)),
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
          onTap: widget.enabled
              ? () {
                  if (motion) _anim.forward(from: 0);
                  widget.onTap();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _anim,
                  child: DistroLogo(
                    distroId: id,
                    size: 40,
                    highlighted: widget.isActive,
                  ),
                  builder: (context, child) {
                    final t = _anim.value;
                    if (!motion || t == 0 || t == 1) return child!;
                    final pop = Curves.easeOutBack.transform(
                      t < 0.45 ? t / 0.45 : (1 - t) / 0.55,
                    );
                    return Transform.scale(
                      scale: 1 + pop * 0.1,
                      child: child,
                    );
                  },
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.distro.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.version} · ${widget.distro.tagline}',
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
                AnimatedContainer(
                  duration: AppMotion.duration(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.isActive ? scheme.primary : Colors.transparent,
                    border: Border.all(
                      color: widget.isActive
                          ? scheme.primary
                          : scheme.outlineVariant,
                      width: 1.8,
                    ),
                  ),
                  child: AnimatedScale(
                    scale: widget.isActive ? 1.0 : 0.0,
                    duration: AppMotion.duration(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    curve: Curves.easeOutBack,
                    child: Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
