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

class _RunningTerminalsSheet extends StatefulWidget {
  const _RunningTerminalsSheet({
    required this.controller,
    required this.onSelectContainer,
  });

  final LinuxController controller;
  final Future<void> Function(String containerId) onSelectContainer;

  @override
  State<_RunningTerminalsSheet> createState() => _RunningTerminalsSheetState();
}

class _RunningTerminalsSheetState extends State<_RunningTerminalsSheet> {
  final Set<String> _quitting = <String>{};

  Future<void> _confirmAndQuit(String id) async {
    if (_quitting.contains(id)) return;
    final scheme = Theme.of(context).colorScheme;
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quit ${desktopDisplayName(id)}?'),
        content: const Text(
          'Running commands will stop. Unsaved work may be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quit'),
          ),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _quitting.add(id));
    try {
      await widget.controller.quitTerminal(id);
    } finally {
      if (mounted) setState(() => _quitting.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final running = widget.controller.runningTerminalIds;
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
                    if (i > 0) const SizedBox(height: 3),
                    _RunningTerminalRow(
                      containerId: running[i],
                      isCurrent:
                          running[i] == widget.controller.activeContainerId,
                      quitting: _quitting.contains(running[i]),
                      isFirst: i == 0,
                      isLast: i == running.length - 1,
                      onOpen: () async {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context);
                        await widget.onSelectContainer(running[i]);
                      },
                      onQuit: () => _confirmAndQuit(running[i]),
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
    required this.quitting,
    required this.isFirst,
    required this.isLast,
    required this.onOpen,
    required this.onQuit,
  });

  final String containerId;
  final bool isCurrent;
  final bool quitting;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onOpen;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distro = DistroProfile.byId(containerId);
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    return Material(
      color: isCurrent
          ? scheme.surfaceContainerHighest
          : scheme.surfaceContainerHigh.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: isCurrent
            ? BorderSide(color: scheme.primary.withValues(alpha: 0.45))
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: quitting ? null : onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              DistroLogo(distroId: distro.id, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      desktopDisplayName(containerId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (quitting)
                          ExpressiveLoadingIndicator(
                            size: 12,
                            color: scheme.error,
                          )
                        else
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: scheme.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            quitting
                                ? 'Closing shell…'
                                : isCurrent
                                    ? 'Active · Root shell'
                                    : 'Running · Root shell',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: quitting
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                  foregroundColor: scheme.error,
                  disabledForegroundColor: scheme.error.withValues(alpha: 0.72),
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                ),
                onPressed: quitting ? null : onQuit,
                child: quitting
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExpressiveLoadingIndicator(
                            size: 14,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Quitting…',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : const Text(
                        'Quit',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
