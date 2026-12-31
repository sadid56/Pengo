import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

final _validUser = RegExp(r'^[a-z_][a-z0-9_-]{0,31}$');

Future<bool> openInstallSetupPage(
  BuildContext context,
  LinuxController controller,
) async {
  final result = await showModalBottomSheet<bool>(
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
    final name = _userCtrl.text.trim().toLowerCase();
    if (!_validUser.hasMatch(name) || name == 'root') {
      setState(() {
        _userError = 'Use lowercase letters, digits, _ or - (not root)';
      });
      return;
    }
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    final pw = _passCtrl.text.trim();
    await widget.controller.setLinuxAccount(
      username: name,
      password: pw.isEmpty ? null : pw,
    );
    if (!mounted) return;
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
    final brand = DistroLogo.brandColorFor(profile.id);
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
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _userError = null),
              decoration: InputDecoration(
                labelText: 'Username',
                hintText: 'mobile',
                helperText: 'Home directory: /home/$previewUser',
                errorText: _userError,
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passCtrl,
              obscureText: _obscurePass,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _continue(),
              decoration: InputDecoration(
                labelText: 'Sudo password (optional)',
                hintText: 'Leave empty for passwordless sudo',
                helperText: 'Used for sudo commands inside desktop terminals',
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
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SetupChip(
                  icon: Icons.folder_shared_rounded,
                  label: controller.displayConfig.shareStorage
                      ? '~/Android shared'
                      : 'Isolated storage',
                ),
                _SetupChip(
                  icon: Icons.memory_rounded,
                  label: snapshot.adrenoGpu &&
                          controller.displayConfig.gpuAcceleration
                      ? 'Adreno GPU'
                      : 'Software rendering',
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    shape: const StadiumBorder(),
                  ),
                  onPressed:
                      _saving ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppLayout.gridGap),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: brand,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: brand.withValues(alpha: 0.72),
                      disabledForegroundColor: Colors.white,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _saving ? null : _continue,
                    icon: _saving
                        ? const ExpressiveLoadingIndicator(
                            size: 20,
                            color: Colors.white,
                          )
                        : const Icon(Icons.download_rounded),
                    label: Text(
                      _saving ? 'Starting…' : 'Continue',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupChip extends StatelessWidget {
  const _SetupChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.subtleBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
