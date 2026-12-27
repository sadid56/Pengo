import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/home/widgets/de_picker_sheet.dart';
import 'package:linux_mobile/features/home/widgets/distro_logo.dart';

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
        ? ('Running', const Color(0xFF2EC27E))
        : installing
            ? ('Installing', brand)
            : snapshot.distroInstalled
                ? ('Ready', scheme.primary)
                : resumable
                    ? ('Paused', scheme.tertiary)
                    : ('First start', scheme.onSurfaceVariant);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand.withValues(alpha: running ? 0.16 : 0.10),
            scheme.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: running
              ? statusColor.withValues(alpha: 0.45)
              : brand.withValues(alpha: 0.25),
          width: running ? 1.4 : 1.0,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusPill(label: statusLabel, color: statusColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      running
                          ? 'Desktop running'
                          : resumable
                              ? 'Start resumes setup and opens the desktop.'
                              : snapshot.distroInstalled
                                  ? profile.tagline
                                  : 'Start downloads and sets up your desktop automatically. Wi-Fi recommended.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: (!snapshot.x11Installed && !running)
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaPill(
                icon: Icons.desktop_windows_rounded,
                label: '${controller.displayConfig.desktopEnvironment.label} ▾',
                accent: brand,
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
                          distroInstalled: snapshot.distroInstalled,
                          onRemoveDistro: controller.removeActiveDistro,
                        );
                        if (picked == null || picked == current) return;
                        if (snapshot.distroInstalled && context.mounted) {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: Text('Switch to ${picked.label}?'),
                              content: Text(
                                'Your installed apps and files in ${profile.name} will be kept.\n\n'
                                'If ${picked.label} is not installed yet, its packages will be downloaded on next Start (requires extra storage).',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, true),
                                  child: const Text('Switch DE'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true) return;
                        }
                        await controller.updateDisplayConfig(
                          controller.displayConfig.copyWith(
                            desktopEnvironment: picked,
                          ),
                        );
                        if (snapshot.distroInstalled && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${picked.label} selected. Tap Start to launch.',
                              ),
                            ),
                          );
                        }
                      },
              ),
              _MetaPill(
                icon: Icons.aspect_ratio_rounded,
                label: '${controller.displayConfig.scalePercent}%',
                accent: scheme.onSurfaceVariant,
              ),
              _MetaPill(
                icon: snapshot.x11Installed
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
                label: snapshot.x11Installed ? 'X11 Ready' : 'X11 Missing',
                accent: snapshot.x11Installed
                    ? const Color(0xFF2EC27E)
                    : scheme.error,
              ),
            ],
          ),
          if (installing) ...[
            const SizedBox(height: 16),
            _InstallStepper(
              stage: controller.installState,
              accent: brand,
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 6,
                color: brand,
                value: controller.progress > 0 ? controller.progress : null,
              ),
            ),
            const SizedBox(height: 8),
            _StatusLine(text: controller.statusMessage),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: running ? scheme.error : brand,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: controller.busy || installing
                      ? null
                      : () async {
                          HapticFeedback.mediumImpact();
                          if (!snapshot.distroInstalled) {
                            final picked = await showDesktopEnvironmentPicker(
                              context,
                              distro: profile,
                              current:
                                  controller.displayConfig.desktopEnvironment,
                            );
                            if (picked == null) return;
                            await controller.updateDisplayConfig(
                              controller.displayConfig.copyWith(
                                desktopEnvironment: picked,
                              ),
                            );
                          }
                          await controller.toggleSession();
                        },
                  icon: installing ||
                          controller.startingDesktop ||
                          controller.stoppingDesktop
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(running
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded),
                  label: Text(
                    installing
                        ? switch (controller.installState) {
                            DistroInstallState.downloading => 'Downloading...',
                            DistroInstallState.extracting => 'Extracting...',
                            DistroInstallState.bootstrapping => 'Setting up...',
                            _ => 'Installing...',
                          }
                        : controller.stoppingDesktop
                            ? 'Stopping…'
                            : controller.startingDesktop
                                ? 'Starting…'
                                : running
                                    ? 'Stop'
                                    : 'Start',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (installing) ...[
                IconButton.filledTonal(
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
                            child: const Text('Keep Going'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: const Text('Cancel Setup'),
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
                  tooltip: 'Cancel Setup',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: scheme.errorContainer,
                    foregroundColor: scheme.onErrorContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded),
                ),
                const SizedBox(width: 8),
              ],
              if (running)
                IconButton.filledTonal(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    controller.openDisplay();
                  },
                  tooltip: 'Open Display',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_full_rounded),
                ),
              if (running) const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: onOpenConsole,
                tooltip: 'View Logs',
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.terminal_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.accent,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: content,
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
