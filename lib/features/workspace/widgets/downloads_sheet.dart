import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/design.dart';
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
                    Expanded(
                      child: Text(
                        controller.hasActiveDownloads
                            ? 'Downloading'
                            : 'Downloads',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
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
                const SizedBox(height: 14),
                if (jobs.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 28,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.5),
                      borderRadius: AppLayout.card,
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
                            if (i > 0) const SizedBox(height: 12),
                            _DownloadJobRow(
                              job: jobs[i],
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
    required this.onCancel,
    this.onOpen,
  });

  final DownloadJob job;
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
    final row = Flex(
      direction: stacked ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment:
          stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isActive)
          SizedBox.square(
            dimension: 52,
            child: job.progress > 0
                ? ExpressiveWavyCircularProgress(
                    value: job.progress,
                    size: 52,
                    strokeWidth: 3.0,
                    amplitude: 1.2,
                    waves: 10,
                    color: scheme.primary,
                    child: DistroLogo(
                      distroId: job.distroId,
                      size: 36,
                      circular: true,
                    ),
                  )
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      ExpressiveLoadingIndicator(
                        size: 50,
                        color: scheme.primary.withValues(alpha: 0.25),
                      ),
                      DistroLogo(
                        distroId: job.distroId,
                        size: 36,
                        circular: true,
                      ),
                    ],
                  ),
          )
        else
          DistroLogo(distroId: job.distroId, size: 44),
        SizedBox(width: 14, height: stacked ? 8 : 0),
        Flexible(
          fit: stacked ? FlexFit.loose : FlexFit.tight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                job.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isActive && job.message.isNotEmpty ? job.message : statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isFailed
                        ? scheme.error
                        : isCompleted
                            ? scheme.success
                            : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: 12, height: stacked ? 8 : 0),
        if (isActive || isQueued)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: const StadiumBorder(),
              foregroundColor: scheme.primary,
              side: BorderSide(color: scheme.outline),
            ),
            onPressed: onCancel,
            child: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          )
        else if (isCompleted)
          Icon(Icons.check_circle_rounded, color: scheme.success, size: 22)
        else
          Icon(Icons.error_rounded, color: scheme.error, size: 22),
      ],
    );
    if (onOpen == null) return row;
    return Material(
      color: Colors.transparent,
      borderRadius: AppLayout.control,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: row,
        ),
      ),
    );
  }
}
