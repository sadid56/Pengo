import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/design_system/sections.dart';

class EnvironmentCard extends StatelessWidget {
  const EnvironmentCard({
    super.key,
    required this.snapshot,
    required this.onOpenSettings,
  });

  final RuntimeSnapshot snapshot;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _EnvRow(
          icon: Icons.memory_rounded,
          title: 'ARM64 runtime',
          subtitle: snapshot.binariesReady
              ? 'PRoot & BusyBox ready (${snapshot.archAbi})'
              : 'Missing native binaries',
          ok: snapshot.binariesReady,
          isFirst: true,
        ),
        const SizedBox(height: 3),
        _EnvRow(
          icon: Icons.monitor_rounded,
          title: snapshot.externalDisplayConnected
              ? 'External display connected'
              : 'Embedded X11',
          subtitle: snapshot.externalDisplayConnected
              ? 'Auto landscape · native 100% scaling active'
              : (snapshot.x11Installed
                  ? 'Ready for native or PRoot sessions'
                  : 'Missing ARM64 X11 library'),
          ok: snapshot.x11Installed,
        ),
        const SizedBox(height: 3),
        _EnvRow(
          icon: snapshot.adrenoGpu ? Icons.bolt_rounded : Icons.memory_outlined,
          title: 'Graphics',
          subtitle: !(snapshot.binariesReady && snapshot.x11Installed)
              ? 'Renderer unavailable'
              : (snapshot.adrenoGpu
                  ? 'Adreno GPU · Turnip + Zink ready'
                  : 'Software renderer · CPU (llvmpipe)'),
          ok: snapshot.binariesReady && snapshot.x11Installed,
          onTap: onOpenSettings,
          isLast: true,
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
    this.isFirst = false,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool? ok;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = ok == true
        ? scheme.success
        : ok == false
            ? scheme.error
            : scheme.onSurfaceVariant;
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: AppActionRow(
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
      ),
    );
  }
}
