import 'package:pengo/core/services/terminal_session.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pengo/core/models/display_config.dart';
import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/models/linux_app_preset.dart';
import 'package:pengo/core/models/runtime_state.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/core/services/linux_bridge.dart';
import 'package:pengo/design_system/theme.dart';

enum DownloadJobStatus { queued, active, completed, failed }

class DownloadJob {
  DownloadJob({
    required this.containerId,
    required this.distroId,
    required this.distroName,
    required this.deLabel,
    required this.rootfsUrl,
    this.status = DownloadJobStatus.queued,
    this.stage = DistroInstallState.notInstalled,
    this.progress = 0,
    this.message = 'Queued',
  });

  final String containerId;
  final String distroId;
  final String distroName;
  final String deLabel;
  final String rootfsUrl;
  DownloadJobStatus status;
  DistroInstallState stage;
  double progress;
  String message;
  String? sizeHint;

  String get displayName => '$distroName · $deLabel';
}

class LinuxController extends ChangeNotifier {
  LinuxController(this._bridge);

  final LinuxBridge _bridge;
  final _shells = <String, TerminalSession>{};
  TerminalSession get terminal => _shells.putIfAbsent(
        activeContainerId,
        () {
          final session = TerminalSession(
            _bridge,
            activeContainerId,
            lowMemory: snapshot.lowMemoryDevice,
          );
          session.addListener(notifyListeners);
          return session;
        },
      );

  List<String> get runningTerminalIds => _shells.entries
      .where((e) => e.value.running)
      .map((e) => e.key)
      .toList(growable: false);

  Future<void> quitTerminal(String containerId) async {
    final session = _shells[containerId];
    if (session == null) return;
    await session.quit();
    notifyListeners();
  }

  Future<void> switchToContainer(String containerId) async {
    final targetDistro = DistroProfile.byId(containerId);
    DesktopEnvironment? targetDe;
    for (final de in targetDistro.supportedDesktops) {
      if (targetDistro.containerIdFor(de) == containerId) {
        targetDe = de;
        break;
      }
    }
    if (activeProfile.id != targetDistro.id) {
      await selectDistro(targetDistro);
    }
    if (targetDe != null && displayConfig.desktopEnvironment != targetDe) {
      await updateDisplayConfig(
        displayConfig.copyWith(desktopEnvironment: targetDe),
      );
    }
  }

  StreamSubscription<Map<String, dynamic>>? _eventSub;

  DistroProfile activeProfile = DistroProfile.debian;
  RuntimeSnapshot snapshot = const RuntimeSnapshot();
  DisplayConfig displayConfig = const DisplayConfig();
  DistroInstallState installState = DistroInstallState.notInstalled;
  ThemeMode themeMode = ThemeMode.system;
  AppColorPalette colorPalette = AppColorPalette.play;
  bool animationsEnabled = true;
  final Map<String, DesktopEnvironment> _deByDistro = {};

  double progress = 0;
  String statusMessage = 'Ready to set up Debian';
  String? errorMessage;
  bool busy = false;
  String? removingDistroId;
  int removeDeletedBytes = 0;
  int removeTotalBytes = 0;
  bool shellCommandRunning = false;
  String? installingPackageName;
  final List<DownloadJob> downloadQueue = <DownloadJob>[];
  String? _lastCompletedNotice;

  DownloadJob? get activeDownload {
    for (final job in downloadQueue) {
      if (job.status == DownloadJobStatus.active) return job;
    }
    return null;
  }

  double get aggregateDownloadProgress {
    final active = downloadQueue
        .where((j) => j.status == DownloadJobStatus.active)
        .toList();
    if (active.isEmpty) return 0;
    final sum = active.fold<double>(0, (acc, j) => acc + j.progress);
    return (sum / active.length).clamp(0.0, 1.0);
  }

  int get pendingDownloadsCount => downloadQueue
      .where((j) =>
          j.status == DownloadJobStatus.active ||
          j.status == DownloadJobStatus.queued)
      .length;

  bool get hasActiveDownloads => pendingDownloadsCount > 0;

  DownloadJob? downloadJobFor(String containerId) {
    for (final job in downloadQueue) {
      if (job.containerId == containerId &&
          (job.status == DownloadJobStatus.active ||
              job.status == DownloadJobStatus.queued)) {
        return job;
      }
    }
    return null;
  }

