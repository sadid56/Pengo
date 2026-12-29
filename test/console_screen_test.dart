import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_pty/flutter_pty.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:linux_mobile/design_system/theme.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/features/console/console_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Pty extends Fake implements Pty {
  final data = StreamController<Uint8List>();
  final exit = Completer<int>();
  final input = <String>[];
  @override
  Stream<Uint8List> get output => data.stream;
  @override
  Future<int> get exitCode => exit.future;
  @override
  void resize(int rows, int cols) {}
  @override
  void write(Uint8List bytes) => input.add(utf8.decode(bytes));
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    exit.complete(0);
    data.close();
    return true;
  }
}

class _Bridge extends LinuxBridge {
  final messages = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final commands = <String>[];
  bool installed = true;
  final shells = <_Pty>[];
  final roots = <bool>[];
  @override
  Future<Map<String, dynamic>> terminalConfig(String id, bool root) async {
    roots.add(root);
    return {};
  }

  @override
  Pty openPty(Map<String, dynamic> config, int rows, int columns) {
    shells.add(_Pty());
    return shells.last;
  }

  @override
  Stream<Map<String, dynamic>> get events => messages.stream;
  @override
  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async =>
      RuntimeSnapshot(distroInstalled: installed, sessionRunning: false);
  @override
  Future<void> runShellCommand({
    required String distroId,
    required String command,
    bool asRoot = false,
  }) async {
    commands.add(command);
  }

  void log(String line) => messages.add({'type': 'log', 'message': line});
}

void main() {
  Future<_Bridge> open(WidgetTester tester,
      {bool installed = true, bool logs = true}) async {
    SharedPreferences.setMockInitialValues({});
    final bridge = _Bridge()..installed = installed;
    final controller = LinuxController(bridge);
    await controller.initialize();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: ConsoleScreen(
            controller: controller, active: true, logRequest: logs ? 1 : 0)));
    await tester.pumpAndSettle();
    addTearDown(() async {
      controller.dispose();
      await bridge.messages.close();
    });
    return bridge;
  }

  testWidgets('Desktop off: terminal survives logs, keyboard and shell exit',
      (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bridge = await open(tester, logs: false);
    await tester.tap(find.text('Open terminal'));
    await tester.pumpAndSettle();
    final shell = bridge.shells.single;
    shell.data.add(utf8.encode('mobile@linux'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ctrl+C'));
    expect(shell.input.last, '\x03');
    tester.view.resetViewInsets();
    final position = tester.getCenter(find.text('Logs'));
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Terminal')), position);
    await tester.tap(find.text('Terminal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tab'));
    expect(shell.input.last, '\t');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume terminal'));
    await tester.pumpAndSettle();
    expect(bridge.shells.length, 1);
    await tester.tap(find.byTooltip('Console home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quit terminal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quit'));
    await tester.pumpAndSettle();
    expect(shell.exit.isCompleted, isTrue);
    expect(find.text('Open terminal'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Root shell'));
    await tester.pumpAndSettle();
    expect(bridge.roots, [false, true]);
    bridge.shells.last.kill();
    await tester.pumpAndSettle();
  });

  testWidgets('Filter, copy matching lines, restore and clear logs',
      (tester) async {
    final bridge = await open(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    bridge.log('Started desktop');
    bridge.log('[error] Failed to launch');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search logs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'FAILED');
    await tester.pumpAndSettle();
    expect(find.text('1 match'), findsOneWidget);
    expect(find.text('Started desktop'), findsNothing);
    await tester.tap(find.byTooltip('Copy matches'));
    await tester.pumpAndSettle();
    expect(copied, '[error] Failed to launch');
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.text('Started desktop'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear logs'));
    await tester.pumpAndSettle();
    expect(find.text('No output yet'), findsOneWidget);
  });

  testWidgets('Quick commands preserve drafts and compact input submits',
      (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bridge = await open(tester);
    await tester.enterText(find.byType(TextField), '  pwd  ');
    await tester.tap(find.text('Storage'));
    await tester.pumpAndSettle();
    expect(bridge.commands, ['df -h']);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Run command'));
    await tester.pumpAndSettle();
    expect(bridge.commands, ['df -h', 'pwd']);
  });

  testWidgets('Reading older output pauses following until Latest',
      (tester) async {
    final bridge = await open(tester);
    for (var i = 0; i < 90; i++) {
      bridge.log('line $i');
    }
    await tester.pumpAndSettle();
    await tester.drag(find.text('line 88'), const Offset(0, 280));
    await tester.pumpAndSettle();
    bridge.log('new output');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    expect(find.text('new output').hitTestable(), findsOneWidget);
  });

  testWidgets('No command actions before installation', (tester) async {
    await open(tester, installed: false);
    expect(find.text('Install Debian first'), findsOneWidget);
    expect(find.text('Storage'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });
}
