enum DistroInstallState {
  notInstalled,
  downloading,
  extracting,
  bootstrapping,
  ready,
  error,
}

class RuntimeSnapshot {
  const RuntimeSnapshot({
    this.lowMemoryDevice = false,
    this.nativeReady = false,
    this.binariesReady = false,
    this.missingBinaries = const <String>[],
    this.x11Installed = false,
    this.distroInstalled = false,
    this.installInProgress = false,
    this.installResumable = false,
    this.rootfsExtracted = false,
    this.installStage,
    this.installProgress = 0,
    this.installMessage,
    this.sessionRunning = false,
    this.runningContainerId,
    this.activeAppName,
    this.archAbi = 'arm64-v8a',
    this.adrenoGpu = false,
    this.username = 'mobile',
    this.sudoPasswordSet = false,
    this.sharedStoragePath = '',
    this.externalDisplayConnected = false,
  });

  final bool lowMemoryDevice;
  final bool nativeReady;
  final bool binariesReady;
  final List<String> missingBinaries;
  final bool x11Installed;
  final bool distroInstalled;
  final bool installInProgress;
  final bool installResumable;
  final bool rootfsExtracted;
  final String? installStage;
  final double installProgress;
  final String? installMessage;
  final bool sessionRunning;
  final String? runningContainerId;
  final String? activeAppName;
  final String archAbi;
  final bool adrenoGpu;
  final String username;
  final bool sudoPasswordSet;
  final String sharedStoragePath;
  final bool externalDisplayConnected;

  factory RuntimeSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final missing = (map['missingBinaries'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    return RuntimeSnapshot(
      lowMemoryDevice: map['lowMemoryDevice'] == true,
      nativeReady: map['nativeReady'] == true,
      binariesReady: map['binariesReady'] == true,
      missingBinaries: missing,
      x11Installed: map['x11Installed'] == true,
      distroInstalled: map['distroInstalled'] == true,
      installInProgress: map['installInProgress'] == true,
      installResumable: map['installResumable'] == true,
      rootfsExtracted: map['rootfsExtracted'] == true,
      installStage: map['installStage'] as String?,
      installProgress: (map['installProgress'] as num?)?.toDouble() ?? 0,
      installMessage: map['installMessage'] as String?,
      sessionRunning: map['sessionRunning'] == true,
      runningContainerId: map['runningContainerId'] as String?,
      activeAppName: map['activeAppName'] as String?,
      archAbi: (map['archAbi'] as String?) ?? 'arm64-v8a',
      adrenoGpu: map['adrenoGpu'] == true,
      username: (map['username'] as String?) ?? 'mobile',
      sudoPasswordSet: map['sudoPasswordSet'] == true,
      sharedStoragePath: (map['sharedStoragePath'] as String?) ?? '',
      externalDisplayConnected: map['externalDisplayConnected'] == true,
    );
  }
}