  DownloadJob? activeDownloadForDistro(String distroId) {
    for (final job in downloadQueue) {
      if (job.distroId == distroId && job.status == DownloadJobStatus.active) {
        return job;
      }
    }
    return null;
  }

  List<DownloadJob> activeDownloadsForDistro(String distroId) => [
        for (final job in downloadQueue)
          if (job.distroId == distroId &&
              (job.status == DownloadJobStatus.active ||
                  job.status == DownloadJobStatus.queued))
            job,
      ];

  bool isContainerInstalling(String containerId) =>
      downloadJobFor(containerId) != null ||
      (containerId == activeContainerId && snapshot.installInProgress);

  String? consumeCompletedNotice() {
    final msg = _lastCompletedNotice;
    _lastCompletedNotice = null;
    return msg;
  }

  void clearFinishedDownloads() {
    downloadQueue.removeWhere((j) =>
        j.status == DownloadJobStatus.completed ||
        j.status == DownloadJobStatus.failed);
    notifyListeners();
  }

  final Map<String, List<String>> _logsByContainer = <String, List<String>>{};
  List<String> get logs =>
      List.unmodifiable(_logsByContainer[activeContainerId] ?? const []);
  final logVersion = ValueNotifier<int>(0);
  final installProgressVersion = ValueNotifier<int>(0);
  final removalProgressVersion = ValueNotifier<int>(0);
  late final Listenable downloadChanges =
      Listenable.merge([this, installProgressVersion]);
  final themeVersion = ValueNotifier<int>(0);
  bool _useDeviceResolutionDefault = false;

  bool get isReady =>
      snapshot.distroInstalled && installState == DistroInstallState.ready;

