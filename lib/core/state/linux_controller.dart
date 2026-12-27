import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:linux_mobile/core/models/display_config.dart';
import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/core/models/runtime_state.dart';
import 'package:linux_mobile/core/models/system_stats.dart';
import 'package:linux_mobile/core/services/linux_bridge.dart';

class LinuxController extends ChangeNotifier {
  LinuxController(this._bridge);

  final LinuxBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  DistroProfile activeProfile = DistroProfile.debianGnome;
  RuntimeSnapshot snapshot = const RuntimeSnapshot();
  DisplayConfig displayConfig = const DisplayConfig();
  DistroInstallState installState = DistroInstallState.notInstalled;
  ThemeMode themeMode = ThemeMode.system;

  double progress = 0;
  String statusMessage = 'Ready to set up Debian';
  String? errorMessage;
  bool busy = false;
  String? removingDistroId;

  final List<String> _logs = <String>[];
  List<String> get logs => List.unmodifiable(_logs);
  int _logVersion = 0;
  int get logVersion => _logVersion;

  bool get isReady =>
      snapshot.distroInstalled && installState == DistroInstallState.ready;

  bool get isInstalling =>
      snapshot.installInProgress ||
      installState == DistroInstallState.downloading ||
      installState == DistroInstallState.extracting ||
      installState == DistroInstallState.bootstrapping;

  DistroInstallState _stateForStage(String? stage) {
    return switch (stage) {
      'downloading' => DistroInstallState.downloading,
      'extracting' => DistroInstallState.extracting,
      'bootstrapping' => DistroInstallState.bootstrapping,
      'ready' => DistroInstallState.ready,
      'error' => DistroInstallState.error,
      _ => DistroInstallState.downloading,
    };
  }

