import 'package:flutter/foundation.dart';
import 'package:pengo/design_system/sections.dart';
import 'package:pengo/design_system/design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

/// Scroll-linked AppBar title: as the user scrolls down (`progress` 0.0 → 1.0),
/// the page title smoothly glides away while the active distribution + DE
/// rises continuously from the card below and settles into the AppBar.
class ScrollDistroAppBarTitle extends StatelessWidget {
  const ScrollDistroAppBarTitle({
    super.key,
    required this.title,
    required this.controller,
    required this.progress,
  });

  final String title;
  final LinuxController controller;
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = controller.activeProfile;
    final deLabel = controller.displayConfig.desktopEnvironment.label;
    final distroTitle = '${profile.shortName} · $deLabel';
    final motion = AppMotion.of(context);

    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, rawTarget, _) {
        final target = rawTarget.clamp(0.0, 1.0);
        if (!motion) {
          return target >= 0.5
              ? _DistroBarLabel(
                  distroId: profile.id,
                  label: distroTitle,
                  style: theme.textTheme.titleMedium,
                )
              : Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
        }

        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: target),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) {
            // Page title exits during the first half of the transition.
            final outT =
                Curves.easeInCubic.transform((t / 0.55).clamp(0.0, 1.0));
            final titleOpacity = (1.0 - outT).clamp(0.0, 1.0);
            final titleDx = -14.0 * outT;
            final titleDy = -8.0 * outT;

            // Distro + DE rises up from the card during 0.20 -> 1.0 and settles.
            final inRaw = ((t - 0.20) / 0.80).clamp(0.0, 1.0);
            final inT = Curves.easeOutCubic.transform(inRaw);
            final distroOpacity = inT;
            final distroDy = 26.0 * (1.0 - inT);
            final distroScale = 0.88 + (0.12 * inT);

            return ClipRect(
              child: SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (titleOpacity > 0.005)
                      IgnorePointer(
                        child: Opacity(
                          opacity: titleOpacity,
                          child: Transform.translate(
                            offset: Offset(titleDx, titleDy),
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    if (distroOpacity > 0.005)
                      Opacity(
                        opacity: distroOpacity,
                        child: Transform.translate(
                          offset: Offset(0, distroDy),
                          child: Transform.scale(
                            scale: distroScale,
                            alignment: Alignment.centerLeft,
                            child: _DistroBarLabel(
                              distroId: profile.id,
                              label: distroTitle,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _DistroBarLabel extends StatelessWidget {
  const _DistroBarLabel({
    required this.distroId,
    required this.label,
    required this.style,
  });

  final String distroId;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DistroLogo(distroId: distroId, size: 26),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ],
    );
  }
}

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
