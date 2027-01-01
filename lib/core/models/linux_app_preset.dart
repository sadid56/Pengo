class LinuxPackageResult {
  const LinuxPackageResult({
    required this.name,
    required this.description,
    this.installed = false,
    this.iconPath,
  });

  final String name;
  final String description;
  final bool installed;
  final String? iconPath;
}

class LinuxPackageManager {
  const LinuxPackageManager._();

  static const quickFilters = <({String label, String query})>[
    (label: 'Featured', query: ''),
    (label: 'Editor', query: 'editor'),
    (label: 'Browser', query: 'browser'),
    (label: 'Media', query: 'video'),
    (label: 'Graphics', query: 'image'),
    (label: 'Office', query: 'office'),
    (label: 'Dev', query: 'python'),
    (label: 'Security', query: 'network'),
  ];

  static String installCommand(String distroId, String packageName) {
    final safe = packageName.trim();
    if (!RegExp(r'^[a-zA-Z0-9._+-]+$').hasMatch(safe)) {
      throw ArgumentError('Invalid package name: $safe');
    }
    final base = distroId.split('-').first;
    return switch (base) {
      'fedora' =>
        'dnf install -y --setopt=optional_metadata_types= --setopt=install_weak_deps=False $safe',
      'arch' => 'pacman -Sy --noconfirm --needed $safe',
      _ =>
        'DEBIAN_FRONTEND=noninteractive apt-get -o APT::Sandbox::User=root -o Acquire::Languages=none update && apt-get install -y --no-install-recommends $safe',
    };
  }

  static String fixAllCommand(String distroId) {
    final base = distroId.split('-').first;
    return switch (base) {
      'fedora' =>
        'rpm --rebuilddb && dnf -y --setopt=optional_metadata_types= makecache --refresh && dnf -y --setopt=optional_metadata_types= check --dependencies',
      'arch' =>
        'rm -f /var/lib/pacman/db.lck && pacman-key --init && pacman-key --populate archlinuxarm && pacman -Syy',
      _ =>
        'dpkg --configure -a && DEBIAN_FRONTEND=noninteractive apt-get -o APT::Sandbox::User=root -o Acquire::Languages=none install -f -y && DEBIAN_FRONTEND=noninteractive apt-get -o APT::Sandbox::User=root -o Acquire::Languages=none update',
    };
  }
}
