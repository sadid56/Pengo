import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/console/running_terminals_sheet.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';
import 'package:pengo/features/workspace/widgets/apps_installer_sheet.dart';
import 'package:pengo/features/workspace/widgets/distro_card.dart';
import 'package:pengo/features/workspace/widgets/distro_hero_card.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';
import 'package:pengo/features/workspace/widgets/downloads_sheet.dart';
import 'package:pengo/features/workspace/widgets/environment_card.dart';
import 'package:pengo/features/workspace/widgets/quick_controls_bar.dart';
import 'package:pengo/features/workspace/widgets/status_banner.dart';
import 'package:pengo/design_system/sections.dart';

class WorkspaceScreen extends StatelessWidget {
  const WorkspaceScreen({
    super.key,
    required this.controller,
    required this.onOpenConsole,
    this.onOpenLogs,
    this.onOpenTerminalForContainer,
    this.onOpenSettings,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;
  final VoidCallback? onOpenLogs;
  final Future<void> Function(String containerId)? onOpenTerminalForContainer;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final snapshot = controller.snapshot;
        final notice = controller.consumeCompletedNotice();
        if (notice != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Row(children: [
                  TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1),
                      duration: AppMotion.duration(
                          context, const Duration(milliseconds: 330)),
                      curve: Curves.easeOutBack,
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Icon(Icons.check_circle_rounded,
                          color: scheme.onInverseSurface)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(notice)),
                ])),
              );
            }
          });
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Workspace'),
            actions: [
              if (snapshot.distroInstalled)
                IconButton(
                  onPressed: controller.busy
                      ? null
                      : () => showAppsInstallerSheet(
                            context,
                            controller,
                            onOpenConsole: onOpenLogs ?? onOpenConsole,
                          ),
                  icon: const Icon(Icons.grid_view_rounded),
                  tooltip: 'Install Linux apps',
                ),
              if (controller.runningTerminalIds.isNotEmpty)
                RunningTerminalsActionButton(
                  controller: controller,
                  onSelectContainer: (id) async {
                    if (onOpenTerminalForContainer != null) {
                      await onOpenTerminalForContainer!(id);
                    } else {
                      await controller.switchToContainer(id);
                      onOpenConsole();
                    }
                  },
                ),
              if (controller.downloadQueue.isNotEmpty)
                _DownloadsActionButton(
                  controller: controller,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    showDownloadsSheet(context, controller);
                  },
                ),
              IconButton(
                onPressed: controller.refreshStatus,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh status',
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: controller.refreshStatus,
            child: ListView(
              padding: AppLayout.page,
              children: [
                if (!snapshot.binariesReady) ...[
                  StatusBanner(
                    icon: Icons.build_circle_outlined,
                    color: scheme.tertiaryContainer,
                    foreground: scheme.onTertiaryContainer,
                    title: 'Linux components missing',
                    body:
                        'Install the full ARM64 version of Pengo to set up a desktop.',
                  ),
                  const SizedBox(height: 12),
                ],
                if (snapshot.runningContainerId != null &&
                    !snapshot.sessionRunning) ...[
                  StatusBanner(
                      icon: Icons.desktop_windows_outlined,
                      color: scheme.secondaryContainer,
                      foreground: scheme.onSecondaryContainer,
                      title: "Another desktop is running",
                      body:
                          "Stop ${desktopDisplayName(snapshot.runningContainerId!)} before starting this desktop. You can still use Console."),
                  const SizedBox(height: 12),
                ],
                if (controller.errorMessage != null) ...[
                  StatusBanner(
                    icon: Icons.error_outline_rounded,
                    color: scheme.errorContainer,
                    foreground: scheme.onErrorContainer,
                    title: 'Action needed',
                    body: controller.errorMessage!,
                  ),
                  const SizedBox(height: 12),
                ],
                DistroHeroCard(
                  controller: controller,
                  onOpenConsole: onOpenConsole,
                ),
                const SizedBox(height: 16),
                if (!snapshot.distroInstalled &&
                    !controller.isInstalling &&
                    !snapshot.installResumable &&
                    snapshot.binariesReady) ...[
                  const Card(
                      child: ExpansionTile(
                    leading: Icon(Icons.tips_and_updates_outlined),
                    title: Text('First desktop?'),
                    childrenPadding: EdgeInsets.fromLTRB(18, 0, 18, 18),
                    children: [
                      Text(
                          '1. Pick a distribution below, or keep Debian.\n\n2. Tap the desktop name above to compare layouts. Openbox is the lightweight option.\n\n3. Tap Install, choose a username and continue. Keep Wi-Fi connected until setup finishes, then tap Start.'),
                    ],
                  )),
                  AppLayout.cardGap,
                ],
                QuickControlsBar(controller: controller),
                AppLayout.sectionGap,
                const SectionHeading('Distributions'),
                for (var i = 0; i < DistroProfile.catalog.length; i++) ...[
                  if (i > 0) const SizedBox(height: 3),
                  Builder(
                    builder: (context) {
                      final distro = DistroProfile.catalog[i];
                      final distroJob =
                          controller.activeDownloadForDistro(distro.id);
                      return DistroCard(
                        distro: distro,
                        isActive: distro.id == controller.activeProfile.id,
                        brand: DistroLogo.brandColorFor(distro.id),
                        version: distro.versionLabel,
                        enabled: !controller.busy,
                        isFirst: i == 0,
                        isLast: i == DistroProfile.catalog.length - 1,
                        downloadProgress: distroJob?.progress,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.selectDistro(distro);
                        },
                      );
                    },
                  ),
                ],
                AppLayout.sectionGap,
                const SectionHeading('Environment'),
                EnvironmentCard(
                  snapshot: snapshot,
                  onOpenSettings:
                      onOpenSettings ?? controller.openBatterySettings,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DownloadsActionButton extends StatelessWidget {
  const _DownloadsActionButton({
    required this.controller,
    required this.onPressed,
  });

  final LinuxController controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avgProgress = controller.aggregateDownloadProgress;
    final count = controller.pendingDownloadsCount;
    final hasActive = count > 0;

    return IconButton(
      tooltip: hasActive ? 'Downloads ($count active)' : 'Downloads',
      onPressed: onPressed,
      icon: hasActive
          ? Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (avgProgress > 0)
                  ExpressiveWavyCircularProgress(
                    value: avgProgress,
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
                else
                  ExpressiveLoadingIndicator(
                    size: 24,
                    color: scheme.primary,
                  ),
                if (count > 1)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            )
          : const Icon(Icons.download_rounded),
    );
  }
}
