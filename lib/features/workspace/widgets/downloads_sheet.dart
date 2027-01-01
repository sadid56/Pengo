import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

Future<void> showDownloadsSheet(
  BuildContext context,
  LinuxController controller,
) {
  return showModalBottomSheet<void>(
    sheetAnimationStyle: AppMotion.sheet(context),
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
      listenable: controller.downloadChanges,
      builder: (context, _) {
        final jobs = controller.downloadQueue;
        final hasFinished = jobs.any((j) =>
            j.status == DownloadJobStatus.completed ||
            j.status == DownloadJobStatus.failed);
        final activeCount = jobs
            .where((j) =>
                j.status == DownloadJobStatus.active ||
                j.status == DownloadJobStatus.queued)
            .length;

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBadge(
                      icon: controller.hasActiveDownloads
                          ? Icons.downloading_rounded
                          : Icons.download_done_rounded,
                      color: controller.hasActiveDownloads
                          ? scheme.primary
                          : scheme.success,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.hasActiveDownloads
                                ? 'Downloading'
                                : 'Downloads',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          Text(
                            jobs.isEmpty
                                ? 'No active downloads'
                                : activeCount > 0
                                    ? (activeCount == 1
                                        ? '1 setup in progress'
                                        : '$activeCount setups in progress')
                                    : 'Tap a ready desktop to open',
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
                  ],
                ),
                const SizedBox(height: 16),
                if (jobs.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 28,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.download_done_rounded,
                          size: 30,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No active downloads',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Select any distro and tap Install to start downloading.',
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
                            _DownloadJobRow(
                              job: jobs[i],
                              isFirst: i == 0,
                              isLast: i == jobs.length - 1,
                              onOpen: jobs[i].status ==
                                      DownloadJobStatus.completed
                                  ? () async {
                                      HapticFeedback.selectionClick();
                                      final id = jobs[i].containerId;
                                      Navigator.pop(context);
                                      await controller.switchToContainer(id);
                                    }
                                  : null,
                              onCancel: () async {
                                final job = jobs[i];
                                if (controller.isCancelling(job.containerId)) {
                                  return;
                                }
                                final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                          title: Text(
                                              'Cancel ${job.displayName} setup?'),
                                          content: const Text(
                                              'Setup will stop and downloaded files may be removed.'),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, false),
                                                child:
                                                    const Text('Keep going')),
                                            FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child:
                                                    const Text('Cancel setup')),
                                          ],
                                        ));
                                if (confirmed != true ||
                                    !context.mounted ||
                                    controller
                                            .downloadJobFor(job.containerId) !=
                                        job) {
                                  return;
                                }
                                HapticFeedback.mediumImpact();
                                final ok = await controller
                                    .cancelDownload(job.containerId);
                                final error = controller.errorMessage;
                                if (!ok && context.mounted && error != null) {
                                  await showDialog<void>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                              title: const Text(
                                                  'Could not cancel setup'),
                                              content: Text(error),
                                              actions: [
                                                TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx),
                                                    child: const Text('OK'))
                                              ]));
                                }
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

class _DownloadJobRow extends StatelessWidget {
  const _DownloadJobRow({
    required this.job,
    required this.isFirst,
    required this.isLast,
    required this.onCancel,
    this.onOpen,
  });

  final DownloadJob job;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onCancel;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final isActive = job.status == DownloadJobStatus.active;
    final isQueued = job.status == DownloadJobStatus.queued;
    final isCompleted = job.status == DownloadJobStatus.completed;
    final isFailed = job.status == DownloadJobStatus.failed;
    final pct = (job.progress * 100).round();

    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    final statusColor = isFailed
        ? scheme.error
        : isCompleted
            ? scheme.success
            : isActive
                ? scheme.primary
                : scheme.onSurfaceVariant;

    final statusText = switch (job.status) {
      DownloadJobStatus.active => switch (job.stage) {
          DistroInstallState.downloading =>
            job.progress > 0 ? 'Downloading $pct%…' : 'Downloading…',
          DistroInstallState.extracting => 'Extracting…',
          DistroInstallState.bootstrapping => 'Setting up…',
          _ => 'Preparing…',
        },
      DownloadJobStatus.queued => 'Queued…',
      DownloadJobStatus.completed => 'Ready to use',
      DownloadJobStatus.failed => job.message,
    };

    final stacked = MediaQuery.textScalerOf(context).scale(14) > 22;

    return Material(
      color: isActive
          ? scheme.surfaceContainerHighest
          : scheme.surfaceContainerHigh.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment:
                stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isActive)
                SizedBox.square(
                  dimension: 44,
                  child: job.progress > 0
                      ? ExpressiveWavyCircularProgress(
                          value: job.progress,
                          size: 44,
                          strokeWidth: 2.8,
                          amplitude: 1.0,
                          waves: 10,
                          color: scheme.primary,
                          child: DistroLogo(
                            distroId: job.distroId,
                            size: 30,
                            circular: true,
                          ),
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            ExpressiveLoadingIndicator(
                              size: 42,
                              color: scheme.primary.withValues(alpha: 0.25),
                            ),
                            DistroLogo(
                              distroId: job.distroId,
                              size: 30,
                              circular: true,
                            ),
                          ],
                        ),
                )
              else
                DistroLogo(distroId: job.distroId, size: 40),
              SizedBox(width: 12, height: stacked ? 8 : 0),
              Flexible(
                fit: stacked ? FlexFit.loose : FlexFit.tight,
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
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            isActive && job.message.isNotEmpty
                                ? job.message
                                : statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isFailed
                                  ? scheme.error
                                  : isCompleted
                                      ? scheme.success
                                      : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: 10, height: stacked ? 8 : 0),
              if (isActive || isQueued)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: const StadiumBorder(),
                    foregroundColor: scheme.error,
                    side: BorderSide(
                      color: scheme.error.withValues(alpha: 0.45),
                    ),
                  ),
                  onPressed: onCancel,
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                )
              else if (isCompleted)
                Icon(Icons.check_circle_rounded,
                    color: scheme.success, size: 22)
              else
                Icon(Icons.error_rounded, color: scheme.error, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
