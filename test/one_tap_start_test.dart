import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/features/workspace/widgets/distro_landscape.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pengo/app/app.dart';
import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/services/linux_bridge.dart';
import 'package:pengo/core/state/linux_controller.dart';

class _DesktopBridge extends LinuxBridge {
  final stopped = Completer<void>();

  @override
  Future<void> stopSession(String distroId) async {
    calls.add('stop');
    await stopped.future;
    running = false;
    if (lateStopError) {
      throw PlatformException(code: 'SESSION_ERROR', message: 'Stop timed out');
    }
  }

  @override
  Future<SystemStats> getSystemStats(String distroId) async =>
      SystemStats.fromMap({
        'device': {
          'ramTotalMb': 8192,
          'ramUsedMb': 5120,
          'ramPercent': 62.5,
          'storageTotalGb': 128,
          'storageFreeGb': 36.5,
          'cpuPercent': 27,
          'cores': 8,
        },
        'linux': {
          'running': running,
          'containerId': 'debian-xfce4',
          'ramMb': 640,
          'storageMb': 4096,
        },
        'storage': {
          'appMb': 7680,
          'installed': ['debian-xfce4', 'debian-plasma']
        }
      });

  String? archive;
  String? accountId;
  bool installed = false;
  bool failSetup = false;
  bool running = false;
  bool lateStopError = false;
  final calls = <String>[];

  @override
  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async =>
      RuntimeSnapshot(
          binariesReady: true,
          x11Installed: true,
          distroInstalled: installed,
          sessionRunning: running);

  @override
  Future<void> installDistro({
    required String distroId,
    required String rootfsUrl,
  }) async {
    archive = rootfsUrl;
    calls.add('install $distroId');
    if (failSetup) throw PlatformException(code: 'SETUP', message: 'Offline');
    installed = true;
  }

  @override
  Future<void> startSession({
    required String distroId,
    required DisplayConfig config,
    String themeMode = 'system',
  }) async {
    calls.add('start ${config.desktopEnvironment.code}');
    running = true;
  }

  @override
  Future<void> setLinuxAccount({
    required String distroId,
    required String username,
    String? password,
  }) async {
    accountId = distroId;
  }

  @override
  Future<void> openX11Display() async {
    calls.add('display');
  }
}

