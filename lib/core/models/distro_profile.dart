import 'package:linux_mobile/core/models/display_config.dart';

class DistroProfile {
  const DistroProfile({
    required this.id,
    required this.name,
    required this.environmentName,
    required this.tagline,
    required this.bootstrapAsset,
    required this.available,
    required this.supportedDesktops,
  });

  static const _releaseBaseUrl =
      'https://github.com/sadid56/linux-mobile/releases/download/rootfs-latest';

  final String id;
  final String name;
  final String environmentName;
  final String tagline;
  final String bootstrapAsset;
  final bool available;
  final List<DesktopEnvironment> supportedDesktops;

  DesktopEnvironment resolveDesktop(DesktopEnvironment preferred) =>
      supportedDesktops.contains(preferred)
          ? preferred
          : supportedDesktops.first;

  String get shortName {
    if (id.startsWith('arch')) return 'Arch';
    if (id.startsWith('kali')) return 'Kali';
    return name;
  }

  String get versionLabel {
    if (id.startsWith('debian')) return 'Trixie 13';
    if (id.startsWith('fedora')) return 'Fedora 45';
    return 'Rolling';
  }

  String containerIdFor(DesktopEnvironment de) {
    final deKey = switch (de) {
      DesktopEnvironment.openbox => 'openbox',
      DesktopEnvironment.lxqt => 'lxqt',
      DesktopEnvironment.phosh => 'phosh',
      DesktopEnvironment.plasmaMobile => 'plasma',
      DesktopEnvironment.xfce4 => 'xfce4',
    };
    return '$id-$deKey';
  }

  String rootfsUrlFor(DesktopEnvironment de) {
    return '$_releaseBaseUrl/${containerIdFor(de)}-arm64.tar.gz';
  }

  (String, String) get listPackagesCommand {
    if (id.startsWith('fedora')) {
      return ('dnf', 'dnf list --installed | head -n 20');
    }
    if (id.startsWith('arch')) {
      return ('pacman', 'pacman -Q | head -n 20');
    }
    return ('apt', 'dpkg -l | tail -n 20');
  }

  static const debian = DistroProfile(
    id: 'debian',
    name: 'Debian',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Trixie 13 ARM64 desktop',
    bootstrapAsset: 'bootstrap_debian_gnome.sh',
    available: true,
    supportedDesktops: [
      DesktopEnvironment.openbox,
      DesktopEnvironment.xfce4,
      DesktopEnvironment.lxqt,
      DesktopEnvironment.plasmaMobile,
      DesktopEnvironment.phosh,
    ],
  );

  static const kali = DistroProfile(
    id: 'kali',
    name: 'Kali Linux',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Rolling ARM64 security desktop',
    bootstrapAsset: 'bootstrap_debian_gnome.sh',
    available: true,
    supportedDesktops: [
      DesktopEnvironment.openbox,
      DesktopEnvironment.xfce4,
    ],
  );

  static const fedora = DistroProfile(
    id: 'fedora',
    name: 'Fedora',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Fedora 45 ARM64 desktop',
    bootstrapAsset: 'bootstrap_fedora_gnome.sh',
    available: true,
    supportedDesktops: [
      DesktopEnvironment.openbox,
      DesktopEnvironment.xfce4,
      DesktopEnvironment.lxqt,
    ],
  );

  static const arch = DistroProfile(
    id: 'arch',
    name: 'Arch Linux',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Rolling ARM64 desktop',
    bootstrapAsset: 'bootstrap_arch_gnome.sh',
    available: true,
    supportedDesktops: [
      DesktopEnvironment.openbox,
      DesktopEnvironment.xfce4,
      DesktopEnvironment.lxqt,
    ],
  );

  static const catalog = <DistroProfile>[
    debian,
    kali,
    fedora,
    arch,
  ];

  static DistroProfile byId(String? id) {
    final normalized = id?.split('-').first;
    return catalog.firstWhere(
      (profile) => profile.id == normalized,
      orElse: () => debian,
    );
  }
}
