import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/theme.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/settings/widgets/display_input_section.dart';
import 'package:pengo/features/settings/widgets/settings_switch_row.dart';
import 'package:pengo/features/settings/widgets/sudo_password_dialog.dart';
import 'package:pengo/features/settings/widgets/theme_option_tile.dart';
import 'package:pengo/design_system/desktop_header.dart';
import 'package:pengo/design_system/sections.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final LinuxController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  LinuxController get controller => widget.controller;
  final ValueNotifier<double> _titleProgress = ValueNotifier<double>(0.0);
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _titleProgress.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final next = _query.isNotEmpty
        ? 0.0
        : ((notification.metrics.pixels - 12.0) / 68.0).clamp(0.0, 1.0);
    if ((next - _titleProgress.value).abs() > 0.004 ||
        (next == 0.0 && _titleProgress.value != 0.0) ||
        (next == 1.0 && _titleProgress.value != 1.0)) {
      _titleProgress.value = next;
    }
    return false;
  }

  void _closeSearch() {
    _titleProgress.value = 0.0;
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  static const _phantomFixCommand =
      'adb shell "device_config set_sync_disabled_for_tests persistent; '
      'device_config put activity_manager max_phantom_processes 2147483647"';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final config = controller.displayConfig;
        final profile = controller.activeProfile;
        final scheme = Theme.of(context).colorScheme;

        final keywords = [
          'appearance theme dark light auto colors palette animations motion ${AppColorPalette.values.map((item) => item.name).join(" ")}',
          'display input mode touch trackpad reduce resolution desktop performance display scale gdk profile',
          'trackpad gestures three-finger shortcuts mouse helper tap to move scale touchpad invert scrolling pointer capture',
          'desktop storage desktop sudo password shared android folder auto gpu acceleration',
          'audio pulseaudio bridge sound',
          'android settings android 12+ process limit background downloads battery adb',
        ];
        bool matches(String label) =>
            _query.split(RegExp(r'\s+')).every(label.toLowerCase().contains);
        return PopScope(
            canPop: !_searching,
            onPopInvokedWithResult: (popped, _) {
              if (!popped && _searching) _closeSearch();
            },
            child: Scaffold(
              appBar: AppBar(
                  title: AnimatedSwitcher(
                    duration: AppMotion.duration(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    child: _searching
                        ? Container(
                            key: const ValueKey('settings-search-bar'),
                            height: 42,
                            padding: const EdgeInsets.only(left: 12, right: 12),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    autofocus: true,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: scheme.onSurface),
                                    decoration: InputDecoration(
                                      hintText: 'Search settings',
                                      hintStyle: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: scheme.onSurfaceVariant),
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              vertical: 8),
                                    ),
                                    onChanged: (v) {
                                      _titleProgress.value = 0.0;
                                      setState(() =>
                                          _query = v.toLowerCase().trim());
                                    },
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ScrollDistroAppBarTitle(
                            key: const ValueKey('settings-title'),
                            title: 'Settings',
                            controller: controller,
                            progress: _titleProgress,
                          ),
                  ),
                  actions: [
                    IconButton(
                        tooltip:
                            _searching ? 'Close search' : 'Search settings',
                        icon: Icon(_searching
                            ? Icons.close_rounded
                            : Icons.search_rounded),
                        onPressed: _searching
                            ? _closeSearch
                            : () {
                                _titleProgress.value = 0.0;
                                setState(() => _searching = true);
                              })
                  ]),
              body: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: ListView(
                key: ValueKey(_query),
                padding: AppLayout.page,
                children: [
                  if (!keywords.any(matches))
                    const Text('No matching settings. Try another search.'),
                  if (_query.isEmpty)
                    Card(
                      child: DesktopHeader(
                        controller: controller,
                        subtitle: profile.versionLabel,
                      ),
                    ),
                  if (matches(keywords[0])) ...[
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
                                selected:
                                    controller.themeMode == ThemeMode.system,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  controller.updateThemeMode(ThemeMode.system);
                                },
                              ),
                              const SizedBox(width: 8),
                              ThemeOptionTile(
                                label: 'Light',
                                icon: Icons.light_mode_rounded,
                                selected:
                                    controller.themeMode == ThemeMode.light,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  controller.updateThemeMode(ThemeMode.light);
                                },
                              ),
                              const SizedBox(width: 8),
                              ThemeOptionTile(
                                label: 'Dark',
                                icon: Icons.dark_mode_rounded,
                                selected:
                                    controller.themeMode == ThemeMode.dark,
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
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              for (var i = 0;
                                  i < AppColorPalette.values.length;
                                  i++) ...[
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
                        ),
                        const SectionDivider(),
                        SettingsSwitchRow(
                          icon: Icons.animation_rounded,
                          iconColor: scheme.primary,
                          title: 'Animations',
                          subtitle:
                              'Subtle motion on tabs, cards, and status indicators',
                          value: controller.animationsEnabled,
                          onChanged: (value) {
                            HapticFeedback.selectionClick();
                            controller.updateAnimationsEnabled(value);
                          },
                        ),
                      ],
                    ),
                  ],
                  if (matches(keywords[1])) ...[
                    AppLayout.sectionGap,
                    const SectionHeading('Display & input'),
                    DisplayInputSection(controller: controller),
                  ],
                  if (matches(keywords[2])) ...[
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
                          subtitle:
                              'Show tap and right-click buttons in Trackpad mode',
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
                          subtitle:
                              'Match touchpad sensitivity to display scaling',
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
                          subtitle:
                              'Capture pointer for games and apps that request it',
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
                  ],
                  if (matches(keywords[3])) ...[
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
                                : scheme.onSurfaceVariant
                                    .withValues(alpha: 0.45),
                          ),
                          onTap: controller.snapshot.distroInstalled
                              ? () =>
                                  showSudoPasswordDialog(context, controller)
                              : null,
                        ),
                        const SectionDivider(),
                        SettingsSwitchRow(
                          icon: Icons.folder_shared_rounded,
                          iconColor: scheme.secondary,
                          title: 'Shared Android folder',
                          subtitle: controller
                                  .snapshot.sharedStoragePath.isNotEmpty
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
                  ],
                  if (matches(keywords[4])) ...[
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
                  ],
                  if (matches(keywords[5])) ...[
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
                ],
              ),
              ),
            ));
      },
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

