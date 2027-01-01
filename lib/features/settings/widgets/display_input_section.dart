import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/settings/widgets/performance_picker_sheet.dart';
import 'package:pengo/features/settings/widgets/settings_switch_row.dart';
import 'package:pengo/design_system/sections.dart';

class DisplayInputSection extends StatelessWidget {
  const DisplayInputSection({super.key, required this.controller});

  final LinuxController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.displayConfig;
    final scheme = Theme.of(context).colorScheme;

    return SectionCard(
      children: [
        SettingsSwitchRow(
          icon: Icons.display_settings_rounded,
          iconColor: scheme.primary,
          title: 'Reduce resolution',
          subtitle: controller.snapshot.lowMemoryDevice
              ? 'Recommended on this phone to reduce memory use'
              : 'Render fewer pixels for smoother motion',
          value: config.reduceResolution,
          onChanged: (value) {
            HapticFeedback.selectionClick();
            controller.updateDisplayConfig(
              config.copyWith(reduceResolution: value),
            );
          },
        ),
        const SectionDivider(),
        AppActionRow(
          icon: Icons.speed_rounded,
          iconColor: scheme.secondary,
          title: 'Desktop performance',
          subtitle: '${config.profile.label} · Restart desktop for full effect',
          trailing: const Icon(Icons.expand_more_rounded),
          onTap: () async {
            final choice = await showPerformanceProfilePicker(
              context,
              current: config.profile,
            );
            if (!context.mounted ||
                choice == null ||
                choice == config.profile) {
              return;
            }
            await controller
                .updateDisplayConfig(controller.displayConfig.copyWith(
              profile: choice,
              reduceResolution: switch (choice) {
                PerformanceProfile.auto =>
                  controller.snapshot.lowMemoryDevice ||
                      !controller.snapshot.adrenoGpu,
                PerformanceProfile.performance => false,
                _ => true,
              },
            ));
          },
        ),
        const SectionDivider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    IconBadge(
                      icon: Icons.aspect_ratio_rounded,
                      color: scheme.secondary,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        'Display scale',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: AnimatedSwitcher(
                      duration: AppMotion.duration(
                        context,
                        const Duration(milliseconds: 140),
                      ),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale:
                            Tween<double>(begin: 0.9, end: 1.0).animate(anim),
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Text(
                        '${config.scalePercent}% · GDK ${config.gdkScale}x',
                        key: ValueKey(config.scalePercent),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 8),
                ),
                child: Slider(
                  value: config.scalePercent.toDouble().clamp(100.0, 300.0),
                  min: 100,
                  max: 300,
                  divisions: 8,
                  label: '${config.scalePercent}%',
                  onChanged: (value) {
                    controller.updateDisplayConfig(
                      config.copyWith(scalePercent: value.round()),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SectionDivider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(
                    icon: Icons.touch_app_rounded,
                    color: scheme.tertiary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(
                    'Input mode',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  )),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<TouchInputMode>(
                  showSelectedIcon: false,
                  direction: MediaQuery.textScalerOf(context).scale(14) > 18
                      ? Axis.vertical
                      : Axis.horizontal,
                  segments: TouchInputMode.values
                      .map(
                        (mode) => ButtonSegment(
                          value: mode,
                          icon: Icon(
                            mode == TouchInputMode.directTouch
                                ? Icons.touch_app_rounded
                                : Icons.mouse_rounded,
                            size: 16,
                          ),
                          label: Text(mode == TouchInputMode.directTouch
                              ? 'Touch'
                              : 'Trackpad'),
                        ),
                      )
                      .toList(),
                  selected: {config.touchMode},
                  onSelectionChanged: (selection) {
                    HapticFeedback.selectionClick();
                    controller.updateDisplayConfig(
                      config.copyWith(touchMode: selection.first),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
