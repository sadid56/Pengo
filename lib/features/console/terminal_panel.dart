import 'console_switch.dart';
import 'package:pengo/features/workspace/widgets/distro_landscape.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';
import 'terminal_colors.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/services/terminal_session.dart';
import 'package:pengo/design_system/sections.dart';

class TerminalPanel extends StatefulWidget {
  const TerminalPanel({
    super.key,
    required this.session,
    required this.name,
    required this.distroId,
    required this.active,
    required this.canStart,
    required this.showLogs,
    this.home = false,
    this.onHomeChanged,
    this.onRunQuickCommand,
    this.runningTerminalsAction,
  });
  final TerminalSession session;
  final String name, distroId;
  final bool active;
  final bool canStart;
  final VoidCallback showLogs;
  final bool home;
  final ValueChanged<bool>? onHomeChanged;
  final void Function(String command, bool asRoot)? onRunQuickCommand;
  final Widget? runningTerminalsAction;

  @override
  State<TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends State<TerminalPanel> {
  late bool _home = widget.home;

  @override
  void didUpdateWidget(TerminalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.home != widget.home) _home = widget.home;
    if (!widget.active) _focus.unfocus();
  }

  void _setHome(bool value) {
    if (_home == value) return;
    setState(() => _home = value);
    widget.onHomeChanged?.call(value);
  }

  void _goHome() {
    _focus.unfocus();
    _setHome(true);
  }

