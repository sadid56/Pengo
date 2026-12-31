import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/settings/widgets/performance_picker_sheet.dart';
import 'package:linux_mobile/features/workspace/install_setup_screen.dart';
import 'package:linux_mobile/features/workspace/widgets/de_picker_sheet.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_landscape.dart';

class DistroHeroCard extends StatelessWidget {
  const DistroHeroCard({
    super.key,
    required this.controller,
    required this.onOpenConsole,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profile = controller.activeProfile;
    final snapshot = controller.snapshot;
    final running = snapshot.sessionRunning;
    final installing = controller.isInstalling;
    final resumable = snapshot.installResumable && !snapshot.distroInstalled;
    final brand = DistroLogo.brandColorFor(profile.id);

    final (statusLabel, statusColor) = running
        ? ('Running', scheme.success)
        : installing
            ? ('Installing', scheme.brandInk(brand))
            : snapshot.distroInstalled
                ? ('Ready', scheme.primary)
                : resumable
                    ? ('Paused', scheme.tertiary)
                    : ('Not installed', scheme.onSurfaceVariant);

    return DistroBanner(
      distroId: profile.id,
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: AppMotion.duration(
                        context, const Duration(milliseconds: 220)),
                    child: DistroLogo(
                      key: ValueKey(profile.id),
                      distroId: profile.id,
                      size: 52,
                      highlighted: running,
                    ),
                  ),
                  const SizedBox(width: 14),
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
                              profile.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onSurface,
                                  ),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: AppLayout.card),
                              child: StatusPill(
                                  label: statusLabel, color: statusColor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FractionallySizedBox(
                            widthFactor: .68,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              running
                                  ? 'Desktop running'
                                  : resumable
                                      ? 'Resume setup to open your desktop.'
                                      : snapshot.distroInstalled
                                          ? profile.tagline
                                          : 'Install and open ${controller.displayConfig.desktopEnvironment.label}. Wi-Fi recommended.',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: (!snapshot.x11Installed && !running)
                                        ? scheme.error
                                        : scheme.onSurfaceVariant,
                                  ),
                            )),
                      ],
                    ),
                  ),
                ],
              ),
              AppLayout.cardGap,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetaPill(
                    icon: _deIcon(controller.displayConfig.desktopEnvironment),
                    label: controller.displayConfig.desktopEnvironment.label,
                    accent: scheme.brandInk(brand),
                    dropdown: true,
                    onTap: running || installing || controller.busy
                        ? null
                        : () async {
                            HapticFeedback.selectionClick();
                            final current =
                                controller.displayConfig.desktopEnvironment;
                            final picked = await showDesktopEnvironmentPicker(
                              context,
                              distro: profile,
                              current: current,
                              installed: controller.fetchSystemStats().then(
                                    (stats) => stats.storage.installed,
                                    onError: (_) => <String>[],
                                  ),
                              distroInstalled: snapshot.distroInstalled,
                              onRemoveDistro: controller.removeActiveDistro,
                            );
                            if (picked == null || picked == current) return;
                            await controller.updateDisplayConfig(
                              controller.displayConfig.copyWith(
                                desktopEnvironment: picked,
                              ),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${picked.label} selected.',
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                  _MetaPill(
                    icon: _profileIcon(controller.displayConfig.profile),
                    label: controller.displayConfig.profile.label,
                    accent: scheme.primary,
                    dropdown: true,
                    onTap: installing || controller.busy
                        ? null
                        : () async {
                            HapticFeedback.selectionClick();
                            final current = controller.displayConfig.profile;
                            final choice = await showPerformanceProfilePicker(
                              context,
                              current: current,
                            );
                            if (!context.mounted ||
                                choice == null ||
                                choice == current) {
                              return;
                            }
                            await controller.updateDisplayConfig(
                              controller.displayConfig.copyWith(
                                profile: choice,
                                reduceResolution: switch (choice) {
                                  PerformanceProfile.auto =>
                                    controller.snapshot.lowMemoryDevice,
                                  PerformanceProfile.performance => false,
                                  _ => true,
                                },
                              ),
                            );
                          },
                  ),
                  if (!snapshot.x11Installed)
                    _MetaPill(
                      icon: Icons.warning_amber_rounded,
                      label: 'X11 missing',
                      accent: scheme.error,
                    )
                  else if (snapshot.distroInstalled)
                    _MetaPill(
                      icon: Icons.person_rounded,
                      label: '@${snapshot.username}',
                      accent: scheme.onSurfaceVariant,
                    )
                  else
                    _MetaPill(
                      icon: Icons.memory_rounded,
                      label: 'ARM64',
                      accent: scheme.onSurfaceVariant,
                    ),
                ],
              ),
              if (installing) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: .86),
                    borderRadius: AppLayout.control,
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InstallStepper(
                          stage: controller.installState,
                          accent: scheme.brandInk(brand),
                        ),
                        const SizedBox(height: AppLayout.gridGap),
                        ExpressiveWavyLinearProgressBar(
                          color: brand,
                          value: controller.progress > 0
                              ? controller.progress
                              : null,
                        ),
                        const SizedBox(height: 8),
                        _StatusLine(text: controller.statusMessage),
                      ]),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        backgroundColor: running ? scheme.error : brand,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            (running ? scheme.error : brand)
                                .withValues(alpha: .72),
                        disabledForegroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: (snapshot.runningContainerId != null &&
                                  !running) ||
                              controller.busy ||
                              installing ||
                              controller.checkingDesktop
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              if (!running &&
                                  !snapshot.distroInstalled &&
                                  !resumable) {
                                final confirmed = await openInstallSetupPage(
                                  context,
                                  controller,
                                );
                                if (!confirmed || !context.mounted) return;
                              }
                              await controller.toggleSession();
                            },
                      icon: installing ||
                              controller.startingDesktop ||
                              controller.stoppingDesktop
                          ? const ExpressiveLoadingIndicator(
                              size: 20,
                              color: Colors.white,
                            )
                          : Icon(running
                              ? Icons.stop_rounded
                              : snapshot.distroInstalled
                                  ? Icons.play_arrow_rounded
                                  : Icons.download_rounded),
                      label: Text(
                        installing
                            ? switch (controller.installState) {
                                DistroInstallState.downloading => 'Download…',
                                DistroInstallState.extracting =>
                                  'Extracting...',
                                DistroInstallState.bootstrapping =>
                                  'Setting up...',
                                _ => 'Installing…',
                              }
                            : controller.stoppingDesktop
                                ? 'Stopping…'
                                : controller.startingDesktop
                                    ? 'Starting…'
                                    : running
                                        ? 'Stop'
                                        : snapshot.distroInstalled
                                            ? 'Start'
                                            : resumable
                                                ? 'Resume'
                                                : 'Install',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppLayout.gridGap),
                  if (installing) ...[
                    OutlinedButton(
                      onPressed: () async {
                        HapticFeedback.mediumImpact();
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: Text('Cancel ${profile.name} setup?'),
                            content: Text(
                              'This stops the current setup and clears downloaded and extracted files for ${profile.name}.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Keep going'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: scheme.error,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Cancel setup'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) {
                          await controller.cancelInstall();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${profile.name} setup cancelled & cleared',
                                ),
                              ),
                            );
                          }
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide.none,
                        minimumSize: const Size(0, 50),
                        backgroundColor: scheme.surface.withValues(alpha: .92),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ],
                  if (running)
                    IconButton.filledTonal(
                      onPressed: controller.busy
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              controller.openDisplay();
                            },
                      tooltip: 'Open display',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppLayout.control,
                        ),
                      ),
                      icon: const Icon(Icons.open_in_full_rounded),
                    ),
                  if (running) const SizedBox(width: 8),
                  if (!installing)
                    IconButton.filledTonal(
                      onPressed: onOpenConsole,
                      tooltip: 'View logs',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppLayout.control,
                        ),
                      ),
                      icon: const Icon(Icons.terminal_rounded),
                    ),
                ],
              ),
            ],
          )),
    );
  }
}

