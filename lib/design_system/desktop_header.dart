import 'package:pengo/design_system/sections.dart';
import 'package:pengo/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

class DesktopHeader extends StatelessWidget {
  const DesktopHeader(
      {super.key, required this.controller, required this.subtitle});
  final LinuxController controller;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = controller.activeProfile;
    final running = controller.snapshot.sessionRunning;
    final status = controller.stoppingDesktop
        ? 'Stopping'
        : controller.startingDesktop
            ? 'Starting'
            : controller.isInstalling
                ? 'Installing'
                : running
                    ? 'Running'
                    : controller.snapshot.distroInstalled
                        ? 'Ready'
                        : 'Not installed';
    final color = running ? scheme.success : scheme.onSurfaceVariant;
    final title =
        '${profile.shortName} · ${controller.displayConfig.desktopEnvironment.label}';
    final switchDuration = AppMotion.duration(context, AppLayout.transition);

    final stacked = MediaQuery.textScalerOf(context).scale(14) > 17 ||
        MediaQuery.sizeOf(context).width < 380;
    final badge = StatusPill(label: status, color: color);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        AnimatedSwitcher(
          duration: switchDuration,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.86, end: 1.0).animate(anim),
              child: child,
            ),
          ),
          child: DistroLogo(
            key: ValueKey(profile.id),
            distroId: profile.id,
            size: 38,
          ),
        ),
        const SizedBox(width: AppLayout.gridGap),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedSwitcher(
            duration: switchDuration,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, if (current != null) current],
            ),
            child: Text(
              title,
              key: ValueKey(title),
              maxLines: stacked ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          if (stacked) ...[const SizedBox(height: 6), badge],
        ])),
        if (!stacked) ...[const SizedBox(width: 8), badge],
      ]),
    );
  }
}