  bool get isInstalling =>
      isContainerInstalling(activeContainerId) ||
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
    _useDeviceResolutionDefault = !prefs.containsKey('reduceResolution');
    activeProfile = DistroProfile.byId(prefs.getString('activeDistroId'));
    final legacyDe =
        DesktopEnvironment.fromCode(prefs.getString('desktopEnvironment'));
    _deByDistro.clear();
    for (final profile in DistroProfile.catalog) {
      final saved = prefs.getString('de_${profile.id}');
      _deByDistro[profile.id] = profile.resolveDesktop(
        saved != null ? DesktopEnvironment.fromCode(saved) : legacyDe,
      );
    }
    displayConfig = DisplayConfig(
      profile: PerformanceProfile.values.firstWhere(
        (profile) => profile.name == prefs.getString('performanceProfile'),
        orElse: () => PerformanceProfile.auto,
      ),
      shortcuts: prefs.getBool('shortcuts') ?? true,
      reduceResolution: prefs.getBool('reduceResolution') ?? false,
      scalePercent: prefs.getInt('scalePercent') ?? 100,
      touchMode: TouchInputMode.fromCode(prefs.getString('touchMode')),
      desktopEnvironment: _deByDistro[activeProfile.id] ??
          activeProfile.resolveDesktop(legacyDe),
      audioEnabled: prefs.getBool('audioEnabled') ?? true,
      displayTarget: prefs.getString('displayTarget') ?? ':0',
      mouseHelper: prefs.getBool('mouseHelper') ?? false,
      tapToMove: prefs.getBool('tapToMove') ?? true,
      invertScrolling: prefs.getBool('invertScrolling') ?? false,
      pointerCapture: prefs.getBool('pointerCapture') ?? false,
      scaleTouchpad: prefs.getBool('scaleTouchpad') ?? true,
      shareStorage: prefs.getBool('shareStorage') ?? true,
      gpuAcceleration: prefs.getBool('gpuAcceleration') ?? true,
    );
    final savedTheme = prefs.getString('themeMode');
    themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    colorPalette = AppColorPalette.fromName(prefs.getString('colorPalette'));
    animationsEnabled = prefs.getBool('animationsEnabled') ?? true;
    themeVersion.value++;
  }

  Future<void> selectDistro(DistroProfile profile) async {
    if (startingDesktop || stoppingDesktop || busy) return;
    if (activeProfile.id == profile.id) return;
    _deByDistro[activeProfile.id] = displayConfig.desktopEnvironment;
    activeProfile = profile;
    _resetDesktop();
    final savedDe = _deByDistro[profile.id] ?? profile.supportedDesktops.first;
    final nextDe = profile.resolveDesktop(savedDe);
    displayConfig = displayConfig.copyWith(
      desktopEnvironment: nextDe,
    );
    final activeJob = downloadJobFor(activeContainerId);
    progress = activeJob?.progress ?? 0;
    errorMessage = null;
    installState = activeJob?.stage ?? DistroInstallState.notInstalled;
    statusMessage = activeJob?.message ?? 'Ready to set up ${profile.name}';
    logVersion.value++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activeDistroId', profile.id);
    await prefs.setString(
        'desktopEnvironment', displayConfig.desktopEnvironment.code);
    await refreshStatus();
  }

  Future<void> updateDisplayConfig(DisplayConfig updated) async {
    if (!activeProfile.supportedDesktops.contains(updated.desktopEnvironment)) {
      throw ArgumentError('Unsupported desktop for ${activeProfile.name}');
    }
    final deChanged =
        updated.desktopEnvironment != displayConfig.desktopEnvironment;
    final pointerChanged = updated.profile != displayConfig.profile ||
        updated.touchMode != displayConfig.touchMode ||
        updated.mouseHelper != displayConfig.mouseHelper ||
        updated.tapToMove != displayConfig.tapToMove ||
        updated.invertScrolling != displayConfig.invertScrolling ||
        updated.pointerCapture != displayConfig.pointerCapture ||
        updated.shortcuts != displayConfig.shortcuts ||
        updated.reduceResolution != displayConfig.reduceResolution ||
        updated.scaleTouchpad != displayConfig.scaleTouchpad;
    if (deChanged) {
      _deByDistro[activeProfile.id] = updated.desktopEnvironment;
      _resetDesktop();
      logVersion.value++;
    }
    _useDeviceResolutionDefault = false;
    displayConfig = updated;
    notifyListeners();
    if (deChanged) {
      await refreshStatus();
    } else if (pointerChanged) {
      await _bridge.applyPointerPrefs(updated);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('performanceProfile', updated.profile.name);
    await prefs.setBool('shortcuts', updated.shortcuts);
    await prefs.setBool('reduceResolution', updated.reduceResolution);
    await prefs.setInt('scalePercent', updated.scalePercent);
    await prefs.setString('touchMode', updated.touchMode.code);
    await prefs.setString(
      'desktopEnvironment',
      updated.desktopEnvironment.code,
    );
    await prefs.setString(
      'de_${activeProfile.id}',
      updated.desktopEnvironment.code,
    );
    await prefs.setBool('audioEnabled', updated.audioEnabled);
    await prefs.setString('displayTarget', updated.displayTarget);
    await prefs.setBool('mouseHelper', updated.mouseHelper);
    await prefs.setBool('tapToMove', updated.tapToMove);
    await prefs.setBool('invertScrolling', updated.invertScrolling);
    await prefs.setBool('pointerCapture', updated.pointerCapture);
    await prefs.setBool('scaleTouchpad', updated.scaleTouchpad);
    await prefs.setBool('shareStorage', updated.shareStorage);
    await prefs.setBool('gpuAcceleration', updated.gpuAcceleration);
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    themeMode = mode;
    themeVersion.value++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('themeMode', mode.name);
  }

  Future<void> updateColorPalette(AppColorPalette palette) async {
    if (colorPalette == palette) return;
    colorPalette = palette;
    themeVersion.value++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('colorPalette', palette.name);
  }

  Future<void> updateAnimationsEnabled(bool enabled) async {
    animationsEnabled = enabled;
    themeVersion.value++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('animationsEnabled', enabled);
  }

  String get activeContainerId =>
      activeProfile.containerIdFor(displayConfig.desktopEnvironment);

  void _resetDesktop() {
    _checkedContainer = null;
    snapshot = RuntimeSnapshot(
      lowMemoryDevice: snapshot.lowMemoryDevice,
      binariesReady: snapshot.binariesReady,
      missingBinaries: snapshot.missingBinaries,
      x11Installed: snapshot.x11Installed,
      nativeReady: snapshot.nativeReady,
      archAbi: snapshot.archAbi,
      runningContainerId: snapshot.runningContainerId,
      sessionRunning: snapshot.runningContainerId == activeContainerId,
    );
    installState = DistroInstallState.notInstalled;
    progress = 0;
  }

  String? _checkedContainer;
  bool get checkingDesktop => _checkedContainer != activeContainerId;

  Future<void> refreshStatus() async {
    final id = activeContainerId;
    try {
      final result = await _bridge.getRuntimeSnapshot(id);
      if (id != activeContainerId) return;
      snapshot = result;
      if (_useDeviceResolutionDefault) {
        displayConfig =
            displayConfig.copyWith(reduceResolution: result.lowMemoryDevice);
        _useDeviceResolutionDefault = false;
      }
      _checkedContainer = id;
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
              ? 'Tap Resume to finish setup'
              : 'Tap Resume to resume setup';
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
      snapshot.runningContainerId == null &&
      !snapshot.sessionRunning &&
      !isInstalling;

  Future<void> selectRuntime(bool native) async {
    if (busy ||
        isInstalling ||
        snapshot.runningContainerId != null ||
        snapshot.sessionRunning) {
      return;
    }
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

  bool startingDesktop = false;
  bool stoppingDesktop = false;
  final _cancelling = <String>{};
  bool isCancelling(String id) => _cancelling.contains(id);

  Future<bool> cancelInstall() => cancelDownload(activeContainerId);

  Future<bool> cancelDownload(String containerId) async {
    if (!_cancelling.add(containerId)) return false;
    final job = downloadJobFor(containerId);
    errorMessage = null;
    notifyListeners();
    try {
      if (job?.status != DownloadJobStatus.queued) {
        await _bridge.cancelInstall(containerId);
      }
      if (job != null) downloadQueue.remove(job);
      if (containerId == activeContainerId) {
        progress = 0;
        installState = DistroInstallState.notInstalled;
        statusMessage = '';
        if (job?.status != DownloadJobStatus.queued) await refreshStatus();
      }
      return true;
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not cancel setup';
      return false;
    } finally {
      _cancelling.remove(containerId);
      notifyListeners();
    }
  }

  Future<void> enqueueInstall(
    DistroProfile profile,
    DesktopEnvironment de,
  ) async {
    final containerId = profile.containerIdFor(de);
    if (downloadJobFor(containerId) != null) return;
    downloadQueue.removeWhere((j) =>
        j.containerId == containerId &&
        (j.status == DownloadJobStatus.completed ||
            j.status == DownloadJobStatus.failed));
    final job = DownloadJob(
      containerId: containerId,
      distroId: profile.id,
      distroName: profile.shortName,
      deLabel: de.label,
      rootfsUrl: profile.rootfsUrlFor(de),
      status: DownloadJobStatus.active,
      stage: DistroInstallState.downloading,
      progress: 0,
      message: 'Preparing ${profile.shortName} · ${de.label}…',
    );
    downloadQueue.add(job);
    errorMessage = null;
    if (containerId == activeContainerId) {
      progress = 0;
      installState = DistroInstallState.downloading;
      statusMessage = job.message;
    }
    notifyListeners();
    await _runDownloadJob(job);
  }

  Future<void> _runDownloadJob(DownloadJob job) async {
    try {
      await _bridge.installDistro(
        distroId: job.containerId,
        rootfsUrl: job.rootfsUrl,
      );
      if (!downloadQueue.contains(job)) return;
      if (job.containerId == activeContainerId) {
        await refreshStatus();
      }
      job.status = DownloadJobStatus.completed;
      job.stage = DistroInstallState.ready;
      job.progress = 1.0;
      job.message = 'Ready to use';
      _lastCompletedNotice = '${job.displayName} is ready to use';
      if (job.containerId == activeContainerId) {
        progress = 1.0;
        installState = DistroInstallState.ready;
        statusMessage = '${job.displayName} ready';
      }
      notifyListeners();
    } on PlatformException catch (e) {
      if (!downloadQueue.contains(job)) return;
      job.status = DownloadJobStatus.failed;
      job.stage = DistroInstallState.error;
      job.message = e.message ?? 'Installation failed';
      errorMessage = job.message;
      if (job.containerId == activeContainerId) {
        installState = DistroInstallState.error;
      }
      _appendLog('[error] ${job.message}', containerId: job.containerId);
      notifyListeners();
    }
  }

  Future<void> toggleSession() async {
    if (busy) return;
    if (!snapshot.sessionRunning && !snapshot.distroInstalled) {
      if (isContainerInstalling(activeContainerId)) return;
      await enqueueInstall(activeProfile, displayConfig.desktopEnvironment);
      return;
    }
    final owner = snapshot.runningContainerId;
    if (owner != null && owner != activeContainerId) {
      errorMessage = 'Stop $owner before starting another desktop.';
      notifyListeners();
      return;
    }
    busy = true;
    errorMessage = null;
    final profile = activeProfile;
    final config = displayConfig;
    notifyListeners();
    try {
      if (snapshot.sessionRunning) {
        stoppingDesktop = true;
        notifyListeners();
        await _bridge.stopSession(activeContainerId);
      } else {
        startingDesktop = true;
        notifyListeners();
        await _bridge.startSession(
          distroId: profile.containerIdFor(config.desktopEnvironment),
          config: config,
          themeMode: themeMode.name,
        );
        await _bridge.openX11Display();
      }
      await refreshStatus();
    } on PlatformException catch (e) {
      if (stoppingDesktop) {
        await refreshStatus();
      }
      errorMessage = e.message ?? 'Could not complete the session action';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      startingDesktop = false;
      stoppingDesktop = false;
      busy = false;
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
    removeDeletedBytes = 0;
    removeTotalBytes = 0;
    statusMessage = 'Removing ${DistroProfile.byId(distroId).name}...';
    _appendLog('Removing ${DistroProfile.byId(distroId).name} rootfs...',
        containerId: distroId);
    notifyListeners();
    try {
      try {
        await _shells[distroId]?.closeForRemoval();
      } on TimeoutException {
        throw PlatformException(
            code: 'TERMINAL_BUSY',
            message: 'Exit the terminal before removing this container.');
      }
      _shells.remove(distroId)?.dispose();
      await _bridge.removeDistro(distroId);
      _logsByContainer.remove(distroId);
      if (distroId == activeContainerId) {
        installState = DistroInstallState.notInstalled;
        progress = 0;
        statusMessage = '${activeProfile.name} removed';
        logVersion.value++;
      }
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Failed to remove distro';
      _appendLog('[error] ${errorMessage!}', containerId: distroId);
    } finally {
      busy = false;
      removingDistroId = null;
      removeDeletedBytes = 0;
      removeTotalBytes = 0;
      notifyListeners();
    }
  }

  Future<void> runCommand(String command, {bool asRoot = false}) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return;
    _appendLog('${asRoot ? '#' : '\$'} $trimmed');
    try {
      await _bridge.runShellCommand(
        distroId: activeContainerId,
        command: trimmed,
        asRoot: asRoot,
      );
    } on PlatformException catch (e) {
      _appendLog('[error] ${e.message ?? 'Command failed'}');
    }
  }

  Future<void> installPackage(String packageName) async {
    final cmd =
        LinuxPackageManager.installCommand(activeProfile.id, packageName);
    installingPackageName = packageName;
    shellCommandRunning = true;
    notifyListeners();
    _appendLog('[apps] Installing $packageName...');
    await runCommand(cmd, asRoot: true);
  }

  Future<void> fixPackages() async {
    final cmd = LinuxPackageManager.fixAllCommand(activeProfile.id);
    installingPackageName = 'fix-all';
    shellCommandRunning = true;
    notifyListeners();
    _appendLog('[apps] Repairing package database and metadata...');
    await runCommand(cmd, asRoot: true);
  }

  Future<void> cancelShellCommand() async {
    try {
      await _bridge.cancelShellCommand(activeContainerId);
    } on PlatformException catch (e) {
      _appendLog('[error] ${e.message ?? 'Could not cancel command'}');
    } finally {
      shellCommandRunning = false;
      installingPackageName = null;
      notifyListeners();
    }
  }

  Future<List<LinuxPackageResult>> searchPackages(String query) async {
    final rows = await _bridge.searchPackages(
      distroId: activeContainerId,
      query: query.trim(),
    );
    return rows
        .map((row) => LinuxPackageResult(
              name: row['name'] ?? '',
              description: row['description'] ?? '',
              installed: row['installed'] == 'true',
              iconPath: row['iconPath'],
            ))
        .where((item) => item.name.isNotEmpty)
        .toList();
  }

  Future<String?> setSudoPassword(
    String? password, {
    String? currentPassword,
  }) async {
    try {
      await _bridge.setSudoPassword(
        password,
        distroId: activeContainerId,
        currentPassword: currentPassword,
      );
      await refreshStatus();
      return null;
    } on PlatformException catch (e) {
      return e.message ?? 'Could not update sudo password';
    }
  }

  Future<String?> setLinuxAccount({
    required String username,
    String? password,
  }) async {
    try {
      await _bridge.setLinuxAccount(
          distroId: activeContainerId, username: username, password: password);
      await refreshStatus();
      return errorMessage;
    } on PlatformException catch (e) {
      return e.message ?? 'Could not save Linux account';
    }
  }

  Future<void> removeActiveDistro() async {
    await removeDistro(activeContainerId);
  }

  void clearLogs() {
    _logsByContainer.remove(activeContainerId);
    logVersion.value++;
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'log':
        final line = event['message'] as String?;
        final targetId = event['distroId'] as String?;
        if (line != null && line.isNotEmpty) {
          _appendLog(line, containerId: targetId);
        }
      case 'install_size':
        final id = event['distroId'] as String?;
        final job = id == null ? null : downloadJobFor(id);
        if (job == null) return;
        int mb(String key) => ((event[key] as num) / 1048576).ceil();
        job.sizeHint =
            "${mb('download')} MB to download · ${mb('required')} MB needed · ${mb('free')} MB free";
        installProgressVersion.value++;
      case 'progress':
        final wasInstalling = isInstalling;
        final targetId = event['distroId'] as String?;
        if (isCancelling(targetId ?? activeContainerId)) return;
        final stage = event['stage'] as String?;
        final value = (event['value'] as num?)?.toDouble();
        final message = event['message'] as String?;
        if (stage == 'termux') return;
        final nextState = switch (stage) {
          'downloading' => DistroInstallState.downloading,
          'extracting' => DistroInstallState.extracting,
          'bootstrapping' => DistroInstallState.bootstrapping,
          'ready' => DistroInstallState.ready,
          'error' => DistroInstallState.error,
          _ => null,
        };
        final job =
            targetId != null ? downloadJobFor(targetId) : activeDownload;
        if (job != null) {
          if (value != null) job.progress = value.clamp(0.0, 1.0);
          if (message != null) job.message = message;
          if (nextState != null) job.stage = nextState;
        }
        if (targetId == null || targetId == activeContainerId) {
          if (value != null) progress = value.clamp(0.0, 1.0);
          if (message != null) statusMessage = message;
          if (nextState != null) installState = nextState;
        }
        if (wasInstalling != isInstalling) {
          notifyListeners();
        } else {
          installProgressVersion.value++;
        }
      case 'remove_progress':
        final targetId = event['distroId'] as String?;
        if (targetId != null && targetId == removingDistroId) {
          removeDeletedBytes = (event['deletedBytes'] as num?)?.toInt() ?? 0;
          removeTotalBytes = (event['totalBytes'] as num?)?.toInt() ?? 0;
          removalProgressVersion.value++;
        }
      case 'shell_command':
        final targetId = event['distroId'] as String?;
        if (targetId == null || targetId == activeContainerId) {
          final running = event['running'] == true;
          shellCommandRunning = running;
          if (!running) installingPackageName = null;
          notifyListeners();
        }
      case 'state':
        refreshStatus();
    }
  }

  void _appendLog(String line, {String? containerId}) {
    final id = containerId ?? activeContainerId;
    final list = _logsByContainer.putIfAbsent(id, () => <String>[]);
    list.add(line);
    if (list.length > 600) {
      list.removeRange(0, list.length - 600);
    }
    if (id == activeContainerId) {
      logVersion.value++;
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    for (final shell in _shells.values) {
      shell.dispose();
    }
    logVersion.dispose();
    installProgressVersion.dispose();
    removalProgressVersion.dispose();
    themeVersion.dispose();
    super.dispose();
  }
}
