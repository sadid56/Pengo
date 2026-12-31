import 'package:pengo/design_system/sections.dart';
import 'package:pengo/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/settings/widgets/performance_picker_sheet.dart';
import 'package:pengo/features/workspace/install_setup_screen.dart';
import 'package:pengo/features/workspace/widgets/de_picker_sheet.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';
import 'package:pengo/features/workspace/widgets/distro_landscape.dart';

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
    final activeJob = controller.downloadJobFor(controller.activeContainerId);
    final queued = activeJob?.status == DownloadJobStatus.queued;
    final installing = controller.isInstalling;
    final resumable = snapshot.installResumable && !snapshot.distroInstalled;

    final (statusLabel, statusColor) = running
        ? ('Running', scheme.success)
        : queued
            ? ('Queued', scheme.tertiary)
            : installing
                ? ('Installing', scheme.primary)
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
                            StatusPill(
                              label: statusLabel,
                              color: statusColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          running
                              ? 'Desktop running'
                              : resumable
                                  ? 'Resume setup to finish'
                                  : snapshot.distroInstalled
                                      ? profile.tagline
                                      : 'Install ${controller.displayConfig.desktopEnvironment.label} · Wi-Fi recommended',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              AppLayout.cardGap,
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _MetaPill(
                    icon: _deIcon(controller.displayConfig.desktopEnvironment),
                    label: controller.displayConfig.desktopEnvironment.label,
                    accent: scheme.primary,
                    dropdown: true,
                    onTap: running || controller.busy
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
                const SizedBox(height: 12),
                LinearProgressIndicator(
                    value: controller.progress > 0
                        ? controller.progress
                        : AppMotion.of(context)
                            ? null
                            : 0),
                if (activeJob?.sizeHint case final String hint)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(hint,
                          style: Theme.of(context).textTheme.bodySmall)),
                const SizedBox(height: 8),
                Text(activeJob?.message ?? controller.statusMessage,
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
              const SizedBox(height: 18),
              Flex(
                mainAxisSize: MainAxisSize.min,
                direction: installing ? Axis.vertical : Axis.horizontal,
                children: [
                  Flexible(
                    fit: installing ? FlexFit.loose : FlexFit.tight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        backgroundColor:
                            running ? scheme.error : scheme.primary,
                        foregroundColor:
                            running ? scheme.onError : scheme.onPrimary,
                        disabledBackgroundColor:
                            (running ? scheme.error : scheme.primary)
                                .withValues(alpha: .72),
                        disabledForegroundColor:
                            running ? scheme.onError : scheme.onPrimary,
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
                          ? ExpressiveLoadingIndicator(
                              size: 18,
                              color:
                                  running ? scheme.onError : scheme.onPrimary,
                            )
                          : Icon(running
                              ? Icons.stop_rounded
                              : snapshot.distroInstalled
                                  ? Icons.play_arrow_rounded
                                  : Icons.download_rounded),
                      label: Text(
                        queued
                            ? 'Queued…'
                            : installing
                                ? switch (controller.installState) {
                                    DistroInstallState.downloading => controller
                                                .progress >
                                            0
                                        ? 'Setup ${(controller.progress * 100).round()}%'
                                        : 'Downloading…',
                                    DistroInstallState.extracting =>
                                      'Extracting…',
                                    DistroInstallState.bootstrapping =>
                                      'Setting up…',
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
                                                    : controller.installState ==
                                                            DistroInstallState
                                                                .error
                                                        ? 'Retry'
                                                        : 'Install',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  SizedBox(
                      width: AppLayout.gridGap, height: installing ? 8 : 0),
                  if (installing) ...[
                    OutlinedButton(
                      onPressed: controller
                              .isCancelling(controller.activeContainerId)
                          ? null
                          : () async {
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
                                        foregroundColor: scheme.onError,
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(dialogContext, true),
                                      child: const Text('Cancel setup'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                final accepted =
                                    await controller.cancelInstall();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        accepted
                                            ? 'Cancellation requested for ${profile.name}'
                                            : controller.errorMessage ??
                                                'Could not cancel setup',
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
                      tooltip: snapshot.distroInstalled
                          ? 'Open terminal'
                          : 'View logs',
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
          Flexible(
              child: Text(
            widget.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
          )),
          if (widget.dropdown) ...[
            const SizedBox(width: 2),
            AnimatedRotation(
              turns: _open ? 0.5 : 0.0,
              duration: AppMotion.duration(
                  context, const Duration(milliseconds: 200)),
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
  }
}
