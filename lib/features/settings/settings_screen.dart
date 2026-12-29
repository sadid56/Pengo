import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/settings/widgets/display_input_section.dart';
import 'package:linux_mobile/features/settings/widgets/reset_distro_dialog.dart';
import 'package:linux_mobile/features/settings/widgets/settings_switch_row.dart';
import 'package:linux_mobile/features/settings/widgets/sudo_password_dialog.dart';
import 'package:linux_mobile/features/settings/widgets/theme_option_tile.dart';
import 'package:linux_mobile/design_system/desktop_header.dart';
import 'package:linux_mobile/design_system/sections.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final LinuxController controller;

  static const _phantomFixCommand =
      'adb shell "device_config set_sync_disabled_for_tests persistent; '
      'device_config put activity_manager max_phantom_processes 2147483647"';

  @override
  Widget build(BuildContext context) {
    final config = controller.displayConfig;
    final profile = controller.activeProfile;
    final scheme = Theme.of(context).colorScheme;
    final isRemovingActive =
        controller.removingDistroId == controller.activeContainerId ||
            controller.removingDistroId == profile.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: AppLayout.page,
        children: [
          Card(
            child: DesktopHeader(
              controller: controller,
              subtitle: profile.versionLabel,
            ),
          ),
          AppLayout.sectionGap,
          const SectionHeading('Appearance'),
          SectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ThemeOptionTile(
                      label: 'Auto',
                      icon: Icons.brightness_auto_rounded,
                      selected: controller.themeMode == ThemeMode.system,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        controller.updateThemeMode(ThemeMode.system);
                      },
                    ),
                    const SizedBox(width: 8),
                    ThemeOptionTile(
                      label: 'Light',
                      icon: Icons.light_mode_rounded,
                      selected: controller.themeMode == ThemeMode.light,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        controller.updateThemeMode(ThemeMode.light);
                      },
                    ),
                    const SizedBox(width: 8),
                    ThemeOptionTile(
                      label: 'Dark',
                      icon: Icons.dark_mode_rounded,
                      selected: controller.themeMode == ThemeMode.dark,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        controller.updateThemeMode(ThemeMode.dark);
                      },
                    ),
                  ],
                ),
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.animation_rounded,
                iconColor: scheme.primary,
                title: 'Animations',
                subtitle: 'Subtle motion on tabs, cards, and status indicators',
                value: controller.animationsEnabled,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateAnimationsEnabled(value);
                },
              ),
            ],
          ),
          AppLayout.sectionGap,
          const SectionHeading('Display & input'),
          DisplayInputSection(controller: controller),
          AppLayout.sectionGap,
          const SectionHeading('Trackpad & gestures'),
          SectionCard(
            children: [
              SettingsSwitchRow(
                icon: Icons.swipe_rounded,
                iconColor: scheme.tertiary,
                title: 'Three-finger shortcuts',
                subtitle:
                    'Tap for the keyboard hint. Swipe up for Super, down for Escape or sideways to switch apps.',
                value: config.shortcuts,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(shortcuts: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.ads_click_rounded,
                iconColor: scheme.success,
                title: 'Mouse helper',
                subtitle: 'Show tap and right-click buttons in Trackpad mode',
                value: config.mouseHelper,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(mouseHelper: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.near_me_rounded,
                iconColor: scheme.primary,
                title: 'Tap to move',
                subtitle: 'Tap the touchpad to move the cursor',
                value: config.tapToMove,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(tapToMove: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.open_with_rounded,
                iconColor: scheme.warning,
                title: 'Scale touchpad',
                subtitle: 'Match touchpad sensitivity to display scaling',
                value: config.scaleTouchpad,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(scaleTouchpad: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.swap_vert_rounded,
                iconColor: scheme.tertiary,
                title: 'Invert scrolling',
                subtitle: 'Reverse two-finger scroll direction',
                value: config.invertScrolling,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(invertScrolling: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.gamepad_rounded,
                iconColor: scheme.primary,
                title: 'Pointer capture',
                subtitle: 'Capture pointer for games and apps that request it',
                value: config.pointerCapture,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(pointerCapture: value),
                  );
                },
              ),
            ],
          ),
          AppLayout.sectionGap,
          const SectionHeading('Desktop & storage'),
          SectionCard(
            children: [
              AppActionRow(
                icon: Icons.admin_panel_settings_rounded,
                iconColor: scheme.primary,
                title: 'Desktop sudo password',
                subtitle: controller.snapshot.sudoPasswordSet
                    ? 'User: ${controller.snapshot.username} · Password protected'
                    : 'User: ${controller.snapshot.username} · Passwordless · Tap to set',
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                onTap: () => showSudoPasswordDialog(context, controller),
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.folder_shared_rounded,
                iconColor: scheme.secondary,
                title: 'Shared Android folder',
                subtitle: controller.snapshot.sharedStoragePath.isNotEmpty
                    ? 'Mounts app Shared folder at ~/Android'
                    : 'Share files between Android and Linux at ~/Android',
                value: config.shareStorage,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(shareStorage: value),
                  );
                },
              ),
              const SectionDivider(),
              SettingsSwitchRow(
                icon: Icons.memory_rounded,
                iconColor: scheme.tertiary,
                title: 'Auto GPU acceleration',
                subtitle: controller.snapshot.adrenoGpu
                    ? 'Adreno GPU detected · Turnip + Zink enabled'
                    : 'CPU software rendering (safe fallback on Mali/generic)',
                value: config.gpuAcceleration,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(gpuAcceleration: value),
                  );
                },
              ),
            ],
          ),
          AppLayout.sectionGap,
          const SectionHeading('Audio'),
          SectionCard(
            children: [
              SettingsSwitchRow(
                icon: Icons.volume_up_rounded,
                iconColor: scheme.success,
                title: 'PulseAudio bridge',
                subtitle: 'Route Linux audio to Android output',
                value: config.audioEnabled,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(audioEnabled: value),
                  );
                },
              ),
            ],
          ),
          AppLayout.sectionGap,
          const SectionHeading('Android settings'),
          SectionCard(
            children: [
              AppActionRow(
                icon: Icons.terminal_rounded,
                iconColor: scheme.primary,
                title: 'Android 12+ process limit',
                subtitle:
                    'Copy an ADB command to change the system-wide process limit',
                trailing: IconButton.filledTonal(
                  onPressed: () => _copyAdbCommand(context),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  tooltip: 'Copy ADB command',
                ),
                onTap: () => _copyAdbCommand(context),
              ),
              const SectionDivider(),
              AppActionRow(
                icon: Icons.battery_saver_rounded,
                iconColor: scheme.warning,
                title: AppCopy.backgroundTitle,
                subtitle: AppCopy.backgroundHint,
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                onTap: controller.openBatterySettings,
              ),
            ],
          ),
          if (controller.snapshot.distroInstalled || isRemovingActive) ...[
            AppLayout.sectionGap,
            const SectionHeading('Storage'),
            SectionCard(
              children: [
                AppActionRow(
                  icon: Icons.delete_outline_rounded,
                  iconColor: scheme.error,
                  title: isRemovingActive
                      ? 'Removing ${profile.name}...'
                      : 'Remove ${profile.name} desktop',
                  titleColor: scheme.error,
                  subtitle:
                      'Deletes the installed ${controller.displayConfig.desktopEnvironment.label} container and its files',
                  trailing: isRemovingActive
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.error,
                          ),
                        )
                      : Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: scheme.error,
                        ),
                  onTap: controller.busy ||
                          controller.isInstalling ||
                          controller.removingDistroId != null
                      ? null
                      : () => confirmResetDistro(context, controller),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _copyAdbCommand(BuildContext context) {
    HapticFeedback.lightImpact();
    Clipboard.setData(const ClipboardData(text: _phantomFixCommand));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ADB command copied')),
    );
  }
}
