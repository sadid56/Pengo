import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/app/app.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';

class _DesktopBridge extends LinuxBridge {
  String? archive;
  bool installed = false;
  bool failSetup = false;
  bool running = false;
  final calls = <String>[];

  @override
  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async =>
      RuntimeSnapshot(
          binariesReady: true,
          x11Installed: true,
          distroInstalled: installed,
          sessionRunning: running);

  @override
  Future<void> installDistro(
      {required String distroId,
      required String rootfsUrl,
      required String bootstrapAsset}) async {
    archive = rootfsUrl;
    calls.add('install $distroId');
    if (failSetup) throw PlatformException(code: 'SETUP', message: 'Offline');
    installed = true;
  }

  @override
  Future<void> startSession(
      {required String distroId, required DisplayConfig config}) async {
    calls.add('start ${config.desktopEnvironment.code}');
    running = true;
  }

  @override
  Future<void> openX11Display() async {
    calls.add('display');
  }
}

void main() {
  for (final de in [DesktopEnvironment.xfce4, DesktopEnvironment.phosh]) {
    testWidgets('Start installs the selected ${de.label} image and opens X11',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final bridge = _DesktopBridge();
      final controller = LinuxController(bridge);
      await controller.refreshStatus();
      await tester.pumpWidget(LinuxMobileApp(controller: controller));
      await tester.pumpAndSettle();
      expect(find.text('Native Termux'), findsNothing);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(find.text('GNOME Wayland'), findsNothing);
      await tester.ensureVisible(find.text(de.label).last);
      await tester.tap(find.text(de.label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use ${de.label}'));
      await tester.pumpAndSettle();
      expect(bridge.archive, endsWith('/debian-${de.code}-arm64.tar.gz'));
      expect(bridge.calls,
          ['install debian-${de.code}', 'start ${de.code}', 'display']);
      expect(find.text('Stop'), findsOneWidget);
    });
  }

  test('installed desktops skip installation', () async {
    final bridge = _DesktopBridge()..installed = true;
    final controller = LinuxController(bridge);
    await controller.refreshStatus();
    await controller.toggleSession();
    expect(bridge.calls, ['start xfce4', 'display']);
  });

  test('failed setup stops before launch and allows retry', () async {
    final bridge = _DesktopBridge()..failSetup = true;
    final controller = LinuxController(bridge);
    await controller.toggleSession();
    expect(bridge.calls, ['install debian-xfce4']);
    expect(controller.errorMessage, 'Offline');
    bridge.failSetup = false;
    await Future.wait([controller.toggleSession(), controller.toggleSession()]);
    expect(bridge.calls, [
      'install debian-xfce4',
      'install debian-xfce4',
      'start xfce4',
      'display'
    ]);
  });
}
