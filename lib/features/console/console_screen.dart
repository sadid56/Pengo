import 'console_switch.dart';
import 'running_terminals_sheet.dart';
import 'terminal_panel.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/desktop_header.dart';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({
    super.key,
    required this.controller,
    this.active = false,
    this.logRequest = 0,
    this.terminalRequest = 0,
  });

  final LinuxController controller;
  final bool active;
  final int logRequest;
  final int terminalRequest;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen>
    with AutomaticKeepAliveClientMixin<ConsoleScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  bool _logsVisible = false;
  bool _terminalHome = false;
  bool _following = true;
  bool _scheduled = false;
  bool _searching = false;
  String _query = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.controller.logVersion.addListener(_onLog);
    _logsVisible = widget.logRequest > 0;
    _follow();
  }

  @override
  void didUpdateWidget(covariant ConsoleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.logRequest != widget.logRequest) _logsVisible = true;
    if (oldWidget.terminalRequest != widget.terminalRequest) {
      _logsVisible = false;
      _terminalHome = false;
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.logVersion.removeListener(_onLog);
      widget.controller.logVersion.addListener(_onLog);
    }
    if (widget.active && !oldWidget.active) _follow();
    if (!widget.active && oldWidget.active) {
      _focus.unfocus();
      _searchFocus.unfocus();
    }
  }

  @override
  void dispose() {
    widget.controller.logVersion.removeListener(_onLog);
    _input.dispose();
    _focus.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _showTerminal {
    final controller = widget.controller;
    return !_logsVisible &&
        controller.snapshot.distroInstalled &&
        !controller.isInstalling &&
        controller.removingDistroId != controller.activeContainerId;
  }

  void _onLog() {
    if (!mounted || !widget.active || _showTerminal) return;
    setState(() {});
    _follow();
  }

  // Coalesce bursts of process output. Reading older lines pauses following.
  void _follow() {
    if (_scheduled || !_following || !widget.active || _searching) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted ||
          !widget.active ||
          !_following ||
          _searching ||
          !_scroll.hasClients) {
        return;
      }
      final end = _scroll.position.maxScrollExtent;
      if (_scroll.offset != end) _scroll.jumpTo(end);
    });
  }

  void _latest() {
    setState(() {
      _searching = false;
      _query = '';
      _following = true;
    });
    _follow();
  }

  void _run([String? shortcut, bool asRoot = false]) {
    final command = shortcut ?? _input.text.trim();
    if (command.isEmpty || !widget.controller.snapshot.distroInstalled) return;
    HapticFeedback.lightImpact();
    _latest();
    if (shortcut == null) {
      _input.clear();
      _focus.requestFocus();
    }
    widget.controller.runCommand(command, asRoot: asRoot);
  }

  Future<void> _copy(List<String> lines) async {
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          'Copied ${lines.length} ${lines.length == 1 ? "line" : "lines"}'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final controller = widget.controller;
    return AnimatedSwitcher(
      duration: AppMotion.duration(
        context,
        const Duration(milliseconds: 240),
      ),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final isLogs = child.key == const ValueKey('console-logs');
        final offset = Tween<Offset>(
          begin: Offset(isLogs ? 0.10 : -0.10, 0),
          end: Offset.zero,
        ).animate(animation);
        return SlideTransition(
          position: offset,
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: _showTerminal
          ? TerminalPanel(
              key: ValueKey('terminal-${controller.activeContainerId}'),
              session: controller.terminal,
              distroId: controller.activeProfile.id,
              name:
                  '${controller.activeProfile.shortName} · ${controller.displayConfig.desktopEnvironment.label}',
              active: widget.active,
              canStart: !controller.busy,
              home: _terminalHome,
              onHomeChanged: (v) => setState(() => _terminalHome = v),
              runningTerminalsAction: RunningTerminalsActionButton(
                controller: controller,
                onSelectContainer: (id) async {
                  await controller.switchToContainer(id);
                  if (mounted) {
                    setState(() {
                      _logsVisible = false;
                      _terminalHome = false;
                    });
                  }
                },
              ),
              showLogs: () {
                setState(() => _logsVisible = true);
                _follow();
              },
              onRunQuickCommand: (cmd, asRoot) {
                setState(() {
                  _terminalHome = true;
                  _logsVisible = true;
                });
                _follow();
                _run(cmd, asRoot);
              },
            )
          : KeyedSubtree(
              key: const ValueKey('console-logs'),
              child: _buildLogsView(context),
            ),
    );
  }

  Widget _buildLogsView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final logs = controller.logs;
    final lines = _query.isEmpty
        ? logs
        : logs.where((line) => line.toLowerCase().contains(_query)).toList();
    final profile = controller.activeProfile;
    final installed = controller.snapshot.distroInstalled;
    final enabled = installed && !controller.busy && !controller.isInstalling;
    final (packages, packageCommand) = profile.listPackagesCommand;
    final shortcuts = [
      (Icons.info_outline_rounded, 'Kernel', 'uname -a'),
      (Icons.storage_rounded, 'Storage', 'df -h'),
      (Icons.memory_rounded, 'Memory', 'free -h'),
      (Icons.inventory_2_outlined, packages, packageCommand),
    ];

    final canLeaveLogs = widget.active &&
        (_searching || (installed && !controller.isInstalling && _logsVisible));
    return PopScope(
        canPop: !canLeaveLogs,
        onPopInvokedWithResult: (popped, result) {
          if (popped || !canLeaveLogs) return;
          if (_searching) {
            _latest();
          } else {
            setState(() => _logsVisible = false);
          }
        },
        child: Scaffold(
          appBar: AppBar(
            leading: installed && !controller.isInstalling
                ? IconButton(
                    tooltip: 'Console home',
                    onPressed: () {
                      if (_searching) _latest();
                      setState(() => _logsVisible = false);
                    },
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                : null,
            titleSpacing: installed && !controller.isInstalling ? 0 : 12,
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
                      key: const ValueKey('log-search-bar'),
                      height: 42,
                      padding: const EdgeInsets.only(left: 12, right: 8),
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
                              focusNode: _searchFocus,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: scheme.onSurface),
                              decoration: InputDecoration(
                                hintText: 'Search logs',
                                hintStyle: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 8),
                              ),
                              onChanged: (text) {
                                setState(
                                    () => _query = text.trim().toLowerCase());
                                if (_scroll.hasClients) _scroll.jumpTo(0);
                              },
                            ),
                          ),
                          if (_query.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: lines.isEmpty
                                    ? scheme.errorContainer
                                    : scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${lines.length}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: lines.isEmpty
                                          ? scheme.onErrorContainer
                                          : scheme.onPrimaryContainer,
                                    ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : Text(
                      installed && !controller.isInstalling
                          ? 'Logs'
                          : 'Console',
                      key: const ValueKey('log-title'),
                    ),
            ),
            actions: [
              IconButton(
                tooltip: _searching ? 'Close search' : 'Search logs',
                icon: Icon(
                    _searching ? Icons.close_rounded : Icons.search_rounded),
                onPressed: _searching
                    ? _latest
                    : logs.isEmpty
                        ? null
                        : () => setState(() => _searching = true),
              ),
              IconButton(
                tooltip: _query.isEmpty ? 'Copy logs' : 'Copy matches',
                icon: const Icon(Icons.copy_rounded, size: 21),
                onPressed: lines.isEmpty ? null : () => _copy(lines),
              ),
              if (!_searching)
                IconButton(
                  tooltip: 'Clear logs',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: logs.isEmpty
                      ? null
                      : () {
                          _latest();
                          controller.clearLogs();
                        },
                ),
              if (!_searching && installed && !controller.isInstalling)
                ConsoleSwitch(
                    label: 'Terminal',
                    onPressed: () => setState(() => _logsVisible = false)),
            ],
          ),
          body: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxHeight < 320 ||
                (constraints.maxHeight < 440 &&
                    MediaQuery.textScalerOf(context).scale(14) > 18);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                  AppLayout.gutter,
                  compact ? 0 : AppLayout.pageTop,
                  AppLayout.gutter,
                  compact ? 4 : 14),
              child: Column(children: [
                Expanded(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      if (!compact) ...[
                        DesktopHeader(
                          controller: controller,
                          subtitle: _query.isEmpty
                              ? '${lines.length} ${lines.length == 1 ? "line" : "lines"}'
                              : '${lines.length} ${lines.length == 1 ? "match" : "matches"}',
                        ),
                        Divider(height: 1, color: scheme.subtleBorder),
                      ],
                      AnimatedSwitcher(
                        duration: AppMotion.duration(
                          context,
                          const Duration(milliseconds: 200),
                        ),
                        transitionBuilder: (child, animation) => SizeTransition(
                          sizeFactor: animation,
                          alignment: Alignment.topCenter,
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        ),
                        child: controller.shellCommandRunning
                            ? Padding(
                                key: const ValueKey('shell-running'),
                                padding:
                                    const EdgeInsets.fromLTRB(10, 6, 10, 4),
                                child: Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 4, 4, 4),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: scheme.subtleBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      ExpressiveLoadingIndicator(
                                        size: 16,
                                        color: scheme.primary,
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          controller.installingPackageName !=
                                                  null
                                              ? 'Installing ${controller.installingPackageName}'
                                              : 'Running command',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: scheme.onSurface,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Material(
                                        color:
                                            scheme.error.withValues(alpha: 0.14),
                                        shape: const StadiumBorder(),
                                        child: InkWell(
                                          customBorder: const StadiumBorder(),
                                          onTap: () {
                                            HapticFeedback.mediumImpact();
                                            controller.cancelShellCommand();
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.close_rounded,
                                                  size: 14,
                                                  color: scheme.error,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Cancel',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: scheme.error,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      Expanded(
                          child: Stack(children: [
                        Positioned.fill(
                            child: lines.isEmpty
                                ? _EmptyOutput(
                                    filtered: _query.isNotEmpty,
                                    installed: installed)
                                : NotificationListener<
                                    ScrollUpdateNotification>(
                                    onNotification: (event) {
                                      if (event.depth == 0 &&
                                          event.dragDetails != null &&
                                          !_searching) {
                                        final nearEnd =
                                            event.metrics.extentAfter < 24;
                                        if (_following != nearEnd) {
                                          setState(() => _following = nearEnd);
                                        }
                                      }
                                      return false;
                                    },
                                    child: ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 10, 14, 16),
                                      controller: _scroll,
                                      itemCount: lines.length,
                                      itemBuilder: (_, index) =>
                                          _LogLine(lines[index]),
                                    ),
                                  )),
                        if (!_following && !_searching && lines.isNotEmpty)
                          Positioned(
                            bottom: 10,
                            right: 12,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  shape: const StadiumBorder()),
                              onPressed: _latest,
                              icon: const Icon(Icons.arrow_downward_rounded,
                                  size: 16),
                              label: const Text('Latest'),
                            ),
                          ),
                      ])),
                    ]),
                  ),
                ),
                if (installed && !compact && !_searching) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    for (final (icon, label, command) in shortcuts) ...[
                      if (command != shortcuts.first.$3)
                        const SizedBox(width: 8),
                      Expanded(
                          child: Tooltip(
                        message: command,
                        child: TextButton(
                          onPressed: enabled ? () => _run(command) : null,
                          style: TextButton.styleFrom(
                            backgroundColor: scheme.surfaceContainerLow,
                            padding: const EdgeInsets.symmetric(
                                vertical: 9, horizontal: 4),
                            shape: const RoundedRectangleBorder(
                                borderRadius: AppLayout.control),
                          ),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, size: 19),
                            const SizedBox(height: 4),
                            FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium)),
                          ]),
                        ),
                      )),
                    ],
                  ]),
                ],
                if (!_searching) ...[
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: AppLayout.card,
                      border: Border.all(color: scheme.subtleBorder),
                    ),
                    padding: const EdgeInsets.fromLTRB(8, 5, 6, 5),
                    child: Row(children: [
                      IconBadge(
                        icon: Icons.terminal_rounded,
                        color: enabled ? scheme.primary : scheme.outline,
                      ),
                      const SizedBox(width: AppLayout.gridGap),
                      Expanded(
                          child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        enabled: enabled,
                        autocorrect: false,
                        enableSuggestions: false,
                        smartQuotesType: SmartQuotesType.disabled,
                        smartDashesType: SmartDashesType.disabled,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _run(),
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 14),
                        decoration: InputDecoration(
                          hintText: installed
                              ? 'Run a command'
                              : 'Install ${profile.shortName} first',
                          hintStyle: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      )),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _input,
                        builder: (_, value, __) => IconButton.filled(
                          tooltip: 'Run command',
                          onPressed: enabled && value.text.trim().isNotEmpty
                              ? () => _run()
                              : null,
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                      ),
                    ]),
                  ),
                ],
              ]),
            );
          }),
        ));
  }
}

