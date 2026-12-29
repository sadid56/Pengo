import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/features/workspace/widgets/desktop_preview.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_landscape.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

final _validUser = RegExp(r'^[a-z_][a-z0-9_-]{0,31}$');

Future<bool> openInstallSetupPage(
  BuildContext context,
  LinuxController controller,
) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => InstallSetupScreen(controller: controller),
    ),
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

    return Scaffold(
      appBar: AppBar(
        title: Text('Set up ${profile.name}'),
      ),
      body: ListView(
        padding: AppLayout.page,
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: DistroBanner(
              distroId: profile.id,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    DistroLogo(distroId: profile.id, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${de.label} · ${profile.versionLabel}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: brand.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${snapshot.archAbi} · Pre-built image',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.brandInk(brand),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    DesktopPreview(desktop: de),
                  ],
                ),
              ),
            ),
          ),
          AppLayout.sectionGap,
          const SectionHeading('Linux account'),
          SectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: TextField(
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
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SectionDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePass,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _continue(),
                  decoration: InputDecoration(
                    labelText: 'Sudo password (optional)',
                    hintText: 'Leave empty for passwordless sudo',
                    helperText:
                        'Used when running sudo commands inside desktop terminals',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePass = !_obscurePass),
                      icon: Icon(
                        _obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      tooltip: _obscurePass ? 'Show password' : 'Hide password',
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
          AppLayout.sectionGap,
          const SectionHeading('Configuration'),
          SectionCard(
            children: [
              AppActionRow(
                icon: Icons.desktop_windows_rounded,
                iconColor: brand,
                title: 'Desktop environment',
                subtitle: '${profile.name} · ${de.label}',
                trailing: const SizedBox.shrink(),
              ),
              const SectionDivider(),
              AppActionRow(
                icon: Icons.folder_shared_rounded,
                iconColor: scheme.secondary,
                title: 'Storage & files',
                subtitle: controller.displayConfig.shareStorage
                    ? '/home/$previewUser with ~/Android shared folder'
                    : '/home/$previewUser (isolated container storage)',
                trailing: const SizedBox.shrink(),
              ),
              const SectionDivider(),
              AppActionRow(
                icon: Icons.memory_rounded,
                iconColor: scheme.tertiary,
                title: 'Display & graphics',
                subtitle: snapshot.adrenoGpu &&
                        controller.displayConfig.gpuAcceleration
                    ? 'Embedded X11 · Adreno GPU (Turnip + Zink)'
                    : 'Embedded X11 · CPU software rendering',
                trailing: const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: brand,
              foregroundColor: Colors.white,
              disabledBackgroundColor: brand.withValues(alpha: 0.72),
              disabledForegroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            onPressed: _saving ? null : _continue,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
            label: Text(
              _saving ? 'Starting…' : 'Continue',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}
