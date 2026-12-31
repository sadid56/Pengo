import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bridge extends LinuxBridge {
  final bus = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  String? owner;
  final installed = <String>{};
  @override
  Stream<Map<String, dynamic>> get events => bus.stream;
  @override
  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async =>
      RuntimeSnapshot(
          distroInstalled: installed.contains(distroId),
          runningContainerId: owner,
          sessionRunning: owner == distroId);
  @override
  Future<void> installDistro({
    required String distroId,
    required String rootfsUrl,
  }) async {
    expect(rootfsUrl, endsWith('/$distroId-arm64.tar.gz'));
    installed.add(distroId);
  }

  @override
  Future<void> startSession(
      {required String distroId,
      required DisplayConfig config,
      String themeMode = 'system'}) async {
    expect(installed, contains(distroId));
    expect(owner, isNull);
    expect(distroId.split('-').last,
        config.desktopEnvironment.code.replaceFirst('plasma-mobile', 'plasma'));
    owner = distroId;
  }

  @override
  Future<void> openX11Display() async {}
  @override
  Future<void> stopSession(String distroId) async {
    expect(owner, distroId);
    owner = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Bridge bridge;
  late LinuxController controller;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    bridge = _Bridge();
    controller = LinuxController(bridge);
    await controller.initialize();
  });
  tearDown(() async {
    controller.dispose();
    await bridge.bus.close();
  });
  for (final profile in DistroProfile.catalog) {
    for (final de in DesktopEnvironment.values) {
      test('${profile.id} ${de.code} lifecycle or rejection', () async {
        await controller.selectDistro(profile);
        final update = controller.updateDisplayConfig(
            controller.displayConfig.copyWith(desktopEnvironment: de));
        if (!profile.supportedDesktops.contains(de)) {
          await expectLater(update, throwsArgumentError);
          expect(bridge.installed, isEmpty);
          return;
        }
        await update;
        // First toggle installs the desktop without auto-starting it.
        await controller.toggleSession();
        expect(bridge.installed, hasLength(1));
        expect(bridge.owner, isNull);
        for (var i = 0; i < 2; i++) {
          await controller.toggleSession();
          expect(bridge.owner, profile.containerIdFor(de));
          await controller.toggleSession();
          expect(bridge.owner, isNull);
        }
        expect(bridge.installed, hasLength(1));
      });
    }
  }
  test('Selection does not transfer a desktop or its output', () async {
    await controller.toggleSession(); // install debian
    await controller.toggleSession(); // start debian manually
    final id = controller.activeContainerId;
    await controller.selectDistro(DistroProfile.kali);
    expect(controller.snapshot.sessionRunning, isFalse);
    expect(controller.snapshot.runningContainerId, id);
    bridge.bus
        .add({'type': 'log', 'distroId': id, 'message': 'original session'});
    expect(controller.logs, isNot(contains('original session')));
    await controller.toggleSession(); // install kali without stopping debian
    expect(bridge.owner, id);
    expect(bridge.installed, hasLength(2));
    await controller.selectDistro(DistroProfile.debian);
    expect(controller.logs, contains('original session'));
    expect(controller.snapshot.sessionRunning, isTrue);
  });
}
