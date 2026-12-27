import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';

class NativeTermuxCard extends StatelessWidget {
  const NativeTermuxCard({super.key, required this.controller});
  final LinuxController controller;

  static const _setupCommand =
      r'''mkdir -p ~/.termux && printf '\nallow-external-apps=true\n' >> ~/.termux/termux.properties && termux-reload-settings''';

  Future<bool> _setupTermux(BuildContext context,
      {required bool canStart}) async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.terminal_rounded),
        title: const Text('Set up Termux'),
        content: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Copy the command, wait for the Termux prompt, then long-press, paste and press Enter. Return here and tap Start again.'),
            SizedBox(height: 12),
            SelectableText(_setupCommand,
                style: TextStyle(fontFamily: 'monospace', fontSize: 13)),
            SizedBox(height: 12),
            Text(
                'This enables external commands. Only grant Termux command permission to apps you trust.'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          if (canStart)
            TextButton(
                onPressed: () => Navigator.pop(dialog, 'ready'),
                child: const Text('Already set up')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialog, 'copy'),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy & open Termux'),
          ),
        ],
      ),
    );
    if (action == 'copy') {
      await Clipboard.setData(const ClipboardData(text: _setupCommand));
      final opened = await controller.openTermux();
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Tap Start XFCE or Start Weston to install Termux first.')));
      }
    }
    return action == 'ready';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = controller.snapshot;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const PageStorageKey('native-termux'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        leading: Icon(Icons.terminal_rounded, size: 20, color: scheme.primary),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text('Native Termux',
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontWeight: FontWeight.w600)),
        subtitle: Text('Optional • Uses the separate Termux app',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Text(
              'Start installs missing packages in Termux. End the current session before switching desktops.'),
          TextButton.icon(
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: const Text('Termux setup'),
            onPressed: () => _setupTermux(context, canStart: false),
          ),
          const SizedBox(height: 10),
          if (controller.termuxStatus != null) ...[
            Text(controller.termuxStatus!),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: controller.termuxProgress),
            const SizedBox(height: 10),
          ],
          Wrap(spacing: 8, children: [
            for (final mode in ['xfce', 'weston'])
              FilledButton.tonal(
                onPressed: controller.busy || snapshot.sessionRunning
                    ? null
                    : () async {
                        var message = await controller.nativeSession(mode);
                        if (!context.mounted) return;
                        if (message == 'termux_setup') {
                          final ready =
                              await _setupTermux(context, canStart: true);
                          if (!ready || !context.mounted) return;
                          message = await controller.nativeSession(mode,
                              setupConfirmed: true);
                        }
                        if (!context.mounted) return;
                        if (message == 'termux_missing') {
                          final approved = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              icon: Icon(Icons.download_rounded,
                                  color: scheme.primary),
                              title: const Text('Install Termux?'),
                              content: Text(
                                '${mode == "xfce" ? "XFCE" : "Weston"} needs Termux. '
                                'Download the official ARM64 APK from GitHub (about 35 MB). '
                                'Android will ask you to confirm installation.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton.icon(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, true),
                                  icon: const Icon(Icons.download_rounded,
                                      size: 18),
                                  label: const Text('Download'),
                                ),
                              ],
                            ),
                          );
                          if (!context.mounted || approved != true) {
                            return;
                          }
                          message = await controller.nativeSession(mode,
                              confirmDownload: true);
                        }
                        if (!context.mounted || message == null) return;
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(message)));
                      },
                child: Text(mode == 'xfce' ? 'Start XFCE' : 'Start Weston'),
              ),
          ]),
        ],
      ),
    );
  }
}
