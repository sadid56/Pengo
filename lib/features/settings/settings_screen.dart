import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/theme.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/settings/widgets/display_input_section.dart';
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
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Color scheme',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < AppColorPalette.values.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          _PaletteTile(
                            palette: AppColorPalette.values[i],
                            selected: controller.colorPalette ==
                                AppColorPalette.values[i],
                            onTap: () {
                              HapticFeedback.selectionClick();
                              controller.updateColorPalette(
                                AppColorPalette.values[i],
                              );
                            },
                          ),
                        ],
                      ],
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
                iconColor: controller.snapshot.distroInstalled
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.45),
                title: 'Desktop sudo password',
                subtitle: !controller.snapshot.distroInstalled
                    ? 'Install a desktop first to set or update sudo password'
                    : controller.snapshot.sudoPasswordSet
                        ? 'User: ${controller.snapshot.username} · Password protected'
                        : 'User: ${controller.snapshot.username} · Passwordless · Tap to set',
                trailing: Icon(
                  controller.snapshot.distroInstalled
                      ? Icons.chevron_right_rounded
                      : Icons.lock_outline_rounded,
                  size: 20,
                  color: controller.snapshot.distroInstalled
                      ? scheme.onSurfaceVariant
                      : scheme.onSurfaceVariant.withValues(alpha: 0.45),
                ),
                onTap: controller.snapshot.distroInstalled
                    ? () => showSudoPasswordDialog(context, controller)
                    : null,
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

class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppColorPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final swatch = isDark ? palette.previewAccent : palette.seed;

    return Expanded(
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.7)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: AppLayout.control,
        child: InkWell(
          borderRadius: AppLayout.control,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: AppLayout.control,
              border: Border.all(
                color: selected ? scheme.primary : scheme.subtleBorder,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [swatch, palette.seed],
                    ),
                    border: Border.all(
                      color: scheme.surface,
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: isDark ? palette.darkSurface : Colors.white,
                        )
                      : null,
                ),
                const SizedBox(height: 6),
                Text(
                  palette.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
