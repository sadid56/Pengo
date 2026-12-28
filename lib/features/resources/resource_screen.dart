import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/system_stats.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/resources/widgets/device_card.dart';
import 'package:linux_mobile/features/resources/widgets/installed_distros_card.dart';
import 'package:linux_mobile/features/resources/widgets/overview_section.dart';
import 'package:linux_mobile/features/resources/widgets/resource_card.dart';

class ResourceScreen extends StatefulWidget {
  const ResourceScreen({
    super.key,
    required this.controller,
    this.active = false,
  });

  final LinuxController controller;
  final bool active;

  @override
  State<ResourceScreen> createState() => _ResourceScreenState();
}

class _ResourceScreenState extends State<ResourceScreen>
    with AutomaticKeepAliveClientMixin<ResourceScreen>, WidgetsBindingObserver {
  SystemStats? _stats;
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
        _error = null;
        _updatedAt = DateTime.now();
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? 'Could not read system stats');
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not read system stats');
    } finally {
      _polling = false;
    }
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
    if (confirmed == true) {
      await widget.controller.removeDistro(id);
      await _refresh();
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
              const SizedBox(height: 12),
            ],
            if (stats == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              OverviewSection(stats: stats),
              AppLayout.cardGap,
              DeviceCard(stats: stats),
              AppLayout.cardGap,
              ContainerCard(stats: stats),
              AppLayout.cardGap,
              InstalledDistrosCard(
                stats: stats,
                removingDistroId: widget.controller.removingDistroId,
                onRemove: (profile) => _confirmRemoveDistro(profile,
                    stats.linux.running && stats.linux.containerId == profile),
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
