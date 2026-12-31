import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';

Future<void> confirmResetDistro(
  BuildContext context,
  LinuxController controller,
) async {
  final scheme = Theme.of(context).colorScheme;
  final name = controller.activeProfile.name;
  final deLabel = controller.displayConfig.desktopEnvironment.label;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Remove $name · $deLabel?'),
      content: Text(
        'This deletes the installed $deLabel root filesystem and all files inside the $name container.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Removing $name…'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Deleting container files. This may take a few seconds.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            ExpressiveWavyLinearProgressBar(
              color: Theme.of(context).colorScheme.error,
            ),
          ],
        ),
      ),
    ),
  );
  await controller.removeActiveDistro();
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(controller.errorMessage ?? '$name removed')),
  );
}