void main() {
  testWidgets(
      'Compact desktop picker keeps confirmation visible while scrolling',
      (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = LinuxController(_DesktopBridge());
    await controller.refreshStatus();
    await tester.pumpWidget(LinuxMobileApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Installed'), findsNWidgets(2));
    final button = tester.getCenter(find.text('Use Openbox'));
    await tester.ensureVisible(find.text('Phosh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phosh'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Use Phosh')).dy, button.dy);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(controller.displayConfig.desktopEnvironment,
        DesktopEnvironment.openbox);
  });

  for (final de in DesktopEnvironment.values) {
    testWidgets('Install uses the selected ${de.label} image and opens X11',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final bridge = _DesktopBridge();
      final controller = LinuxController(bridge);
      await controller.refreshStatus();
      await tester.pumpWidget(LinuxMobileApp(controller: controller));
      await tester.pumpAndSettle();
      expect(find.text('Native Termux'), findsNothing);
      expect(find.text('Start'), findsNothing);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('GNOME Wayland'), findsNothing);
      await tester.ensureVisible(find.text(de.label).last);
      await tester.tap(find.text(de.label).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use ${de.label}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use ${de.label}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final key = de == DesktopEnvironment.plasmaMobile ? 'plasma' : de.code;
      expect(bridge.accountId, 'debian-$key');
      expect(bridge.archive, endsWith('/debian-$key-arm64.tar.gz'));
      expect(bridge.calls, ['install debian-$key']);
      expect(find.text('Start'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(
          bridge.calls, ['install debian-$key', 'start ${de.code}', 'display']);
      expect(find.text('Stop'), findsOneWidget);
    });
  }

  test('Stop waits for completion and ignores duplicate taps', () async {
    final bridge = _DesktopBridge()
      ..installed = true
      ..running = true;
    final controller = LinuxController(bridge);
    await controller.refreshStatus();
    final stop = controller.toggleSession();
    await controller.toggleSession();
    expect(controller.stoppingDesktop, isTrue);
    expect(controller.busy, isTrue);
    expect(bridge.calls, ['stop']);
    bridge.stopped.complete();
    await stop;
    expect(controller.snapshot.sessionRunning, isFalse);
    expect(controller.busy, isFalse);
  });

  test('Stop error refreshes the real session status before enabling actions',
      () async {
    final bridge = _DesktopBridge()
      ..running = true
      ..installed = true
      ..lateStopError = true;
    final controller = LinuxController(bridge);
    await controller.refreshStatus();
    bridge.stopped.complete();
    await controller.toggleSession();
    expect(controller.snapshot.sessionRunning, isFalse);
    expect(controller.errorMessage, 'Stop timed out');
    expect(controller.busy, isFalse);
    expect(controller.stoppingDesktop, isFalse);
  });

  testWidgets('System lists each installed desktop separately', (tester) async {
    final controller = LinuxController(_DesktopBridge());
    await controller.refreshStatus();
    await tester.pumpWidget(LinuxMobileApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resources'));
    await tester.pumpAndSettle();
    expect(find.text('Free storage'), findsOneWidget);
    expect(find.text('36.5 GB'), findsOneWidget);
    expect(find.text('App storage'), findsOneWidget);
    expect(find.text('7.5 GB'), findsOneWidget);
    expect(find.text('Available RAM'), findsOneWidget);
    expect(find.text('3.0 GB'), findsOneWidget);
    expect(find.text('Installed desktops'), findsOneWidget);
    expect(find.text('No desktop running'), findsOneWidget);
    expect(find.text('640 MB'), findsNothing);
    await tester.drag(find.text('Device'), const Offset(0, -360));
    await tester.pumpAndSettle();
    expect(find.text('Debian · XFCE4'), findsOneWidget);
    expect(find.text('Debian · KDE Plasma'), findsOneWidget);
    expect(find.text('Uninstall app'), findsNothing);
  });

  testWidgets('System identifies the running desktop and its own usage',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = LinuxController(_DesktopBridge()..running = true);
    await controller.refreshStatus();
    await tester.pumpWidget(LinuxMobileApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resources'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Container'));
    await tester.pumpAndSettle();
    expect(find.text('Debian · XFCE4 · Running'), findsOneWidget);
    expect(find.text('640 MB'), findsOneWidget);
    expect(find.text('4.0 GB'), findsOneWidget);
    expect(find.textContaining('Battery'), findsNothing);
    expect(find.textContaining('Load '), findsNothing);
  });

  testWidgets('Compact workspace offers Cancel during installation',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = LinuxController(_DesktopBridge());
    await controller.refreshStatus();
    controller.installState = DistroInstallState.downloading;
    await tester.pumpWidget(LinuxMobileApp(controller: controller));
    await tester.pump();
    final wallpaper = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is DistroLandscape);
    expect(tester.getRect(wallpaper).bottom,
        greaterThan(tester.getBottomLeft(find.text('Cancel')).dy));
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Keep going'), findsOneWidget);
  });

  test('installed desktops skip installation', () async {
    final bridge = _DesktopBridge()..installed = true;
    final controller = LinuxController(bridge);
    await controller.refreshStatus();
    await controller.toggleSession();
    expect(bridge.calls, ['start openbox', 'display']);
  });

  test('failed setup stops before launch and allows retry', () async {
    final bridge = _DesktopBridge()..failSetup = true;
    final controller = LinuxController(bridge);
    await controller.toggleSession();
    expect(bridge.calls, ['install debian-openbox']);
    expect(controller.errorMessage, 'Offline');
    bridge.failSetup = false;
    await Future.wait([controller.toggleSession(), controller.toggleSession()]);
    expect(bridge.calls, ['install debian-openbox', 'install debian-openbox']);
    await controller.toggleSession();
    expect(bridge.calls, [
      'install debian-openbox',
      'install debian-openbox',
      'start openbox',
      'display'
    ]);
  });
}
