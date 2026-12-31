import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/app/navigation_shell.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/theme.dart';

class LinuxMobileApp extends StatefulWidget {
  const LinuxMobileApp({super.key, required this.controller});

  final LinuxController controller;

  @override
  State<LinuxMobileApp> createState() => _LinuxMobileAppState();
}

class _LinuxMobileAppState extends State<LinuxMobileApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        widget.controller.refreshStatus();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ValueListenableBuilder<int>(
      valueListenable: controller.themeVersion,
      builder: (context, _, __) {
        return MaterialApp(
          title: 'Pengo',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(controller.colorPalette),
          darkTheme: AppTheme.dark(controller.colorPalette),
          themeMode: controller.themeMode,
          builder: (context, child) {
            final scheme = Theme.of(context).colorScheme;
            final isDark = scheme.brightness == Brightness.dark;
            final overlay = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
              systemStatusBarContrastEnforced: false,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarContrastEnforced: false,
            );
            return AppMotion(
              enabled: controller.animationsEnabled,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlay,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: NavigationShell(controller: controller),
        );
      },
    );
  }
}
