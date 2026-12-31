import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/console/console_screen.dart';
import 'package:linux_mobile/features/workspace/workspace_screen.dart';
import 'package:linux_mobile/features/resources/resource_screen.dart';
import 'package:linux_mobile/features/settings/settings_screen.dart';

class NavigationShell extends StatefulWidget {
  const NavigationShell({super.key, required this.controller});

  final LinuxController controller;

  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  int _logRequest = 0;
  int _terminalRequest = 0;
  int _selectedIndex = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      WorkspaceScreen(
        controller: widget.controller,
        onOpenConsole: () {
          if (widget.controller.snapshot.distroInstalled &&
              !widget.controller.isInstalling) {
            _terminalRequest++;
          } else {
            _logRequest++;
          }
          _selectTab(2);
        },
        onOpenLogs: () {
          _logRequest++;
          _selectTab(2);
        },
        onOpenSettings: () => _selectTab(3),
      ),
      ResourceScreen(
        controller: widget.controller,
        active: _selectedIndex == 1,
      ),
      ConsoleScreen(
        logRequest: _logRequest,
        terminalRequest: _terminalRequest,
        controller: widget.controller,
        active: _selectedIndex == 2,
      ),
      SettingsScreen(controller: widget.controller),
    ];

    return Scaffold(
      body: PageView(
        controller: _pageController,
        onPageChanged: (index) {
          if (index == _selectedIndex) return;
          HapticFeedback.selectionClick();
          setState(() => _selectedIndex = index);
        },
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.space_dashboard_outlined),
            selectedIcon: _AnimatedNavIcon(
              active: _selectedIndex == 0,
              kind: _NavIconKind.workspace,
              icon: Icons.space_dashboard_rounded,
            ),
            label: 'Workspace',
          ),
          NavigationDestination(
            icon: const Icon(Icons.memory_outlined),
            selectedIcon: _AnimatedNavIcon(
              active: _selectedIndex == 1,
              kind: _NavIconKind.resources,
              icon: Icons.memory_rounded,
            ),
            label: 'Resources',
          ),
          NavigationDestination(
            icon: const Icon(Icons.terminal_outlined),
            selectedIcon: _AnimatedNavIcon(
              active: _selectedIndex == 2,
              kind: _NavIconKind.console,
              icon: Icons.terminal_rounded,
            ),
            label: 'Console',
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: _AnimatedNavIcon(
              active: _selectedIndex == 3,
              kind: _NavIconKind.settings,
              icon: Icons.settings_rounded,
            ),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = index);
    if (AppMotion.of(context)) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutQuart,
      );
    } else {
      _pageController.jumpToPage(index);
    }
  }
}

enum _NavIconKind { workspace, resources, console, settings }

class _AnimatedNavIcon extends StatefulWidget {
  const _AnimatedNavIcon({
    required this.active,
    required this.kind,
    required this.icon,
  });

  final bool active;
  final _NavIconKind kind;
  final IconData icon;

  @override
  State<_AnimatedNavIcon> createState() => _AnimatedNavIconState();
}

class _AnimatedNavIconState extends State<_AnimatedNavIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && AppMotion.of(context)) _controller.forward(from: 0);
      });
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedNavIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && AppMotion.of(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.of(context);
    return AnimatedBuilder(
      animation: _controller,
      child: Icon(widget.icon),
      builder: (context, child) {
        if (!motion) return child!;
        final t = _controller.value;
        final pulse = math.sin(t * math.pi);
        return switch (widget.kind) {
          _NavIconKind.workspace => Transform.rotate(
              angle: math.sin(t * math.pi * 2) * 0.08 * (1 - t),
              child: Transform.scale(
                scale: 1 + pulse * 0.16,
                child: child,
              ),
            ),
          _NavIconKind.resources => Transform.scale(
              scale: 1 + math.sin(t * math.pi * 2).abs() * 0.16 * (1 - t * 0.3),
              child: child,
            ),
          _NavIconKind.console => Transform.translate(
              offset: Offset(math.sin(t * math.pi * 2) * 2.4 * (1 - t), 0),
              child: Transform.scale(
                scale: 1 + pulse * 0.14,
                child: child,
              ),
            ),
          _NavIconKind.settings => Transform.rotate(
              angle: Curves.easeOutBack.transform(t) * (math.pi / 2),
              child: child,
            ),
        };
      },
    );
  }
}
