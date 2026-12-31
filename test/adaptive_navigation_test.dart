import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/design_system/theme.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/core/services/linux_bridge.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/app/navigation_shell.dart';
import 'package:pengo/features/settings/widgets/settings_switch_row.dart';

class _Bridge extends LinuxBridge {
  int requests = 0;
  bool offline = true;
  @override
  Future<SystemStats> getSystemStats(String distroId) async {
    requests++;
    if (offline) throw Exception('Offline');
    return SystemStats.fromMap({});
  }
}

void main() {
  for (final (width, scale) in [
    (320.0, 1.0),
    (320.0, 1.5),
    (320.0, 2.0),
    (840.0, 1.0)
  ]) {
    testWidgets('Navigation at width $width and text scale $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bridge = _Bridge();
      final controller = LinuxController(bridge);
      if (scale > 1) {
        controller.snapshot = const RuntimeSnapshot(
          binariesReady: true,
          x11Installed: true,
          distroInstalled: true,
        );
      }
      await tester.pumpWidget(MaterialApp(
        theme: width > 600 ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: scale == 2),
          child: child!,
        ),
        home: NavigationShell(controller: controller),
      ));
      await tester.pumpAndSettle();
      final nav = find.byType(width >= 600 ? NavigationRail : NavigationBar);
      expect(nav, findsOneWidget);
      if (width == 320 && scale == 1) {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
      Future<void> select(String label) async {
        await tester
            .tap(find.descendant(of: nav, matching: find.text(label)).last);
        await tester.pumpAndSettle();
      }

      Future<void> scrollPage() async {
        for (var i = 0; i < 12; i++) {
          await tester.drag(
              find.byType(ListView).hitTestable().first, const Offset(0, -360));
          await tester.pumpAndSettle();
        }
      }

      if (scale == 2) await scrollPage();
      await select('Settings');
      if (scale == 2) await scrollPage();
      expect(bridge.requests, 0);
      await select('Console');
      if (scale > 1) {
        await tester.tap(find.byTooltip('Session logs'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
      await select('Resources');
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byType(ExpressiveLoadingIndicator), findsNothing);
      bridge.offline = false;
      final before = bridge.requests;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(bridge.requests, greaterThan(before));
      expect(find.text('Free storage'), findsOneWidget);
      await select('Workspace');
      final stopped = bridge.requests;
      await tester.pump(const Duration(seconds: 3));
      expect(bridge.requests, stopped);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
  testWidgets('Settings switch has a single labeled tap target',
      (tester) async {
    bool changed = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SettingsSwitchRow(
      title: 'Animations',
      subtitle: 'Motion',
      icon: Icons.animation,
      iconColor: Colors.blue,
      value: false,
      onChanged: (v) => changed = v,
    ))));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.text('Animations'));
    expect(changed, isTrue);
  });
}
