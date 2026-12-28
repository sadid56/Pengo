import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';

enum _ControlAnimKind { touch, scale, audio, window }

class QuickControlsBar extends StatelessWidget {
  const QuickControlsBar({super.key, required this.controller});

  final LinuxController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.displayConfig;
    final isDirect = config.touchMode == TouchInputMode.directTouch;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _ControlTile(
                icon: isDirect ? Icons.touch_app_rounded : Icons.mouse_rounded,
                title: 'Input',
                value: isDirect ? 'Direct Touch' : 'Trackpad',
                active: isDirect,
                animKind: _ControlAnimKind.touch,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(
                      touchMode: isDirect
                          ? TouchInputMode.trackpad
                          : TouchInputMode.directTouch,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ControlTile(
                icon: Icons.aspect_ratio_rounded,
                title: 'Scale',
                value: '${config.scalePercent}%',
                active: config.scalePercent == 100,
                animKind: _ControlAnimKind.scale,
                onTap: () {
                  HapticFeedback.selectionClick();
                  final next = switch (config.scalePercent) {
                    100 => 200,
                    200 => 300,
                    _ => 100,
                  };
                  controller.updateDisplayConfig(
                    config.copyWith(scalePercent: next),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ControlTile(
                icon: config.audioEnabled
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                title: 'Audio',
                value: config.audioEnabled ? 'On' : 'Muted',
                active: config.audioEnabled,
                animKind: _ControlAnimKind.audio,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(audioEnabled: !config.audioEnabled),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ControlTile(
                icon: Icons.display_settings_rounded,
                title: 'Resolution',
                value: config.reduceResolution ? 'Reduced' : 'Native',
                active: config.reduceResolution,
                animKind: _ControlAnimKind.window,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(reduceResolution: !config.reduceResolution),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ControlTile extends StatefulWidget {
  const _ControlTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.active,
    required this.animKind,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool active;
  final _ControlAnimKind animKind;
  final VoidCallback onTap;

  @override
  State<_ControlTile> createState() => _ControlTileState();
}

class _ControlTileState extends State<_ControlTile>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = AppMotion.of(context);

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
          color: widget.active
              ? scheme.primaryContainer.withValues(alpha: 0.72)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onHighlightChanged: (v) {
            if (_pressed != v) setState(() => _pressed = v);
          },
          onTap: () {
            if (motion) _anim.forward(from: 0);
            widget.onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: widget.active
                        ? scheme.primary.withValues(alpha: 0.16)
                        : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                  child: AnimatedBuilder(
                    animation: _anim,
                    child: Icon(
                      widget.icon,
                      size: 18,
                      color: widget.active
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                    builder: (context, child) {
                      final t = _anim.value;
                      if (!motion || t == 0 || t == 1) return child!;
                      final pulse = math.sin(t * math.pi);
                      return switch (widget.animKind) {
                        _ControlAnimKind.touch => Transform.translate(
                            offset: Offset(0, -pulse * 2.5),
                            child: Transform.scale(
                              scale: 1 + pulse * 0.2,
                              child: child,
                            ),
                          ),
                        _ControlAnimKind.scale => Transform.scale(
                            scale: 1 + pulse * 0.28,
                            child: child,
                          ),
                        _ControlAnimKind.audio => widget.active
                            ? Transform.scale(
                                scale: 1 +
                                    math.sin(t * math.pi * 2).abs() *
                                        0.2 *
                                        (1 - t * 0.3),
                                child: child,
                              )
                            : Transform.translate(
                                offset: Offset(
                                  math.sin(t * math.pi * 3) * 2.2 * (1 - t),
                                  0,
                                ),
                                child: child,
                              ),
                        _ControlAnimKind.window => Transform.rotate(
                            angle: pulse * 0.16,
                            child: Transform.scale(
                              scale: 1 + pulse * 0.22,
                              child: child,
                            ),
                          ),
                      };
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: widget.active
                                  ? scheme.onPrimaryContainer
                                      .withValues(alpha: 0.75)
                                  : scheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 1),
                      AnimatedSwitcher(
                        duration: AppMotion.duration(
                          context,
                          const Duration(milliseconds: 160),
                        ),
                        child: Text(
                          widget.value,
                          key: ValueKey(widget.value),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: widget.active
                                        ? scheme.onPrimaryContainer
                                        : scheme.onSurface,
                                  ),
                        ),
                      ),
                    ],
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
