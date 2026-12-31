import 'package:pengo/design_system/design.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';
import 'package:pengo/features/workspace/widgets/desktop_preview.dart';

Future<DesktopEnvironment?> showDesktopEnvironmentPicker(
  BuildContext context, {
  required DistroProfile distro,
  required DesktopEnvironment current,
  required Future<List<String>> installed,
  LinuxController? controller,
  bool distroInstalled = false,
  Future<void> Function()? onRemoveDistro,
}) {
  return showModalBottomSheet<DesktopEnvironment>(
    sheetAnimationStyle: AppMotion.sheet(context),
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _DePickerSheet(
      distro: distro,
      initial: current,
      installed: installed,
      controller: controller,
      onRemoveDistro: distroInstalled ? onRemoveDistro : null,
    ),
  );
}

class _DePickerSheet extends StatefulWidget {
  const _DePickerSheet({
    required this.distro,
    required this.initial,
    required this.installed,
    this.controller,
    this.onRemoveDistro,
  });

  final DistroProfile distro;
  final DesktopEnvironment initial;
  final Future<List<String>> installed;
  final LinuxController? controller;
  final Future<void> Function()? onRemoveDistro;

  @override
  State<_DePickerSheet> createState() => _DePickerSheetState();
}

class _DePickerSheetState extends State<_DePickerSheet> {
  late DesktopEnvironment _selected = widget.initial;
  final _destination = GlobalKey();
  final _previews = {
    for (final desktop in DesktopEnvironment.values) desktop: GlobalKey()
  };
  Offset _origin = Offset.zero;

  void _select(DesktopEnvironment desktop) {
    if (_selected == desktop) return;
    HapticFeedback.selectionClick();
    final source =
        _previews[desktop]?.currentContext?.findRenderObject() as RenderBox?;
    final target =
        _destination.currentContext?.findRenderObject() as RenderBox?;
    _origin = source == null || target == null || !AppMotion.of(context)
        ? Offset.zero
        : source.localToGlobal(source.size.center(Offset.zero)) -
            target.localToGlobal(target.size.center(Offset.zero));
    setState(() => _selected = desktop);
  }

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
    final compact = MediaQuery.textScalerOf(context).scale(14) > 18 ||
        MediaQuery.sizeOf(context).height < 450;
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
              if (!compact) DistroLogo(distroId: distro.id, size: 44),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(compact ? 'Desktop' : 'Choose a desktop',
                      style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700, letterSpacing: -.5)),
                  if (!compact)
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
                builder: (context, snapshot) {
                  Widget buildList() => SingleChildScrollView(
                        child: Column(children: [
                          for (final entry in options.entries) ...[
                            if (entry.key != options.keys.first)
                              const SizedBox(height: 8),
                            Builder(builder: (context) {
                              final containerId =
                                  distro.containerIdFor(entry.key);
                              final job = widget.controller
                                  ?.downloadJobFor(containerId);
                              return _DesktopOption(
                                desktop: entry.key,
                                description: entry.value,
                                selected: _selected == entry.key,
                                installed: (entry.key == widget.initial &&
                                        widget.onRemoveDistro != null) ||
                                    (snapshot.data?.contains(containerId) ??
                                        false),
                                downloadProgress: job?.progress,
                                previewKey: _previews[entry.key]!,
                                onTap: () => _select(entry.key),
                              );
                            }),
                          ],
                        ]),
                      );
                  final ctrl = widget.controller;
                  if (ctrl == null) return buildList();
                  return ListenableBuilder(
                    listenable: ctrl.downloadChanges,
                    builder: (_, __) => buildList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              SizedBox(
                key: _destination,
                width: 44,
                height: 34,
                child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                  key: ValueKey(_selected),
                  tween: Tween(
                      begin: _origin == Offset.zero ? 1.0 : 0.0, end: 1.0),
                  duration: AppMotion.duration(
                      context, const Duration(milliseconds: 270)),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, child) => Transform.translate(
                      offset: _origin * (1 - t),
                      child: Transform.scale(
                          scale: 1 + .6 * (1 - t), child: child)),
                  child: DesktopPreview(desktop: _selected),
                )),
              ),
              const SizedBox(width: 8),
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
                  child: FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    shape: const StadiumBorder()),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, _selected);
                },
                child: Text('Use ${_selected.label}'),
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
      {required this.previewKey,
      required this.desktop,
      required this.description,
      required this.selected,
      required this.installed,
      this.downloadProgress,
      required this.onTap});

  final GlobalKey previewKey;
  final DesktopEnvironment desktop;
  final String description;
  final bool selected;
  final bool installed;
  final double? downloadProgress;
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
                ? Color.alphaBlend(scheme.primary.withValues(alpha: .12),
                    scheme.surfaceContainerHigh)
                : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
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
                    child: DesktopPreview(
                        key: widget.previewKey, desktop: widget.desktop),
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
                            if (widget.downloadProgress != null)
                              Text(
                                widget.downloadProgress! > 0
                                    ? 'Installing ${(widget.downloadProgress! * 100).round()}%'
                                    : 'Installing…',
                                style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600),
                              )
                            else if (widget.installed)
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
                  if (widget.downloadProgress != null)
                    widget.downloadProgress! > 0
                        ? ExpressiveWavyCircularProgress(
                            value: widget.downloadProgress!,
                            size: 28,
                            strokeWidth: 2.6,
                            amplitude: 1.0,
                            waves: 8,
                            color: scheme.primary,
                            child: Icon(
                              Icons.arrow_downward_rounded,
                              size: 13,
                              color: scheme.primary,
                            ),
                          )
                        : ExpressiveLoadingIndicator(
                            size: 22,
                            color: scheme.primary,
                          )
                  else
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
                        color:
                            selected ? scheme.primary : scheme.outlineVariant,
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