  Future<void> _quit() async {
    final session = widget.session;
    final screen = session.screen;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Quit terminal?'),
                content: const Text(
                    'Running commands will stop. Unsaved work may be lost.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Quit')),
                ]));
    if (!mounted || confirmed != true || session.screen != screen) return;
    try {
      await session.quit();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Could not close the terminal. Resume it and type exit.')));
    }
  }

  final _focus = FocusNode();
  final _selection = TerminalController();

  @override
  void dispose() {
    _selection.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final screen = widget.session.screen;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted || text == null || screen != widget.session.screen) return;
    if (text.contains(RegExp(r'[\r\n]'))) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Paste multiple lines?'),
                  content: const Text('Some commands may run immediately.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Paste')),
                  ]));
      if (confirmed != true || !mounted) return;
    }
    screen.paste(text);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final live = session.running;
          final hasOutput = !_home && (live || session.message != null);
          return PopScope(
              canPop: !widget.active || !hasOutput,
              onPopInvokedWithResult: (popped, result) {
                if (!popped && widget.active && hasOutput) _goHome();
              },
              child: Scaffold(
                  appBar: AppBar(
                    leading: hasOutput
                        ? IconButton(
                            tooltip: 'Console home',
                            onPressed: _goHome,
                            icon: const Icon(Icons.arrow_back_rounded))
                        : null,
                    titleSpacing: hasOutput ? 0 : null,
                    title: const FittedBox(
                        fit: BoxFit.scaleDown, child: Text('Console')),
                    actions: [
                      if (!hasOutput && widget.runningTerminalsAction != null)
                        widget.runningTerminalsAction!,
                      if (hasOutput)
                        IconButton(
                            tooltip: 'Copy selection or output',
                            icon: const Icon(Icons.copy_rounded, size: 21),
                            onPressed: () => Clipboard.setData(ClipboardData(
                                text: session.screen.buffer
                                    .getText(_selection.selection)))),
                      if (live)
                        IconButton(
                            tooltip: 'Paste',
                            onPressed: _paste,
                            icon: const Icon(Icons.content_paste_rounded,
                                size: 21)),
                      if (hasOutput)
                        ConsoleSwitch(
                            label: 'Logs', onPressed: widget.showLogs),
                    ],
                  ),
                  body: AnimatedSwitcher(
                    duration: AppMotion.duration(
                      context,
                      const Duration(milliseconds: 240),
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final isTerminal =
                          child.key == const ValueKey('terminal-live');
                      final offset = Tween<Offset>(
                        begin: Offset(isTerminal ? 0.10 : -0.10, 0),
                        end: Offset.zero,
                      ).animate(animation);
                      return SlideTransition(
                        position: offset,
                        child: FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: !hasOutput
                        ? KeyedSubtree(
                            key: const ValueKey('terminal-home'),
                            child: _launcher(session),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('terminal-live'),
                            child: LayoutBuilder(
                                builder: (context, constraints) {
                              final compact = constraints.maxHeight < 260;
                              return Padding(
                                  padding: EdgeInsets.fromLTRB(
                                      AppLayout.gutter,
                                      compact ? 0 : AppLayout.pageTop,
                                      AppLayout.gutter,
                                      compact ? 4 : 12),
                                  child: Column(children: [
                                Expanded(
                                    child: Card(
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(children: [
                                          Expanded(
                                              child: TerminalView(
                                                  session.screen,
                                                  key:
                                                      ObjectKey(session.screen),
                                                  controller: _selection,
                                                  focusNode: _focus,
                                                  autofocus:
                                                      live && widget.active,
                                                  readOnly: !live,
                                                  deleteDetection: true,
                                                  theme: terminalColors(colors),
                                                  textStyle: TerminalStyle(
                                                      fontSize:
                                                          compact ? 13 : 14,
                                                      height: 1.4),
                                                  padding: EdgeInsets.all(
                                                      compact ? 6 : 14))),
                                        ]))),
                                if (live)
                                  SizedBox(
                                      height: compact ? 48 : 64,
                                      child: ListView(
                                          padding: EdgeInsets.symmetric(
                                              vertical: compact ? 0 : 8),
                                          scrollDirection: Axis.horizontal,
                                          children: [
                                            if (widget.runningTerminalsAction != null)
                                              widget.runningTerminalsAction!,
                                            for (final key in const {
                                              'Esc': '\x1b',
                                              'Tab': '\t',
                                              'Ctrl+C': '\x03',
                                              'Ctrl+D': '\x04',
                                              '↑': '\x1b[A',
                                              '↓': '\x1b[B',
                                              '←': '\x1b[D',
                                              '→': '\x1b[C',
                                              'Home': '\x1b[H',
                                              'End': '\x1b[F',
                                              'Ctrl+X': '\x18',
                                              'Ctrl+O': '\x0f',
                                              'Ctrl+Z': '\x1a',
                                              'Ctrl+L': '\x0c',
                                              'Ctrl+A': '\x01',
                                              'Ctrl+E': '\x05',
                                            }.entries)
                                              Padding(
                                                  padding: const EdgeInsets.only(
                                                      right: 6),
                                                  child: TextButton(
                                                      style: TextButton.styleFrom(
                                                          backgroundColor: colors
                                                              .surfaceContainerLow,
                                                          foregroundColor:
                                                              colors.onSurface,
                                                          side: BorderSide(
                                                              color: colors
                                                                  .subtleBorder),
                                                          shape: const RoundedRectangleBorder(
                                                              borderRadius:
                                                                  AppLayout
                                                                      .control),
                                                          minimumSize: const Size(
                                                              48, 48),
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      12)),
                                                      onPressed: () {
                                                        HapticFeedback.selectionClick();
                                                        session.send(key.value);
                                                      },
                                                      child: Text(key.key))),
                                          ]))
                                else if (session.message != null)
                                  Flexible(
                                      flex: 0,
                                      child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(session.message!,
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            _startButtons(session),
                                          ])),
                              ]));
                        })),
                  )));
        });
  }

  void _start() {
    _setHome(false);
    if (widget.session.running) return;
    _selection.clearSelection();
    widget.session.start(asRoot: true);
  }

  String _updateCommandForDistro() => switch (widget.distroId) {
        'arch' => 'pacman -Syu --noconfirm',
        'fedora' => 'dnf upgrade -y',
        _ => 'apt-get update && apt-get upgrade -y',
      };

  Widget _launcher(TerminalSession session) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final closing = session.closing;
    final enabled = widget.canStart && !session.starting && !closing;
    return ListView(padding: AppLayout.page, children: [
      DistroBanner(
          distroId: widget.distroId,
          child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      DistroLogo(distroId: widget.distroId, size: 52),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text('Terminal',
                                style: theme.textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            Text('${widget.name} · Root shell',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant)),
                          ])),
                    ]),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              disabledBackgroundColor:
                                  colors.primary.withValues(alpha: 0.72),
                              disabledForegroundColor: colors.onPrimary,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: !closing && (enabled || session.running)
                                ? () {
                                    HapticFeedback.mediumImpact();
                                    _start();
                                  }
                                : null,
                            icon: closing
                                ? ExpressiveLoadingIndicator(
                                    size: 18,
                                    color: colors.onPrimary,
                                  )
                                : Icon(
                                    session.running
                                        ? Icons.play_arrow_rounded
                                        : Icons.terminal_rounded,
                                    size: 20,
                                  ),
                            label: Text(
                              closing
                                  ? 'Quitting…'
                                  : session.running
                                      ? 'Resume terminal'
                                      : session.starting
                                          ? 'Opening…'
                                          : 'Open terminal',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppLayout.gridGap),
                        IconButton.filledTonal(
                          onPressed: widget.showLogs,
                          tooltip: 'Session logs',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            shape: const RoundedRectangleBorder(
                              borderRadius: AppLayout.control,
                            ),
                          ),
                          icon: const Icon(Icons.article_outlined),
                        ),
                      ],
                    ),
                  ]))),
      AppLayout.sectionGap,
      const SectionHeading('Tools'),
      SectionCard(children: [
        if (session.running || closing) ...[
          AppActionRow(
              icon: Icons.stop_circle_outlined,
              iconColor: colors.error,
              title: closing ? 'Quitting terminal…' : 'Quit terminal',
              subtitle: closing
                  ? 'Closing running processes'
                  : 'Close the current shell',
              trailing: closing
                  ? ExpressiveLoadingIndicator(
                      size: 18,
                      color: colors.error,
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: closing ? null : _quit),
          const SectionDivider(),
        ],
        AppActionRow(
            icon: Icons.article_outlined,
            iconColor: colors.primary,
            title: 'Session logs',
            subtitle: 'Setup, errors, and desktop output',
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: widget.showLogs),
        if (widget.onRunQuickCommand != null) ...[
          const SectionDivider(),
          AppActionRow(
              icon: Icons.system_update_alt_rounded,
              iconColor: colors.success,
              title: 'Update packages',
              subtitle: _updateCommandForDistro(),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: enabled
                  ? () => widget.onRunQuickCommand!(
                      _updateCommandForDistro(), true)
                  : null),
          const SectionDivider(),
          AppActionRow(
              icon: Icons.monitor_heart_outlined,
              iconColor: colors.tertiary,
              title: 'System info',
              subtitle: 'Kernel, memory, and disk usage',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: enabled
                  ? () => widget.onRunQuickCommand!(
                      'uname -a && free -h && df -h /', false)
                  : null),
        ],
      ]),
      AppLayout.sectionGap,
      const SectionHeading('Keyboard shortcuts'),
      SectionCard(children: [
        for (final item in const [
          ('Ctrl+C', 'Interrupt a command'),
          ('Tab', 'Complete a command'),
          ('Ctrl+D', 'Exit the shell')
        ]) ...[
          if (item.$1 != 'Ctrl+C') const SectionDivider(),
          Padding(
              padding: AppLayout.row,
              child: Row(children: [
                SizedBox(
                    width: 72,
                    child: Text(item.$1,
                        style: theme.textTheme.labelLarge
                            ?.copyWith(color: colors.primary))),
                Expanded(
                    child: Text(item.$2, style: theme.textTheme.bodyMedium)),
              ])),
        ],
      ]),
    ]);
  }

  Widget _startButtons(TerminalSession session) =>
      Wrap(alignment: WrapAlignment.center, spacing: 6, children: [
        FilledButton(
            style: FilledButton.styleFrom(shape: const StadiumBorder()),
            onPressed: widget.canStart ? _start : null,
            child: const Text('Open terminal')),
      ]);
}
