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
  });

  final DistroProfile distro;
  final bool isActive;
  final Color brand;
  final String version;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<DistroCard> createState() => _DistroCardState();
}

class _DistroCardState extends State<DistroCard>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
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
    final scheme = Theme.of(context).colorScheme;
    final motion = AppMotion.of(context);
    final id = widget.distro.id;

    return AnimatedScale(
      scale: motion && _pressed ? 0.955 : 1.0,
      duration:
          motion ? Duration(milliseconds: _pressed ? 90 : 180) : Duration.zero,
      curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
      child: AnimatedContainer(
        duration:
            AppMotion.duration(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: widget.isActive
              ? widget.brand.withValues(alpha: 0.12)
              : scheme.surfaceContainerLow,
          borderRadius: AppLayout.tile,
        ),
        child: InkWell(
          borderRadius: AppLayout.tile,
          onHighlightChanged: (v) {
            if (widget.enabled && _pressed != v) setState(() => _pressed = v);
          },
          onTap: widget.enabled
              ? () {
                  if (motion) _anim.forward(from: 0);
                  widget.onTap();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _anim,
                  child: DistroLogo(
                    distroId: id,
                    size: 38,
                    highlighted: widget.isActive,
                  ),
                  builder: (context, child) {
                    final t = _anim.value;
                    if (!motion || t == 0 || t == 1) return child!;
                    final pop = Curves.easeOutBack.transform(
                      t < 0.45 ? t / 0.45 : (1 - t) / 0.55,
                    );
                    return Transform.scale(
                      scale: 1 + pop * 0.14,
                      child: child,
                    );
                  },
                ),
                const SizedBox(width: AppLayout.gridGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.distro.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: widget.isActive
                                  ? scheme.brandInk(widget.brand)
                                  : scheme.onSurface,
                            ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.version,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                AnimatedScale(
                  scale: widget.isActive ? 1.0 : 0.0,
                  duration: AppMotion.duration(
                      context, const Duration(milliseconds: 220)),
                  curve: Curves.easeOutBack,
                  child: widget.isActive
                      ? Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: scheme.brandInk(widget.brand),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
