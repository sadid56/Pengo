import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/design_system/design.dart';

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class SectionDivider extends StatelessWidget {
  const SectionDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 62,
      endIndent: 14,
      color:
          Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.25),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = Color.lerp(color, scheme.onSurface,
        scheme.brightness == Brightness.dark ? .36 : .19)!;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: tint),
    );
  }
}

class AppActionRow extends StatefulWidget {
  const AppActionRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.titleColor,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Color? titleColor;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  State<AppActionRow> createState() => _AppActionRowState();
}

class _AppActionRowState extends State<AppActionRow>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = AppMotion.of(context);
    final enabled = widget.onTap != null;

    return AnimatedScale(
      scale: motion && _pressed ? 0.985 : 1.0,
      duration:
          motion ? Duration(milliseconds: _pressed ? 90 : 180) : Duration.zero,
      curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
      child: InkWell(
        onHighlightChanged: (v) {
          if (enabled && _pressed != v) setState(() => _pressed = v);
        },
        onTap: enabled
            ? () {
                if (motion) _pop.forward(from: 0);
                widget.onTap!();
              }
            : null,
        child: Padding(
          padding: AppLayout.row,
          child: Row(
            children: [
              AnimatedBuilder(
                animation: _pop,
                child: IconBadge(icon: widget.icon, color: widget.iconColor),
                builder: (context, child) {
                  final t = _pop.value;
                  if (!motion || t == 0 || t == 1) return child!;
                  return Transform.scale(
                    scale: 1 + math.sin(t * math.pi) * 0.14,
                    child: child,
                  );
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: widget.titleColor,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppLayout.gridGap),
              widget.trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatefulWidget {
  const StatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  bool get _isLive {
    final l = label.toLowerCase();
    return l == 'running' ||
        l == 'installing' ||
        l == 'starting' ||
        l == 'stopping';
  }

  @override
  State<StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<StatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse(initial: true);
  }

  @override
  void didUpdateWidget(covariant StatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label) _syncPulse();
  }

  void _syncPulse({bool initial = false}) {
    if (widget._isLive && AppMotion.of(context)) {
      if (!initial) _pulse.forward(from: 0);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.of(context);
    return AnimatedContainer(
      duration: AppMotion.duration(context, AppLayout.transition),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) {
              final active = widget._isLive && motion && _pulse.isAnimating;
              final wave = active ? math.sin(_pulse.value * math.pi) : 0.0;
              return Opacity(
                opacity: active ? (0.55 + (1 - wave) * 0.45) : 1.0,
                child: Transform.scale(
                  scale: 1.0 + wave * 0.35,
                  child: child,
                ),
              );
            },
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: AnimatedSwitcher(
              duration: AppMotion.duration(context, AppLayout.transition),
              child: Text(
                widget.label,
                key: ValueKey(widget.label),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: widget.color,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
