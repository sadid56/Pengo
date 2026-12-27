import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/features/settings/native_termux_card.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';

class _TestBridge extends LinuxBridge {
  final calls = <bool>[];

  @override
  Future<String?> nativeSession(String mode, DisplayConfig config,
      {bool confirmDownload = false, bool setupConfirmed = false}) async {
    calls.add(confirmDownload);
    return confirmDownload ? null : 'termux_missing';
  }
}

void main() {
  testWidgets('Native Termux expands and reopens on a narrow screen',
      (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(720, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final bridge = _TestBridge();
    final controller = LinuxController(bridge);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(
                children: [NativeTermuxCard(controller: controller)]))));
    await tester.pumpAndSettle();
    final header = find.text('Native Termux');
    await tester.ensureVisible(header);
    for (final expanded in [true, false, true]) {
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in ['Start XFCE', 'Start Weston']) {
        expect(find.text(label), expanded ? findsOneWidget : findsNothing);
      }
    }
    expect(find.text('Show display'), findsNothing);
    for (final action in ['Cancel', 'Download']) {
      final button =
          find.text(action == 'Cancel' ? 'Start XFCE' : 'Start Weston');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Install Termux?'), findsOneWidget);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text('Install Termux?'), findsNothing);
    }
    await tester.ensureVisible(find.text('Termux setup'));
    await tester.tap(find.text('Termux setup'));
    await tester.pumpAndSettle();
    expect(find.text('Copy & open Termux'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(bridge.calls, [false, false, true]);
  });
}
