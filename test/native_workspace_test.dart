import 'package:flutter_test/flutter_test.dart';
import 'package:linux_mobile/app/app.dart';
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
  testWidgets('native starts offline by default and keeps Debian accessible',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final bridge = _Bridge();
    final state = LinuxController(bridge)
      ..snapshot = const RuntimeSnapshot(
          nativeReady: true,
          distroInstalled: true,
          x11Installed: true,
          binariesReady: true);
    await tester.pumpWidget(LinuxMobileApp(controller: state));
    await tester.pumpAndSettle();
    expect(find.text('Native workspace'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(bridge.starts, 1);
    await tester.tap(find.text('Distributions'));
    await tester.pumpAndSettle();
    expect(state.useNative, isFalse);
    expect(find.text('Debian'), findsWidgets);
    expect(state.snapshot.distroInstalled, isTrue);
  });
}
