import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/design_system/sections.dart';

String gpuModeDescription(GpuMode mode) => switch (mode) {
      GpuMode.auto => 'Choose a graphics driver automatically',
      GpuMode.software => 'Render graphics using the CPU',
      GpuMode.turnip => 'Use Vulkan on supported Adreno GPUs',
    };

Future<GpuMode?> showGpuModePicker(
  BuildContext context, {
  required GpuMode current,
}) {
  HapticFeedback.selectionClick();
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<GpuMode>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: scheme.surface,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: AppLayout.sheet,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'GPU acceleration',
              style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose how graphics rendering is accelerated inside Linux.',
              style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            AppLayout.cardGap,
            SectionCard(
              children: [
                for (var i = 0; i < GpuMode.values.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final mode = GpuMode.values[i];
                      final selected = mode == current;
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.pop(sheetContext, mode);
                        },
                        child: AnimatedContainer(
                          duration: AppMotion.duration(
                              context, const Duration(milliseconds: 160)),
                          color: selected
                              ? scheme.primaryContainer.withValues(alpha: 0.45)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              IconBadge(
                                icon: Icons.memory_rounded,
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mode.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      gpuModeDescription(mode),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: selected
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  if (i < GpuMode.values.length - 1) const SectionDivider(),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