class _PaletteTile extends StatefulWidget {
  const _PaletteTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppColorPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PaletteTile> createState() => _PaletteTileState();
}

class _PaletteTileState extends State<_PaletteTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = AppMotion.of(context);
    final isDark = scheme.brightness == Brightness.dark;
    final selected = widget.selected;
    final palette = widget.palette;
    final swatchTop = isDark ? palette.previewAccent : palette.seed;
    final swatchBottom = isDark ? palette.seed : palette.previewAccent;

    return Expanded(
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        button: true,
        child: AnimatedScale(
          scale: motion && _pressed ? 0.94 : 1.0,
          duration: motion
              ? Duration(milliseconds: _pressed ? 90 : 180)
              : Duration.zero,
          curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
          child: AnimatedContainer(
            duration: AppMotion.duration(context, AppLayout.transition),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: .09)
                  : scheme.surface,
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 1.5,
              ),
              borderRadius: AppLayout.control,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: AppLayout.control,
                onHighlightChanged: (v) {
                  if (_pressed != v) setState(() => _pressed = v);
                },
                onTap: widget.onTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 26,
                        height: 26,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ClipOval(
                              child: Column(
                                children: [
                                  Expanded(child: Container(color: swatchTop)),
                                  Expanded(
                                    child: Container(color: swatchBottom),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: scheme.surface,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 11,
                                  color: scheme.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        palette.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
