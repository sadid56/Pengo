import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';

Future<void> showSudoPasswordDialog(
  BuildContext context,
  LinuxController controller,
) async {
  final result = await showDialog<String?>(
    context: context,
    builder: (_) => _SudoPasswordDialog(
      hasExisting: controller.snapshot.sudoPasswordSet,
    ),
  );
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

class _SudoPasswordDialog extends StatefulWidget {
  const _SudoPasswordDialog({required this.hasExisting});

  final bool hasExisting;

  @override
  State<_SudoPasswordDialog> createState() => _SudoPasswordDialogState();
}

class _SudoPasswordDialogState extends State<_SudoPasswordDialog> {
  final _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.hasExisting ? 'Change sudo password' : 'Set sudo password',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Used when running sudo commands inside desktop terminals. Leave empty for passwordless sudo.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _textController,
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) =>
                Navigator.pop(context, _textController.text.trim()),
            decoration: const InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        if (widget.hasExisting)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _textController.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
