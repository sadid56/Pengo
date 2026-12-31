import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

class RunningTerminalsActionButton extends StatelessWidget {
  const RunningTerminalsActionButton({
    super.key,
    required this.controller,
    required this.onSelectContainer,
  });

  final LinuxController controller;
  final Future<void> Function(String containerId) onSelectContainer;

  @override
  Widget build(BuildContext context) {
    final running = controller.runningTerminalIds;
    if (running.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final count = running.length;

    return IconButton(
      tooltip: count == 1 ? '1 terminal running' : '$count terminals running',
      onPressed: () {
        HapticFeedback.selectionClick();
        showRunningTerminalsSheet(
          context,
          controller,
          onSelectContainer: onSelectContainer,
        );
      },
      icon: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(Icons.terminal_rounded, color: scheme.success, size: 22),
          Positioned(
            right: -4,
            top: -4,
            child: count > 1
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.success,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: scheme.surface,
                      ),
                    ),
                  )
                : Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: scheme.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.surface, width: 1.5),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

Future<void> showRunningTerminalsSheet(
  BuildContext context,
  LinuxController controller, {
  required Future<void> Function(String containerId) onSelectContainer,
}) {
  return showModalBottomSheet<void>(
    sheetAnimationStyle: AppMotion.sheet(context),
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RunningTerminalsSheet(
      controller: controller,
      onSelectContainer: onSelectContainer,
    ),
  );
}

class _RunningTerminalsSheet extends StatelessWidget {
  const _RunningTerminalsSheet({
    required this.controller,
    required this.onSelectContainer,
  });

  final LinuxController controller;
  final Future<void> Function(String containerId) onSelectContainer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final running = controller.runningTerminalIds;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBadge(
                      icon: Icons.terminal_rounded,
                      color: scheme.success,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Running terminals',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          Text(
                            running.isEmpty
                                ? 'No active shells'
                                : 'Tap any session to switch immediately',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (running.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'All terminals closed',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < running.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _RunningTerminalRow(
                      containerId: running[i],
                      isCurrent: running[i] == controller.activeContainerId,
                      onOpen: () async {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context);
                        await onSelectContainer(running[i]);
                      },
                      onQuit: () async {
                        final id = running[i];
                        final quit = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                                    title:
                                        Text('Quit ${desktopDisplayName(id)}?'),
                                    content: const Text(
                                        'Running commands will stop. Unsaved work may be lost.'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Quit')),
                                    ]));
                        if (quit != true || !context.mounted) return;
                        HapticFeedback.mediumImpact();
                        await controller.quitTerminal(id);
                      },
                    ),
                  ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RunningTerminalRow extends StatelessWidget {
  const _RunningTerminalRow({
    required this.containerId,
    required this.isCurrent,
    required this.onOpen,
    required this.onQuit,
  });

  final String containerId;
  final bool isCurrent;
  final VoidCallback onOpen;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distro = DistroProfile.byId(containerId);
    final stacked = MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;

    return Material(
      color: isCurrent
          ? scheme.secondaryContainer.withValues(alpha: 0.7)
          : scheme.surfaceContainerHigh.withValues(alpha: 0.6),
      borderRadius: AppLayout.tile,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: [
              DistroLogo(distroId: distro.id, size: 38),
              const SizedBox(width: 12),
              Flexible(
                fit: stacked ? FlexFit.loose : FlexFit.tight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      desktopDisplayName(containerId),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: scheme.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                            child: Text(
                          isCurrent
                              ? 'Active · Root shell'
                              : 'Running · Root shell',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        )),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
                ),
                onPressed: onQuit,
                child: const Text('Quit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
