import 'package:linux_mobile/core/models/display_config.dart';

class DistroProfile {
  const DistroProfile({
    required this.id,
    required this.name,
    required this.shortName,
    required this.versionLabel,
    required this.brandColorValue,
    required this.listPackagesCommand,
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
  final String shortName;
  final String versionLabel;
  final int brandColorValue;
  final (String, String) listPackagesCommand;
  final String environmentName;
  final String tagline;
  final String bootstrapAsset;
  final bool available;
  final List<DesktopEnvironment> supportedDesktops;

  DesktopEnvironment resolveDesktop(DesktopEnvironment preferred) =>
      supportedDesktops.contains(preferred)
          ? preferred
          : supportedDesktops.first;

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

  static const debian = DistroProfile(
    id: 'debian',
    name: 'Debian',
    shortName: 'Debian',
    versionLabel: 'Trixie 13',
    brandColorValue: 0xFFD70A53,
    listPackagesCommand: ('apt', 'dpkg -l | tail -n 20'),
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
    shortName: 'Kali',
    versionLabel: 'Rolling',
    brandColorValue: 0xFFE53935,
    listPackagesCommand: ('apt', 'dpkg -l | tail -n 20'),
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
    shortName: 'Fedora',
    versionLabel: 'Fedora 45',
    brandColorValue: 0xFF51A2DA,
    listPackagesCommand: ('dnf', 'dnf list --installed | head -n 20'),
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
    shortName: 'Arch',
    versionLabel: 'Rolling',
    brandColorValue: 0xFF1793D1,
    listPackagesCommand: ('pacman', 'pacman -Q | head -n 20'),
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
