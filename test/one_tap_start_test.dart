import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/app/app.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';

class _DesktopBridge extends LinuxBridge {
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
  testWidgets('one Start tap sets up XFCE and opens the embedded display',
      (tester) async {
    final bridge = _DesktopBridge();
    final controller = LinuxController(bridge);
    await controller.refreshStatus();
    await tester.pumpWidget(LinuxMobileApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('Native Termux'), findsNothing);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(bridge.calls, ['install debian-gnome', 'start xfce4', 'display']);
    expect(find.text('Stop'), findsOneWidget);
  });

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
    expect(bridge.calls, ['install debian-gnome']);
    expect(controller.errorMessage, 'Offline');
    bridge.failSetup = false;
    await Future.wait([controller.toggleSession(), controller.toggleSession()]);
    expect(bridge.calls, [
      'install debian-gnome',
      'install debian-gnome',
      'start xfce4',
      'display'
    ]);
  });
}
