// Only run on a disposable ARM64 emulator. Each new image is removed after the test.
import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/core/models/display_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('LM_DISPOSABLE_EMULATOR')) {
    throw StateError('Requires a disposable Android emulator');
  }
  final bridge = LinuxBridge();
  String? current;
  var lastPercent = -1;
  final stream = bridge.events;
  final events = stream.listen((event) {
    if (event['distroId'] != current) return;
    if (event['type'] == 'progress') {
      final percent = ((event['value'] as num) * 100).floor();
      if (percent != lastPercent) {
        debugPrint('LMTEST $current $percent%');
        lastPercent = percent;
      }
    } else if (event['type'] == 'log') {
      debugPrint('LMAUDIT ${event['message']}');
    }
  });
  var failures = 0;
  for (final distro in DistroProfile.catalog) {
    final order = [...distro.supportedDesktops];
    for (final de in distro.supportedDesktops) {
      if ((await bridge.getRuntimeSnapshot(distro.containerIdFor(de)))
          .installResumable) {
        order.remove(de);
        order.insert(0, de);
      }
    }
    for (final de in order) {
      final id = distro.containerIdFor(de);
      current = id;
      final previous = await bridge.getRuntimeSnapshot(id);
      if (previous.distroInstalled || previous.runningContainerId != null) {
        debugPrint('LMTEST SKIP $id already in use');
        continue;
      }
      try {
        debugPrint('LMTEST install $id');
        await bridge.installDistro(
          distroId: id,
          rootfsUrl: distro.rootfsUrlFor(de),
        );
        for (var attempt = 1; attempt <= 2; attempt++) {
          debugPrint('LMTEST start $id $attempt');
          await bridge.startSession(
              distroId: id, config: DisplayConfig(desktopEnvironment: de));
          final ready = Completer<void>();
          final listener = stream.listen((event) {
            if (event['distroId'] == id &&
                event['message'] == '[console] READY' &&
                !ready.isCompleted) {
              ready.complete();
            }
          });
          try {
            await bridge.runShellCommand(
                distroId: id,
                command:
                    'for i in \$(seq 1 30); do if test -f /tmp/lm-desktop-ready; then echo READY; break; fi; sleep 1; done');
            await ready.future.timeout(const Duration(seconds: 40));
          } finally {
            await listener.cancel();
          }
          final state = await bridge.getRuntimeSnapshot(id);
          if (!state.sessionRunning || state.runningContainerId != id) {
            throw StateError('No active desktop');
          }
          final other =
              id == 'debian-openbox' ? 'kali-xfce4' : 'debian-openbox';
          if ((await bridge.getRuntimeSnapshot(other)).sessionRunning) {
            throw StateError('Wrong desktop marked active');
          }
          await bridge.stopSession(id);
          if ((await bridge.getRuntimeSnapshot(id)).sessionRunning) {
            throw StateError('Stop failed');
          }
        }
        debugPrint('LMTEST PASS $id');
      } catch (error) {
        failures++;
        debugPrint('LMTEST FAIL $id $error');
      } finally {
        await bridge.removeDistro(id);
      }
    }
  }
  await events.cancel();
  debugPrint('LMTEST done failures=$failures');
}
