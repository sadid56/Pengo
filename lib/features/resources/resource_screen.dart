import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/resources/widgets/device_card.dart';
import 'package:pengo/features/resources/widgets/installed_distros_card.dart';
import 'package:pengo/features/resources/widgets/overview_section.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

class ResourceScreen extends StatefulWidget {
  const ResourceScreen({
    super.key,
    required this.controller,
    this.active = false,
    this.onOpenWorkspace,
  });

  final LinuxController controller;
  final bool active;
  final VoidCallback? onOpenWorkspace;

  @override
  State<ResourceScreen> createState() => _ResourceScreenState();
}

class _ResourceScreenState extends State<ResourceScreen>
    with AutomaticKeepAliveClientMixin<ResourceScreen>, WidgetsBindingObserver {
  SystemStats? _stats;
  final _history = <DeviceStats>[];
  String? _error;
  Timer? _timer;
  Timer? _warmup;
  bool _polling = false;
  bool _appResumed = true;
  DateTime? _updatedAt;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _startPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    if (resumed && widget.active) {
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  @override
  void didUpdateWidget(covariant ResourceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && _appResumed) {
      _startPolling();
    } else if (!widget.active && oldWidget.active) {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    super.dispose();
  }

  void _startPolling() {
    _timer?.cancel();
    _refresh();
    _warmup?.cancel();
    _warmup = Timer(const Duration(milliseconds: 400), _refresh);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  void _stopPolling() {
    _timer?.cancel();
    _warmup?.cancel();
    _timer = null;
  }

  Future<void> _refresh() async {
    if (_polling) return;
    _polling = true;
    try {
      final stats = await widget.controller.fetchSystemStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        if (_history.isNotEmpty &&
            _history.last.cpuSource != stats.device.cpuSource) {
          _history.clear();
        }
        _history.add(stats.device);
        if (_history.length > 30) _history.removeAt(0);
        _error = null;
        _updatedAt = DateTime.now();
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      _showError(e.message ?? 'Could not read system stats');
    } catch (_) {
      if (!mounted) return;
      _showError('Could not read system stats');
    } finally {
      _polling = false;
    }
  }

  void _showError(String message) {
    if (_error != message) setState(() => _error = message);
  }

  Future<void> _confirmRemoveDistro(String id, bool sessionRunning) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${desktopDisplayName(id)}?'),
        content: Text(
          sessionRunning
              ? 'This stops the running session and deletes the root filesystem and all files inside it.'
              : 'This deletes the root filesystem and all files inside it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _runRemoveWithProgressDialog(id);
      await _refresh();
    }
  }

  Future<void> _runRemoveWithProgressDialog(String id) async {
    final distro = DistroProfile.byId(id);
    final label = desktopDisplayName(id);
    final navigator = Navigator.of(context, rootNavigator: true);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final scheme = theme.colorScheme;
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Row(
              children: [
                DistroLogo(distroId: distro.id, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Removing $label',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            content: ListenableBuilder(
              listenable: widget.controller.removalProgressVersion,
              builder: (context, _) {
                final deleted = widget.controller.removeDeletedBytes;
                final total = widget.controller.removeTotalBytes;
                final hasTotal = total > 0;
                final fraction =
                    hasTotal ? (deleted / total).clamp(0.0, 1.0) : null;
                final deletedMb = (deleted / (1024 * 1024)).toStringAsFixed(1);
                final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
                final pct = hasTotal ? ((fraction! * 100).round()) : 0;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExpressiveWavyLinearProgressBar(
                      value: fraction,
                      color: scheme.error,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasTotal
                                ? '$deletedMb MB / $totalMb MB deleted'
                                : 'Calculating size...',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (hasTotal)
                          Text(
                            '$pct%',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );

    try {
      await widget.controller.removeDistro(id);
    } finally {
      if (mounted && navigator.canPop()) {
        navigator.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final stats = _stats;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Resources'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: AppLayout.page,
          children: [
            if (_error != null) ...[
              ResourceErrorCard(message: _error!),
              Center(
                  child: TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              )),
              const SizedBox(height: 12),
            ],
            if (stats == null && _error == null)
              const LoadingTiles()
            else if (stats != null) ...[
              OverviewSection(stats: stats),
              AppLayout.cardGap,
              DeviceCard(stats: stats, history: List.unmodifiable(_history)),
              AppLayout.cardGap,
              ContainerCard(stats: stats),
              AppLayout.cardGap,
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => InstalledDistrosCard(
                  stats: stats,
                  removingDistroId: widget.controller.removingDistroId,
                  removeDisabled:
                      widget.controller.isInstalling || widget.controller.busy,
                  onSelect: widget.onOpenWorkspace == null
                      ? null
                      : (id) async {
                          HapticFeedback.selectionClick();
                          await widget.controller.switchToContainer(id);
                          widget.onOpenWorkspace?.call();
                        },
                  onRemove: (profile) => _confirmRemoveDistro(
                    profile,
                    stats.linux.running && stats.linux.containerId == profile,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  _updatedAt == null
                      ? 'Live device metrics'
                      : 'Updated ${_formatTime(_updatedAt!)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    final s = time.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
