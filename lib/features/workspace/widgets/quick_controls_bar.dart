import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/state/linux_controller.dart';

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

class _ControlTile extends StatelessWidget {
  const _ControlTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const radius = AppLayout.tile;

    final compact = MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Flex(
            direction: compact ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: [
              IconBadge(icon: icon, color: scheme.primary),
              SizedBox(width: 11, height: compact ? 6 : 0),
              Flexible(
                fit: compact ? FlexFit.loose : FlexFit.tight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: compact
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 1),
                    AnimatedSwitcher(
                        duration:
                            AppMotion.duration(context, AppLayout.transition),
                        switchInCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween(
                                        begin: const Offset(0, .2),
                                        end: Offset.zero)
                                    .animate(animation),
                                child: child,
                              ),
                            ),
                        child: Text(
                          value,
                          key: ValueKey(value),
                          textAlign:
                              compact ? TextAlign.center : TextAlign.start,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                        )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
