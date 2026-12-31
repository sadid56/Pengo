import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';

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

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              IconBadge(icon: icon, color: scheme.primary),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                    ),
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
