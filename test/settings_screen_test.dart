import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/design_system/theme.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SettingsBridge extends LinuxBridge {
  @override
  Future<void> applyPointerPrefs(DisplayConfig config) async {}
}

void main() {
  testWidgets('Compact Settings persists appearance, controls and graphics',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final controller = LinuxController(_SettingsBridge())
      ..snapshot = const RuntimeSnapshot(distroInstalled: true);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ListenableBuilder(
        listenable: controller,
        builder: (_, __) => MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: controller.themeMode,
              home: SettingsScreen(controller: controller),
            )));
    await tester.pumpAndSettle();
    expect(find.text('Debian · Openbox'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(prefs.getString('themeMode'), 'dark');
    await tester.tap(find.text('Emerald'));
    await tester.pumpAndSettle();
    expect(prefs.getString('colorPalette'), 'emerald');
    await tester.scrollUntilVisible(find.text('Reduce resolution'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reduce resolution'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('reduceResolution'), isTrue);
    await tester.ensureVisible(find.text('Desktop performance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desktop performance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use Lite'));
    await tester.pumpAndSettle();
    expect(prefs.getString('performanceProfile'), 'lite');
    expect(controller.displayConfig.toMap()['performanceProfile'], 'lite');
    await tester.ensureVisible(find.text('Trackpad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trackpad'));
    await tester.pumpAndSettle();
    expect(prefs.getString('touchMode'), 'trackpad');
    await tester.scrollUntilVisible(find.text('PulseAudio bridge'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PulseAudio bridge'));
    await tester.pumpAndSettle();
    expect(controller.displayConfig.audioEnabled, isFalse);
    expect(prefs.getBool('audioEnabled'), isFalse);
    expect(find.text('Storage'), findsNothing);
    expect(find.text('Remove Debian desktop'), findsNothing);
  });
}
