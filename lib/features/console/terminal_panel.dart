import 'console_switch.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_landscape.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';
import 'terminal_colors.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/services/terminal_session.dart';
import 'package:linux_mobile/design_system/sections.dart';

class TerminalPanel extends StatefulWidget {
  const TerminalPanel(
      {super.key,
      required this.session,
      required this.name,
      required this.distroId,
      required this.active,
      required this.canStart,
      required this.showLogs});
  final TerminalSession session;
  final String name, distroId;
  final bool active;
  final bool canStart;
  final VoidCallback showLogs;

  @override
  State<TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends State<TerminalPanel> {
  bool _home = false;

  void _goHome() {
    _focus.unfocus();
    setState(() => _home = true);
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
  void didUpdateWidget(TerminalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _focus.unfocus();
  }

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
                  body: !hasOutput
                      ? _launcher(session)
                      : LayoutBuilder(builder: (context, constraints) {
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
                                            for (final key in const {
                                              'Esc': '\x1b',
                                              'Tab': '\t',
                                              'Ctrl+C': '\x03',
                                              'Ctrl+D': '\x04',
                                              '↑': '\x1b[A',
                                              '↓': '\x1b[B',
                                              '←': '\x1b[D',
                                              '→': '\x1b[C',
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
                                                      onPressed: () =>
                                                          session.send(key.value),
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
                        })));
        });
  }

  void _start({bool root = false}) {
    setState(() => _home = false);
    if (widget.session.running) return;
    _selection.clearSelection();
    widget.session.start(asRoot: root);
  }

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
                            Text(widget.name,
                                style: theme.textTheme.bodyMedium),
                          ])),
                    ]),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                        onPressed: !closing && (enabled || session.running)
                            ? () => _start()
                            : null,
                        icon: closing
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.terminal_rounded, size: 20),
                        label: Text(closing
                            ? 'Quitting…'
                            : session.running
                                ? 'Resume terminal'
                                : session.starting
                                    ? 'Opening…'
                                    : 'Open terminal')),
                  ]))),
      AppLayout.sectionGap,
      const SectionHeading('Tools'),
      SectionCard(children: [
        if (session.running || closing)
          AppActionRow(
              icon: Icons.stop_circle_outlined,
              iconColor: colors.error,
              title: closing
                  ? (session.root ? 'Quitting root shell…' : 'Quitting…')
                  : (session.root ? 'Quit root shell' : 'Quit terminal'),
              subtitle: closing
                  ? 'Closing running processes'
                  : (session.root
                      ? 'Close the admin shell'
                      : 'Close the current shell'),
              trailing: closing
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.error,
                      ),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: closing ? null : _quit)
        else
          AppActionRow(
              icon: Icons.admin_panel_settings_outlined,
              iconColor: colors.warning,
              title: 'Root shell',
              subtitle: 'Run admin commands as root',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: enabled ? () => _start(root: true) : null),
        const SectionDivider(),
        AppActionRow(
            icon: Icons.article_outlined,
            iconColor: colors.primary,
            title: 'Session logs',
            subtitle: 'Setup, errors, and desktop output',
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: widget.showLogs),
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
            onPressed: widget.canStart ? () => _start() : null,
            child: const Text('Open terminal')),
        TextButton(
            onPressed: widget.canStart ? () => _start(root: true) : null,
            child: const Text('Root shell')),
      ]);
}
