import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';

Future<PerformanceProfile?> showPerformanceProfilePicker(
  BuildContext context, {
  required PerformanceProfile current,
}) {
  return showModalBottomSheet<PerformanceProfile>(
    sheetAnimationStyle: AppMotion.sheet(context),
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _PerformancePickerSheet(initial: current),
  );
}

class _PerformancePickerSheet extends StatefulWidget {
  const _PerformancePickerSheet({required this.initial});

  final PerformanceProfile initial;

  @override
  State<_PerformancePickerSheet> createState() =>
      _PerformancePickerSheetState();
}

class _PerformancePickerSheetState extends State<_PerformancePickerSheet> {
  late PerformanceProfile _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.speed_rounded,
                          color: scheme.secondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Desktop performance',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.5,
                                ),
                              ),
                              Text(
                                'Restart desktop for full effect',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    for (final profile in PerformanceProfile.values) ...[
                      if (profile != PerformanceProfile.values.first)
                        const SizedBox(height: 8),
                      _PerformanceOption(
                        profile: profile,
                        selected: _selected == profile,
                        onTap: () {
                          if (_selected == profile) return;
                          HapticFeedback.selectionClick();
                          setState(() => _selected = profile);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, _selected);
                },
                icon: const Icon(Icons.check_rounded, size: 20),
                label: Text('Use ${_selected.label}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PerformanceOption extends StatefulWidget {
  const _PerformanceOption({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final PerformanceProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PerformanceOption> createState() => _PerformanceOptionState();
}

class _PerformanceOptionState extends State<_PerformanceOption> {
  bool _pressed = false;

  IconData _iconFor(PerformanceProfile profile) => switch (profile) {
        PerformanceProfile.auto => Icons.auto_awesome_rounded,
        PerformanceProfile.lite => Icons.eco_rounded,
        PerformanceProfile.balanced => Icons.tune_rounded,
        PerformanceProfile.performance => Icons.bolt_rounded,
      };

  Color _colorFor(PerformanceProfile profile, ColorScheme scheme) =>
      switch (profile) {
        PerformanceProfile.auto => scheme.primary,
        PerformanceProfile.lite => scheme.success,
        PerformanceProfile.balanced => scheme.secondary,
        PerformanceProfile.performance => scheme.warning,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = AppLayout.tile;
    final motion = AppMotion.of(context);
    final selected = widget.selected;
    final color = _colorFor(widget.profile, scheme);

    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: AnimatedScale(
        scale: motion && _pressed ? 0.975 : 1.0,
        duration: motion
            ? Duration(milliseconds: _pressed ? 90 : 180)
            : Duration.zero,
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: AnimatedContainer(
          duration: AppMotion.duration(context, AppLayout.transition),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(
                    scheme.primary.withValues(alpha: .12),
                    scheme.surfaceContainerHigh,
                  )
                : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
            borderRadius: radius,
            border: Border.all(
              width: 1.5,
              color: selected ? scheme.primary : Colors.transparent,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: radius,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    IconBadge(
                      icon: _iconFor(widget.profile),
                      color: color,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                widget.profile.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (widget.profile ==
                                  PerformanceProfile.auto) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        scheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Recommended',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.profile.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: AppMotion.duration(
                        context,
                        const Duration(milliseconds: 160),
                      ),
                      child: selected
                          ? Icon(
                              Icons.check_circle_rounded,
                              key: const ValueKey('selected'),
                              color: scheme.primary,
                              size: 22,
                            )
                          : Icon(
                              Icons.radio_button_unchecked_rounded,
                              key: const ValueKey('unselected'),
                              color: scheme.outlineVariant,
                              size: 22,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
