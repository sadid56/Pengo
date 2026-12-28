import 'package:linux_mobile/design_system/design.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';
import 'package:linux_mobile/features/workspace/widgets/desktop_preview.dart';

Future<DesktopEnvironment?> showDesktopEnvironmentPicker(
  BuildContext context, {
  required DistroProfile distro,
  required DesktopEnvironment current,
  required Future<List<String>> installed,
  bool distroInstalled = false,
  Future<void> Function()? onRemoveDistro,
}) {
  return showModalBottomSheet<DesktopEnvironment>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (context) => _DePickerSheet(
      distro: distro,
      initial: current,
      installed: installed,
      onRemoveDistro: distroInstalled ? onRemoveDistro : null,
    ),
  );
}

class _DePickerSheet extends StatefulWidget {
  const _DePickerSheet({
    required this.distro,
    required this.initial,
    required this.installed,
    this.onRemoveDistro,
  });

  final DistroProfile distro;
  final DesktopEnvironment initial;
  final Future<List<String>> installed;
  final Future<void> Function()? onRemoveDistro;

  @override
  State<_DePickerSheet> createState() => _DePickerSheetState();
}

class _DePickerSheetState extends State<_DePickerSheet> {
  late DesktopEnvironment _selected = widget.initial;

  Future<void> _confirmRemoval() async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Remove ${widget.distro.name} · ${widget.initial.label}?'),
        content:
            const Text('All apps and files in this desktop will be deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    Navigator.pop(context);
    await widget.onRemoveDistro!();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distro = widget.distro;
    const descriptions = {
      DesktopEnvironment.openbox: 'Touch launcher and dock',
      DesktopEnvironment.xfce4: 'Classic desktop with a taskbar',
      DesktopEnvironment.lxqt: 'Lightweight Qt desktop',
      DesktopEnvironment.plasmaMobile: 'Customizable desktop and widgets',
      DesktopEnvironment.phosh: 'Phone layout with touch gestures',
    };
    final options = {
      for (final de in distro.supportedDesktops)
        de: descriptions[de] ?? de.label,
    };

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              DistroLogo(distroId: distro.id, size: 44),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Choose a desktop',
                      style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700, letterSpacing: -.5)),
                  Text('${distro.name} · ${distro.versionLabel}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              )),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
            const SizedBox(height: 18),
            Flexible(
              child: FutureBuilder<List<String>>(
                future: widget.installed,
                builder: (context, snapshot) => SingleChildScrollView(
                  child: Column(children: [
                    for (final entry in options.entries) ...[
                      if (entry.key != options.keys.first)
                        const SizedBox(height: 8),
                      _DesktopOption(
                        desktop: entry.key,
                        description: entry.value,
                        selected: _selected == entry.key,
                        installed: (entry.key == widget.initial &&
                                widget.onRemoveDistro != null) ||
                            (snapshot.data?.contains(
                                    distro.containerIdFor(entry.key)) ??
                                false),
                        onTap: () {
                          if (_selected == entry.key) return;
                          HapticFeedback.selectionClick();
                          setState(() => _selected = entry.key);
                        },
                      ),
                    ],
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              if (_selected == widget.initial &&
                  widget.onRemoveDistro != null) ...[
                IconButton.outlined(
                  tooltip: 'Remove ${widget.initial.label}',
                  onPressed: _confirmRemoval,
                  icon: const Icon(Icons.delete_outline_rounded),
                  style:
                      IconButton.styleFrom(minimumSize: const Size.square(50)),
                ),
                const SizedBox(width: AppLayout.gridGap),
              ],
              Expanded(
                  child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder()),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, _selected);
                },
                icon: const Icon(Icons.check_rounded, size: 20),
                label: Text('Use ${_selected.label}'),
              )),
            ]),
          ],
        ),
      ),
    );
  }
}

class _DesktopOption extends StatefulWidget {
  const _DesktopOption(
      {required this.desktop,
      required this.description,
      required this.selected,
      required this.installed,
      required this.onTap});

  final DesktopEnvironment desktop;
  final String description;
  final bool selected;
  final bool installed;
  final VoidCallback onTap;

  @override
  State<_DesktopOption> createState() => _DesktopOptionState();
}

class _DesktopOptionState extends State<_DesktopOption> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = AppLayout.tile;
    final motion = AppMotion.of(context);
    final selected = widget.selected;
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
                ? Color.alphaBlend(scheme.primary.withValues(alpha: .09),
                    scheme.surfaceContainerLow)
                : scheme.surfaceContainerLow,
            borderRadius: radius,
            border: Border.all(
                width: 1.5,
                color: selected ? scheme.primary : Colors.transparent),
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
                child: Row(children: [
                  AnimatedScale(
                    scale: selected && motion ? 1.04 : 1.0,
                    duration: AppMotion.duration(
                        context, const Duration(milliseconds: 220)),
                    curve: Curves.easeOutBack,
                    child: DesktopPreview(desktop: widget.desktop),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                          spacing: 7,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(widget.desktop.label,
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            if (widget.installed)
                              Text('Installed',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600)),
                          ]),
                      const SizedBox(height: 3),
                      Text(widget.description,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  )),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: AppMotion.duration(
                        context, const Duration(milliseconds: 200)),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: anim,
                        curve: Curves.easeOutBack,
                      ),
                      child: child,
                    ),
                    child: Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      key: ValueKey(selected),
                      size: 22,
                      color: selected ? scheme.primary : scheme.outlineVariant,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
