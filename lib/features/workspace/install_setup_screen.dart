import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

final _validUser = RegExp(r'^[a-z_][a-z0-9_-]{0,31}$');

Future<bool> openInstallSetupPage(
  BuildContext context,
  LinuxController controller,
) async {
  final result = await showModalBottomSheet<bool>(
    sheetAnimationStyle: AppMotion.sheet(context),
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => InstallSetupScreen(controller: controller),
  );
  return result == true;
}

class InstallSetupScreen extends StatefulWidget {
  const InstallSetupScreen({super.key, required this.controller});

  final LinuxController controller;

  @override
  State<InstallSetupScreen> createState() => _InstallSetupScreenState();
}

class _InstallSetupScreenState extends State<InstallSetupScreen> {
  late final TextEditingController _userCtrl;
  final _passCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _saving = false;
  String? _userError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _userCtrl = TextEditingController(
      text: widget.controller.snapshot.username,
    );
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  String get _normalizedUser {
    final raw = _userCtrl.text.trim().toLowerCase();
    return raw.isEmpty ? 'mobile' : raw;
  }

  Future<void> _continue() async {
    if (_saving) return;
    final name = _normalizedUser;
    if (!_validUser.hasMatch(name) || name == 'root') {
      setState(() {
        _userError =
            'Start with a letter or _. Use up to 32 letters, digits, _ or -. The name root is reserved.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    HapticFeedback.mediumImpact();
    final pw = _passCtrl.text.trim();
    final error = await widget.controller.setLinuxAccount(
      username: name,
      password: pw.isEmpty ? null : pw,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _saveError = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final profile = controller.activeProfile;
    final de = controller.displayConfig.desktopEnvironment;
    final snapshot = controller.snapshot;
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final previewUser = _normalizedUser;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppLayout.gutter,
          4,
          AppLayout.gutter,
          20 + bottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DistroLogo(distroId: profile.id, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Set up ${profile.name}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${de.label} · ${profile.versionLabel} · ${snapshot.archAbi}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _userCtrl,
              enabled: !_saving,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _userError = null),
              decoration: InputDecoration(
                labelText: 'Username',
                hintText: 'mobile',
                errorText: _userError,
                errorMaxLines: 6,
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 6),
            _FieldHint(text: 'Home directory: /home/$previewUser'),
            const SizedBox(height: 16),
            TextField(
              controller: _passCtrl,
              enabled: !_saving,
              obscureText: _obscurePass,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _continue(),
              decoration: InputDecoration(
                labelText: 'Sudo password (optional)',
                hintText: 'Leave empty for passwordless sudo',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                  icon: Icon(
                    _obscurePass
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  tooltip: _obscurePass ? 'Show password' : 'Hide password',
                ),
              ),
            ),
            const SizedBox(height: 6),
            const _FieldHint(
              text: 'Used for sudo commands inside desktop terminals',
            ),
            if (_saveError != null)
              Semantics(
                  liveRegion: true,
                  child:
                      Text(_saveError!, style: TextStyle(color: scheme.error))),
            const SizedBox(height: 22),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    disabledBackgroundColor:
                        scheme.primary.withValues(alpha: 0.72),
                    disabledForegroundColor: scheme.onPrimary,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _saving ? null : _continue,
                  icon: _saving
                      ? ExpressiveLoadingIndicator(
                          size: 18,
                          color: scheme.onPrimary,
                        )
                      : const Icon(Icons.download_rounded),
                  label: Text(
                    _saving ? 'Starting…' : 'Continue',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    shape: const StadiumBorder(),
                  ),
                  onPressed:
                      _saving ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldHint extends StatelessWidget {
  const _FieldHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
