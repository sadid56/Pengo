import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bridge extends LinuxBridge {
  int starts = 0;
  @override
  Future<void> startNativeWorkspace() async {
    starts++;
  }
}

void main() {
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