class _EmptyOutput extends StatelessWidget {
  const _EmptyOutput({required this.filtered, required this.installed});
  final bool filtered;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
        child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircleAvatar(
            radius: 28,
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: Icon(
                filtered ? Icons.search_off_rounded : Icons.terminal_rounded,
                size: 28)),
        AppLayout.cardGap,
        Text(filtered ? 'No matches' : 'No output yet',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Text(
            filtered
                ? 'Try another search.'
                : installed
                    ? 'Run a command or choose a shortcut below.'
                    : 'Installation and session logs will appear here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
      ]),
    ));
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine(this.line);
  final String line;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lower = line.toLowerCase();
    final command = line.startsWith(r'$ ');
    var color = scheme.onSurface;
    if (command) {
      color = scheme.primary;
    } else if (lower.contains('[error]') ||
        lower.startsWith('[exit ') ||
        lower.contains('failed') ||
        lower.contains('aborted') ||
        lower.contains('cannot link')) {
      color = scheme.error;
    } else if (lower.contains('warning')) {
      color = scheme.warning;
    } else if (lower == '[done]' ||
        lower.contains('complete') ||
        lower.contains('socket ready') ||
        lower.contains('already installed') ||
        lower.startsWith('started ')) {
      color = scheme.success;
    } else if (line.startsWith('[') && !line.startsWith('[console]')) {
      color = scheme.tertiary;
    }
    return Container(
      decoration: command
          ? BoxDecoration(
              color: scheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12))
          : null,
      margin: EdgeInsets.symmetric(vertical: command ? 6 : 0),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: command ? 8 : 2),
      child: SelectableText(
          line.startsWith('[console] ')
              ? line.substring('[console] '.length)
              : line,
          style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              height: 1.5,
              fontWeight: command ? FontWeight.w700 : FontWeight.w400,
              color: color)),
    );
  }
}
