import 'package:flutter_pty/flutter_pty.dart';
import 'package:flutter/services.dart';

import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/models/system_stats.dart';

class LinuxBridge {
  static const _methodChannel = MethodChannel('dev.pengo.app/engine');
  static const _logChannel = EventChannel('dev.pengo.app/logs');

  Stream<Map<String, dynamic>> get events => _logChannel
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  Future<void> startNativeWorkspace() =>
      _methodChannel.invokeMethod<void>('startNativeWorkspace');

  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async {
    final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'getRuntimeSnapshot',
      {'distroId': distroId},
    );
    return RuntimeSnapshot.fromMap(raw ?? const {});
  }

  Future<SystemStats> getSystemStats(String distroId) async {
    final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'getSystemStats',
      {'distroId': distroId},
    );
    return SystemStats.fromMap(raw ?? const {});
  }

  Future<void> installDistro({
    required String distroId,
    required String rootfsUrl,
  }) async {
    await _methodChannel.invokeMethod<void>('installDistro', {
      'distroId': distroId,
      'rootfsUrl': rootfsUrl,
    });
  }

  Future<void> startSession({
    required String distroId,
    required DisplayConfig config,
    String themeMode = 'system',
  }) async {
    await _methodChannel.invokeMethod<void>('startSession', {
      'distroId': distroId,
      'config': {
        ...config.toMap(),
        'themeMode': themeMode,
      },
    });
  }

  Future<void> stopSession(String distroId) async {
    await _methodChannel
        .invokeMethod<void>('stopSession', {'distroId': distroId});
  }

  Future<void> cancelInstall(String distroId) async {
    await _methodChannel.invokeMethod<void>('cancelInstall', {
      'distroId': distroId,
    });
  }

  Future<void> launchApp({
    required String distroId,
    required String appName,
    required String command,
    required DisplayConfig config,
    String themeMode = 'system',
  }) async {
    await _methodChannel.invokeMethod<void>('launchApp', {
      'distroId': distroId,
      'appName': appName,
      'command': command,
      'config': {
        ...config.toMap(),
        'themeMode': themeMode,
      },
    });
  }

  Future<void> openX11Display() async {
    await _methodChannel.invokeMethod<void>('openX11Display');
  }

  Future<void> openBatterySettings() async {
    await _methodChannel.invokeMethod<void>('openBatterySettings');
  }

  Future<void> uninstallApp() async {
    await _methodChannel.invokeMethod<void>('uninstallApp');
  }

  Future<void> applyPointerPrefs(DisplayConfig config) async {
    await _methodChannel.invokeMethod<void>('applyPointerPrefs', {
      'config': config.toMap(),
    });
  }

  Future<Map<String, dynamic>> terminalConfig(String id, bool root) async =>
      (await _methodChannel.invokeMapMethod<String, dynamic>(
          'terminalConfig', {'distroId': id, 'root': root}))!;

  Pty openPty(Map<String, dynamic> config, int rows, int columns) {
    final argv = List<String>.from(config['argv']);
    return Pty.start(argv.first,
        arguments: argv.sublist(1),
        environment: Map<String, String>.from(config['env']),
        rows: rows,
        columns: columns);
  }

  Future<void> runShellCommand({
    required String distroId,
    required String command,
    bool asRoot = false,
  }) async {
    await _methodChannel.invokeMethod<void>('runShellCommand', {
      'distroId': distroId,
      'command': command,
      'asRoot': asRoot,
    });
  }

  Future<void> cancelShellCommand(String distroId) async {
    await _methodChannel.invokeMethod<void>('cancelShellCommand', {
      'distroId': distroId,
    });
  }

  Future<void> setSudoPassword(
    String? password, {
    required String distroId,
    String? currentPassword,
  }) async {
    await _methodChannel.invokeMethod<void>('setSudoPassword', {
      'distroId': distroId,
      'password': password,
      if (currentPassword != null) 'currentPassword': currentPassword,
    });
  }

  Future<void> setLinuxAccount({
    required String distroId,
    required String username,
    String? password,
  }) async {
    await _methodChannel.invokeMethod<void>('setLinuxAccount', {
      'distroId': distroId,
      'username': username,
      'password': password,
    });
  }

  Future<List<Map<String, String>>> searchPackages({
    required String distroId,
    required String query,
  }) async {
    final raw = await _methodChannel.invokeListMethod<dynamic>(
      'searchPackages',
      {'distroId': distroId, 'query': query},
    );
    return (raw ?? const <dynamic>[])
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => <String, String>{
              'name': (item['name'] ?? '').toString(),
              'description': (item['description'] ?? '').toString(),
              'installed': (item['installed'] ?? 'false').toString(),
              if (item['iconPath'] != null)
                'iconPath': item['iconPath'].toString(),
            })
        .where((item) => item['name']!.isNotEmpty)
        .toList();
  }

  Future<void> removeDistro(String distroId) async {
    await _methodChannel.invokeMethod<void>('removeDistro', {
      'distroId': distroId,
    });
  }
}