  Future<void> initialize() async {
    await _loadPrefs();
    _eventSub = _bridge.events.listen(_handleNativeEvent);
    await refreshStatus();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _preferNative = false;
    activeProfile = DistroProfile.byId(prefs.getString('activeDistroId'));
    displayConfig = DisplayConfig(
      shortcuts: prefs.getBool('shortcuts') ?? true,
      reduceResolution: prefs.getBool('reduceResolution') ?? false,
      scalePercent: prefs.getInt('scalePercent') ?? 100,
      touchMode: TouchInputMode.fromCode(prefs.getString('touchMode')),
      gpuMode: GpuMode.fromCode(prefs.getString('gpuMode')),
      desktopEnvironment:
          DesktopEnvironment.fromCode(prefs.getString('desktopEnvironment')),
      audioEnabled: prefs.getBool('audioEnabled') ?? true,
      borderlessApps: prefs.getBool('borderlessApps') ?? true,
      displayTarget: prefs.getString('displayTarget') ?? ':0',
      mouseHelper: prefs.getBool('mouseHelper') ?? false,
      tapToMove: prefs.getBool('tapToMove') ?? true,
      invertScrolling: prefs.getBool('invertScrolling') ?? false,
      pointerCapture: prefs.getBool('pointerCapture') ?? false,
      scaleTouchpad: prefs.getBool('scaleTouchpad') ?? true,
    );
    final savedTheme = prefs.getString('themeMode');
    themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> selectDistro(DistroProfile profile) async {
    if (isInstalling || busy) return;
    if (activeProfile.id == profile.id) return;
    activeProfile = profile;
    displayConfig = displayConfig.copyWith(
      desktopEnvironment: DesktopEnvironment.fromCode(
        displayConfig.desktopEnvironment.code,
      ),
    );
    progress = 0;
    errorMessage = null;
    installState = DistroInstallState.notInstalled;
    statusMessage = 'Ready to set up ${profile.name}';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activeDistroId', profile.id);
    await prefs.setString(
        'desktopEnvironment', displayConfig.desktopEnvironment.code);
    await refreshStatus();
  }

  Future<void> updateDisplayConfig(DisplayConfig updated) async {
    final deChanged =
        updated.desktopEnvironment != displayConfig.desktopEnvironment;
    final pointerChanged = updated.touchMode != displayConfig.touchMode ||
        updated.mouseHelper != displayConfig.mouseHelper ||
        updated.tapToMove != displayConfig.tapToMove ||
        updated.invertScrolling != displayConfig.invertScrolling ||
        updated.pointerCapture != displayConfig.pointerCapture ||
        updated.shortcuts != displayConfig.shortcuts ||
        updated.reduceResolution != displayConfig.reduceResolution ||
        updated.scaleTouchpad != displayConfig.scaleTouchpad;
    displayConfig = updated;
    notifyListeners();
    if (deChanged) {
      await refreshStatus();
    } else if (pointerChanged) {
      await _bridge.applyPointerPrefs(updated);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('shortcuts', updated.shortcuts);
    await prefs.setBool('reduceResolution', updated.reduceResolution);
    await prefs.setInt('scalePercent', updated.scalePercent);
    await prefs.setString('touchMode', updated.touchMode.code);
    await prefs.setString('gpuMode', updated.gpuMode.code);
    await prefs.setString(
      'desktopEnvironment',
      updated.desktopEnvironment.code,
    );
    await prefs.setBool('audioEnabled', updated.audioEnabled);
    await prefs.setBool('borderlessApps', updated.borderlessApps);
    await prefs.setString('displayTarget', updated.displayTarget);
    await prefs.setBool('mouseHelper', updated.mouseHelper);
    await prefs.setBool('tapToMove', updated.tapToMove);
    await prefs.setBool('invertScrolling', updated.invertScrolling);
    await prefs.setBool('pointerCapture', updated.pointerCapture);
    await prefs.setBool('scaleTouchpad', updated.scaleTouchpad);
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('themeMode', mode.name);
  }

  String get activeContainerId =>
      activeProfile.containerIdFor(displayConfig.desktopEnvironment);

  Future<void> refreshStatus() async {
    try {
      snapshot = await _bridge.getRuntimeSnapshot(activeContainerId);
      if (snapshot.distroInstalled) {
        installState = DistroInstallState.ready;
        statusMessage = snapshot.sessionRunning
            ? '${activeProfile.name} • ${displayConfig.desktopEnvironment.label} running'
            : '${activeProfile.name} installed';
      } else if (snapshot.installInProgress) {
        installState = _stateForStage(snapshot.installStage);
        progress = snapshot.installProgress;
        statusMessage =
            snapshot.installMessage ?? 'Installing ${activeProfile.name}...';
      } else if (snapshot.installResumable) {
        if (installState == DistroInstallState.ready) {
          installState = DistroInstallState.notInstalled;
        }
        if (installState != DistroInstallState.error) {
          statusMessage = snapshot.rootfsExtracted
              ? 'Tap Start to finish setup'
              : 'Tap Start to resume setup';
        }
      } else if (installState == DistroInstallState.ready ||
          installState == DistroInstallState.downloading ||
          installState == DistroInstallState.extracting ||
          installState == DistroInstallState.bootstrapping) {
        installState = DistroInstallState.notInstalled;
        statusMessage = 'Ready to set up ${activeProfile.name}';
      }
      errorMessage = null;
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Failed to inspect Android runtime';
    } on MissingPluginException {
      errorMessage = 'Native Android bridge unavailable on this platform';
    }
    notifyListeners();
  }

  Future<SystemStats> fetchSystemStats() {
    return _bridge.getSystemStats(activeContainerId);
  }

  bool _preferNative = true;
  bool get useNative =>
      _preferNative &&
      snapshot.nativeReady &&
      !snapshot.sessionRunning &&
      !isInstalling;

  Future<void> selectRuntime(bool native) async {
    if (busy || isInstalling || snapshot.sessionRunning) return;
    _preferNative = native;
    errorMessage = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('preferNative', native);
  }

  Future<void> startNativeWorkspace() async {
    if (busy || !useNative) return;
    busy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _bridge.startNativeWorkspace();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open the native workspace';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> cancelInstall() async {
    final distroId = activeContainerId;
    progress = 0;
    installState = DistroInstallState.notInstalled;
    statusMessage = '';
    errorMessage = null;
    busy = false;
    notifyListeners();
    try {
      await _bridge.cancelInstall(distroId);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not cancel setup';
      notifyListeners();
    }
  }

  bool startingDesktop = false;
  bool stoppingDesktop = false;

  Future<void> toggleSession() async {
    if (busy || isInstalling) return;
    busy = true;
    errorMessage = null;
    final profile = activeProfile;
    final config = displayConfig;
    notifyListeners();
    try {
      if (snapshot.sessionRunning) {
        stoppingDesktop = true;
        notifyListeners();
        await _bridge.stopSession();
        await Future<void>.delayed(const Duration(milliseconds: 350));
      } else {
        if (!snapshot.distroInstalled) {
          progress = 0;
          installState = DistroInstallState.downloading;
          statusMessage = 'Preparing ${profile.name}…';
          notifyListeners();
          await _bridge.installDistro(
            distroId: profile.containerIdFor(config.desktopEnvironment),
            rootfsUrl: profile.rootfsUrlFor(config.desktopEnvironment),
            bootstrapAsset: profile.bootstrapAsset,
          );
          await refreshStatus();
          if (!snapshot.distroInstalled) {
            throw PlatformException(
                code: 'SETUP',
                message: errorMessage ??
                    'Setup did not finish. Tap Start to resume.');
          }
        }
        startingDesktop = true;
        notifyListeners();
        await _bridge.startSession(
          distroId: profile.containerIdFor(config.desktopEnvironment),
          config: config,
        );
        await _bridge.openX11Display();
      }
      await refreshStatus();
    } on PlatformException catch (e) {
      if (!snapshot.distroInstalled) installState = DistroInstallState.error;
      errorMessage = e.message ?? 'Could not complete the session action';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      startingDesktop = false;
      stoppingDesktop = false;
      busy = false;
      notifyListeners();
    }
  }

  String? termuxStatus;
  double? termuxProgress;

  Future<bool> openTermux() => _bridge.openTermux();

  Future<String?> nativeSession(String mode,
      {bool confirmDownload = false, bool setupConfirmed = false}) async {
    if (busy) return null;
    busy = true;
    termuxStatus =
        confirmDownload ? 'Checking official releases…' : 'Checking Termux…';
    notifyListeners();
    try {
      return await _bridge.nativeSession(mode, displayConfig,
          confirmDownload: confirmDownload, setupConfirmed: setupConfirmed);
    } on PlatformException catch (e) {
      return e.message ?? 'Could not start Termux';
    } finally {
      busy = false;
      termuxStatus = null;
      termuxProgress = null;
      notifyListeners();
    }
  }

  Future<void> openDisplay() async {
    try {
      await _bridge.openX11Display();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open display surface';
      notifyListeners();
    }
  }

  Future<void> openBatterySettings() async {
    try {
      await _bridge.openBatterySettings();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open battery settings';
      notifyListeners();
    }
  }

  Future<void> uninstallApp() async {
    try {
      await _bridge.uninstallApp();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open app uninstaller';
      notifyListeners();
    }
  }

  Future<void> removeDistro(String distroId) async {
    if (busy) return;
    busy = true;
    removingDistroId = distroId;
    statusMessage = 'Removing ${DistroProfile.byId(distroId).name}...';
    _appendLog('Removing ${DistroProfile.byId(distroId).name} rootfs...');
    notifyListeners();
    try {
      await _bridge.removeDistro(distroId);
      if (distroId == activeContainerId) {
        installState = DistroInstallState.notInstalled;
        progress = 0;
        statusMessage = '${activeProfile.name} removed';
      }
      _appendLog('Removed ${DistroProfile.byId(distroId).name} rootfs');
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Failed to remove distro';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      busy = false;
      removingDistroId = null;
      notifyListeners();
    }
  }

  Future<void> runCommand(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return;
    _appendLog('\$ $trimmed');
    try {
      await _bridge.runShellCommand(
        distroId: activeContainerId,
        command: trimmed,
      );
    } on PlatformException catch (e) {
      _appendLog('[error] ${e.message ?? 'Command failed'}');
    }
  }

  Future<void> removeActiveDistro() async {
    await removeDistro(activeContainerId);
  }

  void clearLogs() {
    _logs.clear();
    _logVersion++;
    notifyListeners();
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'log':
        final line = event['message'] as String?;
        if (line != null && line.isNotEmpty) {
          _appendLog(line);
        }
      case 'progress':
        final stage = event['stage'] as String?;
        final value = (event['value'] as num?)?.toDouble() ?? progress;
        final message = event['message'] as String?;
        if (stage == 'termux') {
          if (termuxStatus != null) {
            termuxStatus = message;
            termuxProgress = value.clamp(0.0, 1.0);
            notifyListeners();
          }
          return;
        }
        progress = value.clamp(0.0, 1.0);
        statusMessage = message ?? statusMessage;
        installState = switch (stage) {
          'downloading' => DistroInstallState.downloading,
          'extracting' => DistroInstallState.extracting,
          'bootstrapping' => DistroInstallState.bootstrapping,
          'ready' => DistroInstallState.ready,
          'error' => DistroInstallState.error,
          _ => installState,
        };
        notifyListeners();
      case 'state':
        refreshStatus();
    }
  }

  void _appendLog(String line) {
    _logs.add(line);
    if (_logs.length > 600) {
      _logs.removeRange(0, _logs.length - 600);
    }
    _logVersion++;
    notifyListeners();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}
