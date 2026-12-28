import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';

class ThemeOptionTile extends StatefulWidget {
  const ThemeOptionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<ThemeOptionTile> createState() => _ThemeOptionTileState();
}

class _ThemeOptionTileState extends State<ThemeOptionTile>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didUpdateWidget(covariant ThemeOptionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected && AppMotion.of(context)) {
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
    final selected = widget.selected;

    return Expanded(
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        button: true,
        child: AnimatedScale(
          scale: motion && _pressed ? 0.94 : 1.0,
          duration: motion
              ? Duration(milliseconds: _pressed ? 90 : 180)
              : Duration.zero,
          curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
          child: AnimatedContainer(
            duration: AppMotion.duration(context, AppLayout.transition),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: .09)
                  : scheme.surface,
              border: Border.all(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 1.5),
              borderRadius: AppLayout.control,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: AppLayout.control,
                onHighlightChanged: (v) {
                  if (_pressed != v) setState(() => _pressed = v);
                },
                onTap: () {
                  if (motion) _anim.forward(from: 0);
                  widget.onTap();
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  child: Column(children: [
                    AnimatedBuilder(
                      animation: _anim,
                      child: Icon(
                        widget.icon,
                        size: 22,
                        color:
                            selected ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      builder: (context, child) {
                        final t = _anim.value;
                        if (!motion || t == 0 || t == 1) return child!;
                        final pulse = math.sin(t * math.pi);
                        if (widget.label == 'Light') {
                          return Transform.rotate(
                            angle: Curves.easeOutCubic.transform(t) * math.pi,
                            child: Transform.scale(
                              scale: 1 + pulse * 0.16,
                              child: child,
                            ),
                          );
                        }
                        if (widget.label == 'Dark') {
                          return Transform.rotate(
                            angle: math.sin(t * math.pi * 2) * 0.22 * (1 - t),
                            child: Transform.scale(
                              scale: 1 + pulse * 0.14,
                              child: child,
                            ),
                          );
                        }
                        return Transform.rotate(
                          angle: Curves.easeOutBack.transform(t) * math.pi,
                          child: child,
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
