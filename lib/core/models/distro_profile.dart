import 'package:linux_mobile/core/models/display_config.dart';

class DistroProfile {
  const DistroProfile({
    required this.id,
    required this.name,
    required this.environmentName,
    required this.tagline,
    required this.bootstrapAsset,
    required this.available,
  });

  static const _releaseBaseUrl =
      'https://github.com/sadid56/linux-mobile/releases/download/rootfs-latest';

  final String id;
  final String name;
  final String environmentName;
  final String tagline;
  final String bootstrapAsset;
  final bool available;

  String get shortName => id.startsWith('arch') ? 'Arch' : name;

  String get versionLabel {
    if (id.startsWith('debian')) return 'Trixie 13';
    if (id.startsWith('ubuntu')) return 'Resolute 26.04';
    if (id.startsWith('fedora')) return 'Fedora 45';
    return 'Rolling';
  }

  String get updateCommand {
    if (id.startsWith('fedora')) return 'sudo dnf upgrade -y';
    if (id.startsWith('arch')) return 'sudo pacman -Syu --noconfirm';
    return 'sudo apt-get update && sudo apt-get upgrade -y';
  }

  String rootfsUrlFor(DesktopEnvironment de) {
    final distroKey = id.substring(0, id.indexOf('-'));
    final deKey = switch (de) {
      DesktopEnvironment.phosh => 'phosh',
      DesktopEnvironment.plasmaMobile => 'plasma',
      DesktopEnvironment.gnomeWayland => 'gnome',
      _ => 'xfce4',
    };
    return '$_releaseBaseUrl/$distroKey-$deKey-arm64.tar.gz';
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

  static const debianGnome = DistroProfile(
    id: 'debian-gnome',
    name: 'Debian',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Trixie 13 ARM64 desktop',
    bootstrapAsset: 'bootstrap_debian_gnome.sh',
    available: true,
  );

  static const ubuntuGnome = DistroProfile(
    id: 'ubuntu-gnome',
    name: 'Ubuntu',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Resolute 26.04 LTS ARM64 desktop',
    bootstrapAsset: 'bootstrap_ubuntu_gnome.sh',
    available: true,
  );

  static const fedoraGnome = DistroProfile(
    id: 'fedora-gnome',
    name: 'Fedora',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Fedora 45 ARM64 desktop',
    bootstrapAsset: 'bootstrap_fedora_gnome.sh',
    available: true,
  );

  static const archGnome = DistroProfile(
    id: 'arch-gnome',
    name: 'Arch Linux',
    environmentName: 'Linux Desktop',
    tagline: 'Pre-built Rolling ARM64 desktop',
    bootstrapAsset: 'bootstrap_arch_gnome.sh',
    available: true,
  );

  static const catalog = <DistroProfile>[
    debianGnome,
    ubuntuGnome,
    fedoraGnome,
    archGnome,
  ];

  static DistroProfile byId(String? id) {
    return catalog.firstWhere(
      (profile) => profile.id == id,
      orElse: () => debianGnome,
    );
  }
}