IconData _deIcon(DesktopEnvironment de) => switch (de) {
      DesktopEnvironment.openbox => Icons.bolt_rounded,
      DesktopEnvironment.xfce4 => Icons.dashboard_customize_rounded,
      DesktopEnvironment.lxqt => Icons.widgets_rounded,
      DesktopEnvironment.plasmaMobile => Icons.auto_awesome_rounded,
      DesktopEnvironment.phosh => Icons.smartphone_rounded,
    };

IconData _profileIcon(PerformanceProfile profile) => switch (profile) {
      PerformanceProfile.auto => Icons.auto_mode_rounded,
      PerformanceProfile.lite => Icons.eco_rounded,
      PerformanceProfile.balanced => Icons.tune_rounded,
      PerformanceProfile.performance => Icons.rocket_launch_rounded,
    };

class _MetaPill extends StatefulWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.accent,
    this.dropdown = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool dropdown;
  final Future<void> Function()? onTap;

  @override
  State<_MetaPill> createState() => _MetaPillState();
}

class _MetaPillState extends State<_MetaPill> {
  bool _pressed = false;
  bool _open = false;

  Future<void> _handleTap() async {
    final cb = widget.onTap;
    if (cb == null || _open) return;
    setState(() => _open = true);
    try {
      await cb();
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = AppMotion.of(context);
    final interactive = widget.onTap != null;
    final radius = BorderRadius.circular(999);
    final bg = _open
        ? Color.alphaBlend(
            widget.accent.withValues(alpha: 0.20),
            scheme.surface.withValues(alpha: 0.94),
          )
        : widget.dropdown && interactive
            ? Color.alphaBlend(
                widget.accent.withValues(alpha: 0.08),
                scheme.surface.withValues(alpha: 0.88),
              )
            : scheme.surface.withValues(alpha: 0.84);
    final border = _open
        ? widget.accent.withValues(alpha: 0.65)
        : scheme.outlineVariant.withValues(alpha: 0.40);

    final content = AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 180)),
      padding: EdgeInsets.fromLTRB(
        10,
        6,
        widget.dropdown ? 7 : 10,
        6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            widget.icon,
            size: 15,
            color: interactive || !widget.dropdown
                ? widget.accent
                : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            widget.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
          ),
          if (widget.dropdown) ...[
            const SizedBox(width: 2),
            AnimatedRotation(
              turns: _open ? 0.5 : 0.0,
              duration:
                  AppMotion.duration(context, const Duration(milliseconds: 200)),
              curve: Curves.easeOutCubic,
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: interactive
                    ? scheme.onSurfaceVariant
                    : scheme.onSurfaceVariant.withValues(alpha: 0.45),
              ),
            ),
          ],
        ],
      ),
    );
    if (!interactive) return content;
    return AnimatedScale(
      scale: motion && _pressed ? 0.94 : 1.0,
      duration:
          motion ? Duration(milliseconds: _pressed ? 90 : 180) : Duration.zero,
      curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
      child: InkWell(
        borderRadius: radius,
        onHighlightChanged: (v) {
          if (_pressed != v) setState(() => _pressed = v);
        },
        onTap: _handleTap,
        child: content,
      ),
    );
  }
}

class _InstallStepper extends StatelessWidget {
  const _InstallStepper({required this.stage, required this.accent});

  final DistroInstallState stage;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeIndex = switch (stage) {
      DistroInstallState.downloading => 0,
      DistroInstallState.extracting => 1,
      DistroInstallState.bootstrapping => 2,
      DistroInstallState.ready => 3,
      _ => 0,
    };
    const steps = ['Download', 'Extract', 'Setup'];

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Expanded(
            child: Row(
              children: [
                Icon(
                  i < activeIndex
                      ? Icons.check_circle_rounded
                      : i == activeIndex
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                  size: 15,
                  color: i <= activeIndex ? accent : scheme.outlineVariant,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    steps[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: i == activeIndex
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i <= activeIndex
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );
  }
}
