import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/workspace/widgets/apps_installer_sheet.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_card.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_hero_card.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';
import 'package:linux_mobile/features/workspace/widgets/environment_card.dart';
import 'package:linux_mobile/features/workspace/widgets/quick_controls_bar.dart';
import 'package:linux_mobile/features/workspace/widgets/status_banner.dart';
import 'package:linux_mobile/design_system/sections.dart';

class WorkspaceScreen extends StatelessWidget {
  const WorkspaceScreen({
    super.key,
    required this.controller,
    required this.onOpenConsole,
    this.onOpenSettings,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = controller.snapshot;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspace'),
        actions: [
          if (snapshot.distroInstalled)
            IconButton(
              onPressed: controller.busy || controller.isInstalling
                  ? null
                  : () => showAppsInstallerSheet(
                        context,
                        controller,
                        onOpenConsole: onOpenConsole,
                      ),
              icon: const Icon(Icons.apps_rounded),
              tooltip: 'Install Linux apps',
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
                title: 'Native ARM64 binaries required',
                body: snapshot.missingBinaries.isEmpty
                    ? 'Run scripts/fetch_binaries.sh before building the APK.'
                    : 'Missing: ${snapshot.missingBinaries.join(', ')}',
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
                      "Stop ${snapshot.runningContainerId} before starting this desktop. You can still use Console."),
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
            QuickControlsBar(controller: controller),
            if (snapshot.distroInstalled) ...[
              const SizedBox(height: 12),
              SectionCard(
                children: [
                  AppActionRow(
                    icon: Icons.apps_rounded,
                    iconColor: scheme.primary,
                    title: 'Linux apps & packages',
                    subtitle:
                        '23 presets & live ${controller.activeProfile.name} repo search',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                    onTap: controller.busy || controller.isInstalling
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            showAppsInstallerSheet(
                              context,
                              controller,
                              onOpenConsole: onOpenConsole,
                            );
                          },
                  ),
                ],
              ),
            ],
            AppLayout.sectionGap,
            const SectionHeading('Distributions'),
            for (var row = 0; row < DistroProfile.catalog.length; row += 2) ...[
              if (row > 0) const SizedBox(height: AppLayout.gridGap),
              Row(
                children: [
                  for (var col = 0;
                      col < 2 && row + col < DistroProfile.catalog.length;
                      col++) ...[
                    if (col > 0) const SizedBox(width: AppLayout.gridGap),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final distro = DistroProfile.catalog[row + col];
                          return DistroCard(
                            distro: distro,
                            isActive: distro.id == controller.activeProfile.id,
                            brand: DistroLogo.brandColorFor(distro.id),
                            version: distro.versionLabel,
                            enabled:
                                !controller.isInstalling && !controller.busy,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              controller.selectDistro(distro);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
            AppLayout.sectionGap,
            const SectionHeading('Environment'),
            EnvironmentCard(
              snapshot: snapshot,
              onOpenSettings: onOpenSettings ?? controller.openBatterySettings,
            ),
          ],
        ),
      ),
    );
  }
}
