Map<dynamic, dynamic> _asMap(dynamic value) {
  if (value is Map) return value;
  return const <dynamic, dynamic>{};
}

double _asDouble(dynamic value) => value is num ? value.toDouble() : 0;

int _asInt(dynamic value) => value is num ? value.toInt() : 0;

class DeviceStats {
  const DeviceStats({
    this.cpuPercent,
    this.cpuSource = 'device',
    this.ramUsedMb = 0,
    this.ramTotalMb = 0,
    this.ramPercent = 0,
    this.cores = 1,
    this.storageFreeGb = 0,
    this.storageTotalGb = 0,
  });

  final double? cpuPercent;
  final String cpuSource;
  final double ramUsedMb;
  final double ramTotalMb;
  final double ramPercent;
  final int cores;
  final double storageFreeGb;
  final double storageTotalGb;

  factory DeviceStats.fromMap(Map<dynamic, dynamic> map) {
    return DeviceStats(
      cpuSource: map['cpuSource'] as String? ?? 'device',
      cpuPercent: (map['cpuPercent'] as num?)?.toDouble(),
      ramUsedMb: _asDouble(map['ramUsedMb']),
      ramTotalMb: _asDouble(map['ramTotalMb']),
      ramPercent: _asDouble(map['ramPercent']),
      cores: _asInt(map['cores']).clamp(1, 64).toInt(),
      storageFreeGb: _asDouble(map['storageFreeGb']),
      storageTotalGb: _asDouble(map['storageTotalGb']),
    );
  }
}

class LinuxStats {
  const LinuxStats({
    this.running = false,
    this.containerId,
    this.ramMb,
    this.storageMb,
    this.measuring = false,
  });

  final bool running;
  final String? containerId;
  final double? ramMb;
  final double? storageMb;
  final bool measuring;

  factory LinuxStats.fromMap(Map<dynamic, dynamic> map) => LinuxStats(
        running: map['running'] == true,
        containerId: map['containerId'] as String?,
        ramMb: (map['ramMb'] as num?)?.toDouble(),
        storageMb: (map['storageMb'] as num?)?.toDouble(),
        measuring: map['measuring'] == true,
      );
}

class StorageStats {
  const StorageStats(
      {this.installed = const [], this.appMb, this.measuring = false});

  final List<String> installed;
  final double? appMb;
  final bool measuring;

  factory StorageStats.fromMap(Map<dynamic, dynamic> map) => StorageStats(
        installed: (map['installed'] as List?)?.whereType<String>().toList() ??
            const [],
        appMb: (map['appMb'] as num?)?.toDouble(),
        measuring: map['measuring'] == true,
      );
}

class SystemStats {
  const SystemStats({
    this.device = const DeviceStats(),
    this.linux = const LinuxStats(),
    this.storage = const StorageStats(),
  });

  final DeviceStats device;
  final LinuxStats linux;
  final StorageStats storage;

  factory SystemStats.fromMap(Map<dynamic, dynamic> map) {
    return SystemStats(
      device: DeviceStats.fromMap(_asMap(map['device'])),
      linux: LinuxStats.fromMap(_asMap(map['linux'])),
      storage: StorageStats.fromMap(_asMap(map['storage'])),
    );
  }
}
