import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

Future<void> showDownloadsSheet(
  BuildContext context,
  LinuxController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _DownloadsSheet(controller: controller),
  );
}

class _DownloadsSheet extends StatelessWidget {
  const _DownloadsSheet({required this.controller});

  final LinuxController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final jobs = controller.downloadQueue;
        final hasFinished = jobs.any((j) =>
            j.status == DownloadJobStatus.completed ||
            j.status == DownloadJobStatus.failed);

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBadge(
                      icon: Icons.downloading_rounded,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Downloads',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            controller.hasActiveDownloads
                                ? '${controller.pendingDownloadsCount} in progress'
                                : 'No active downloads',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasFinished)
                      TextButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          controller.clearFinishedDownloads();
                        },
                        child: const Text('Clear'),
                      ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (jobs.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 32,
                    ),
                    decoration: BoxDecoration(
                      color:
                          scheme.surfaceContainerHigh.withValues(alpha: 0.55),
                      borderRadius: AppLayout.card,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.download_done_rounded,
                          size: 32,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No downloads yet',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Select any distro and tap Install to queue a desktop.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          for (var i = 0; i < jobs.length; i++) ...[
                            if (i > 0) const SizedBox(height: 3),
                            _DownloadJobTile(
                              job: jobs[i],
                              isFirst: i == 0,
                              isLast: i == jobs.length - 1,
                              onCancel: () {
                                HapticFeedback.mediumImpact();
                                controller.cancelDownload(jobs[i].containerId);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DownloadJobTile extends StatelessWidget {
  const _DownloadJobTile({
    required this.job,
    required this.isFirst,
    required this.isLast,
    required this.onCancel,
  });

  final DownloadJob job;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    final isActive = job.status == DownloadJobStatus.active;
    final isQueued = job.status == DownloadJobStatus.queued;
    final isCompleted = job.status == DownloadJobStatus.completed;
    final isFailed = job.status == DownloadJobStatus.failed;
    final pct = (job.progress * 100).round();

    final stageLabel = switch (job.stage) {
      DistroInstallState.downloading => 'Downloading',
      DistroInstallState.extracting => 'Extracting',
      DistroInstallState.bootstrapping => 'Setting up',
      DistroInstallState.ready => 'Ready to use',
      DistroInstallState.error => 'Failed',
      _ => 'Queued',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: radius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DistroLogo(
                distroId: job.distroId,
                size: 38,
                highlighted: isActive,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isActive
                          ? (job.progress > 0 ? '$stageLabel · $pct%' : stageLabel)
                          : isQueued
                              ? 'Queued · waiting'
                              : isCompleted
                                  ? 'Ready to use'
                                  : job.message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isFailed
                            ? scheme.error
                            : isCompleted
                                ? scheme.success
                                : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isActive || isQueued)
                IconButton.filledTonal(
                  tooltip: isQueued ? 'Remove from queue' : 'Cancel download',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.error.withValues(alpha: 0.14),
                    foregroundColor: scheme.error,
                  ),
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded, size: 18),
                )
              else if (isCompleted)
                Icon(Icons.check_circle_rounded, color: scheme.success, size: 22)
              else
                Icon(Icons.error_rounded, color: scheme.error, size: 22),
            ],
          ),
          if (isActive) ...[
            const SizedBox(height: 12),
            ExpressiveWavyLinearProgressBar(
              color: scheme.primary,
              value: job.progress > 0 ? job.progress : null,
            ),
            if (job.message.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                job.message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
