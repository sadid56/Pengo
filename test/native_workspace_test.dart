import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bridge extends LinuxBridge {
  int starts = 0;
  bool lowMemory = true;
  final messages = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  @override
  Stream<Map<String, dynamic>> get events => messages.stream;
  @override
  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async =>
      RuntimeSnapshot.fromMap({'lowMemoryDevice': lowMemory});
  @override
  Future<void> startNativeWorkspace() async {
    starts++;
  }
}

void main() {
  for (final lowMemory in [true, false]) {
    test('resolution respects saved choices on lowMemory=$lowMemory', () async {
      for (final saved in [null, true, false]) {
        SharedPreferences.setMockInitialValues(
            {if (saved != null) 'reduceResolution': saved});
        final bridge = _Bridge()..lowMemory = lowMemory;
        final controller = LinuxController(bridge);
        await controller.initialize();
        expect(controller.displayConfig.reduceResolution, saved ?? lowMemory);
        controller.dispose();
        await bridge.messages.close();
      }
    });
  }

  test('startup logs update the console without rebuilding the workspace',
      () async {
    SharedPreferences.setMockInitialValues({});
    final bridge = _Bridge();
    final controller = LinuxController(bridge);
    await controller.initialize();
    var rebuilds = 0;
    controller.addListener(() => rebuilds++);
    for (var i = 0; i < 700; i++) {
      bridge.messages.add({'type': 'log', 'message': 'line $i'});
    }
    expect(rebuilds, 0);
    expect(controller.logVersion.value, 700);
    expect(controller.logs.length, 600);
    expect(controller.logs.last, 'line 699');
    controller.dispose();
    await bridge.messages.close();
  });

  test('native runtime can start offline and switch back to Debian', () async {
    SharedPreferences.setMockInitialValues({});
    final bridge = _Bridge();
    final state = LinuxController(bridge)
      ..snapshot = const RuntimeSnapshot(
          nativeReady: true,
          distroInstalled: true,
          x11Installed: true,
          binariesReady: true);
    await state.selectRuntime(true);
    await state.startNativeWorkspace();
    expect(bridge.starts, 1);
    await state.selectRuntime(false);
    expect(state.useNative, isFalse);
    expect(state.snapshot.distroInstalled, isTrue);
  });
}
