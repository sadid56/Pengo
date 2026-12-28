import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/design_system/sections.dart';

class EnvironmentCard extends StatelessWidget {
  const EnvironmentCard({
    super.key,
    required this.snapshot,
    required this.onOpenDisplay,
    required this.onOpenBatterySettings,
  });

  final RuntimeSnapshot snapshot;
  final VoidCallback onOpenDisplay;
  final VoidCallback onOpenBatterySettings;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      children: [
        _EnvRow(
          icon: Icons.memory_rounded,
          title: 'ARM64 runtime',
          subtitle: snapshot.binariesReady
              ? 'PRoot & BusyBox ready (${snapshot.archAbi})'
              : 'Missing native binaries',
          ok: snapshot.binariesReady,
        ),
        const SectionDivider(),
        _EnvRow(
          icon: Icons.monitor_rounded,
          title: 'Embedded X11',
          subtitle: snapshot.x11Installed
              ? 'Ready for native or PRoot sessions'
              : 'Missing ARM64 X11 library',
          ok: snapshot.x11Installed,
          onTap: snapshot.x11Installed ? onOpenDisplay : null,
        ),
        const SectionDivider(),
        _EnvRow(
          icon: Icons.battery_saver_rounded,
          title: AppCopy.backgroundTitle,
          subtitle: AppCopy.backgroundHint,
          ok: null,
          onTap: onOpenBatterySettings,
        ),
      ],
    );
  }
}

class _EnvRow extends StatelessWidget {
  const _EnvRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool? ok;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = ok == true
        ? scheme.success
        : ok == false
            ? scheme.error
            : scheme.onSurfaceVariant;

    return AppActionRow(
      title: title,
      subtitle: subtitle,
      icon: icon,
      iconColor: scheme.primary,
      onTap: onTap,
      trailing: Icon(
        ok == true
            ? Icons.check_circle_rounded
            : ok == false
                ? Icons.error_rounded
                : Icons.chevron_right_rounded,
        size: 18,
        color: color,
      ),
    );
  }
}
