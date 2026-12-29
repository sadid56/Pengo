import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';

final _validUser = RegExp(r'^[a-z_][a-z0-9_-]{0,31}$');

Future<bool> showInstallAccountDialog(
  BuildContext context,
  LinuxController controller,
) async {
  final result = await showDialog<({String username, String? password})>(
    context: context,
    builder: (_) => _InstallAccountDialog(
      distroName: controller.activeProfile.name,
      deLabel: controller.displayConfig.desktopEnvironment.label,
      initialUsername: controller.snapshot.username,
    ),
  );
  if (result == null) return false;
  HapticFeedback.selectionClick();
  await controller.setLinuxAccount(
    username: result.username,
    password: result.password,
  );
  return true;
}

class _InstallAccountDialog extends StatefulWidget {
  const _InstallAccountDialog({
    required this.distroName,
    required this.deLabel,
    required this.initialUsername,
  });

  final String distroName;
  final String deLabel;
  final String initialUsername;

  @override
  State<_InstallAccountDialog> createState() => _InstallAccountDialogState();
}

class _InstallAccountDialogState extends State<_InstallAccountDialog> {
  late final TextEditingController _userCtrl;
  final _passCtrl = TextEditingController();
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _userCtrl = TextEditingController(text: widget.initialUsername);
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _userCtrl.text.trim().toLowerCase();
    if (!_validUser.hasMatch(name) || name == 'root') {
      setState(() {
        _errorText = 'Use lowercase letters, digits, _ or - (not root)';
      });
      return;
    }
    final pw = _passCtrl.text.trim();
    Navigator.pop(
      context,
      (username: name, password: pw.isEmpty ? null : pw),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Set up ${widget.distroName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose your Linux username and optional sudo password for ${widget.distroName} · ${widget.deLabel}.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _userCtrl,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: 'Username',
                hintText: 'mobile',
                errorText: _errorText,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Sudo password (optional)',
                hintText: 'Leave empty for passwordless sudo',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
