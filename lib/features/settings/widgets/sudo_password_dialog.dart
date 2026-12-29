import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';

Future<void> showSudoPasswordDialog(
  BuildContext context,
  LinuxController controller,
) async {
  final hasExisting = controller.snapshot.sudoPasswordSet;
  final textController = TextEditingController();
  final result = await showDialog<String?>(
    context: context,
    builder: (dialog) {
      return AlertDialog(
        title: Text(hasExisting ? 'Change sudo password' : 'Set sudo password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Used when running sudo commands inside desktop terminals. Leave empty for passwordless sudo.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          if (hasExisting)
            TextButton(
              onPressed: () => Navigator.pop(dialog, ''),
              child: const Text('Clear'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, textController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
  textController.dispose();
  if (result == null) return;
  HapticFeedback.selectionClick();
  await controller.setSudoPassword(result.isEmpty ? null : result);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        result.isEmpty
            ? 'Passwordless sudo enabled'
            : 'Desktop sudo password saved',
      ),
    ),
  );
}
