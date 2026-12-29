import 'package:material_ui/material_ui.dart';

class LinuxPackageResult {
  const LinuxPackageResult({
    required this.name,
    required this.description,
  });

  final String name;
  final String description;
}

class LinuxAppPreset {
  const LinuxAppPreset({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.icon,
    required this.aptPackages,
    required this.dnfPackages,
    required this.pacmanPackages,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final IconData icon;
  final String aptPackages;
  final String dnfPackages;
  final String pacmanPackages;

  String installCommandFor(String distroId) {
    final base = distroId.split('-').first;
    return switch (base) {
      'fedora' => 'dnf install -y $dnfPackages',
      'arch' => 'pacman -Sy --noconfirm --needed $pacmanPackages',
      _ =>
        'DEBIAN_FRONTEND=noninteractive apt-get update && apt-get install -y --no-install-recommends $aptPackages',
    };
  }

  static String installPackageCommand(String distroId, String packageName) {
    final safe = packageName.trim();
    if (!RegExp(r'^[a-zA-Z0-9._+-]+$').hasMatch(safe)) {
      throw ArgumentError('Invalid package name: $safe');
    }
    final base = distroId.split('-').first;
    return switch (base) {
      'fedora' => 'dnf install -y $safe',
      'arch' => 'pacman -Sy --noconfirm --needed $safe',
      _ =>
        'DEBIAN_FRONTEND=noninteractive apt-get update && apt-get install -y --no-install-recommends $safe',
    };
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        description.toLowerCase().contains(q) ||
        category.toLowerCase().contains(q) ||
        aptPackages.toLowerCase().contains(q) ||
        dnfPackages.toLowerCase().contains(q) ||
        pacmanPackages.toLowerCase().contains(q);
  }

  static const categories = <String>[
    'All',
    'Development',
    'Creative',
    'Office',
    'Media',
    'Internet',
    'Utilities',
    'Security',
  ];

  static const catalog = <LinuxAppPreset>[
    LinuxAppPreset(
      id: 'dev-python',
      name: 'Python & Git Dev Kit',
      description: 'Python 3, pip, Git, and C/C++ build tools',
      category: 'Development',
      icon: Icons.code_rounded,
      aptPackages: 'git python3 python3-pip build-essential',
      dnfPackages: 'git python3 python3-pip gcc make',
      pacmanPackages: 'git python python-pip base-devel',
    ),
    LinuxAppPreset(
      id: 'nodejs',
      name: 'Node.js & npm',
      description: 'JavaScript runtime and package manager',
      category: 'Development',
      icon: Icons.javascript_rounded,
      aptPackages: 'nodejs npm',
      dnfPackages: 'nodejs npm',
      pacmanPackages: 'nodejs npm',
    ),
    LinuxAppPreset(
      id: 'geany',
      name: 'Geany IDE',
      description: 'Fast, lightweight GUI code editor for ARM64',
      category: 'Development',
      icon: Icons.edit_note_rounded,
      aptPackages: 'geany',
      dnfPackages: 'geany',
      pacmanPackages: 'geany',
    ),
    LinuxAppPreset(
      id: 'neovim',
      name: 'Neovim & tmux',
      description: 'Modern terminal editor and multiplexer',
      category: 'Development',
      icon: Icons.terminal_rounded,
      aptPackages: 'neovim tmux',
      dnfPackages: 'neovim tmux',
      pacmanPackages: 'neovim tmux',
    ),
    LinuxAppPreset(
      id: 'rust',
      name: 'Rust (rustc & cargo)',
      description: 'Systems programming toolchain and package manager',
      category: 'Development',
      icon: Icons.precision_manufacturing_rounded,
      aptPackages: 'rustc cargo',
      dnfPackages: 'rust cargo',
      pacmanPackages: 'rust',
    ),
    LinuxAppPreset(
      id: 'golang',
      name: 'Go (Golang)',
      description: 'Go compiler and standard developer tools',
      category: 'Development',
      icon: Icons.integration_instructions_rounded,
      aptPackages: 'golang',
      dnfPackages: 'golang',
      pacmanPackages: 'go',
    ),
    LinuxAppPreset(
      id: 'sqlite',
      name: 'SQLite & DB Browser',
      description: 'SQLite CLI and visual database manager',
      category: 'Development',
      icon: Icons.storage_rounded,
      aptPackages: 'sqlite3 sqlitebrowser',
      dnfPackages: 'sqlite sqlitebrowser',
      pacmanPackages: 'sqlite sqlitebrowser',
    ),
    LinuxAppPreset(
      id: 'gimp',
      name: 'GIMP',
      description: 'Image editing and photo retouching suite',
      category: 'Creative',
      icon: Icons.brush_rounded,
      aptPackages: 'gimp',
      dnfPackages: 'gimp',
      pacmanPackages: 'gimp',
    ),
    LinuxAppPreset(
      id: 'inkscape',
      name: 'Inkscape',
      description: 'Vector graphics and SVG editor',
      category: 'Creative',
      icon: Icons.draw_rounded,
      aptPackages: 'inkscape',
      dnfPackages: 'inkscape',
      pacmanPackages: 'inkscape',
    ),
    LinuxAppPreset(
      id: 'krita',
      name: 'Krita',
      description: 'Digital painting and illustration studio',
      category: 'Creative',
      icon: Icons.palette_rounded,
      aptPackages: 'krita',
      dnfPackages: 'krita',
      pacmanPackages: 'krita',
    ),
    LinuxAppPreset(
      id: 'blender',
      name: 'Blender',
      description: '3D modeling and animation studio',
      category: 'Creative',
      icon: Icons.view_in_ar_rounded,
      aptPackages: 'blender',
      dnfPackages: 'blender',
      pacmanPackages: 'blender',
    ),
    LinuxAppPreset(
      id: 'audacity',
      name: 'Audacity',
      description: 'Multi-track audio recorder and editor',
      category: 'Creative',
      icon: Icons.graphic_eq_rounded,
      aptPackages: 'audacity',
      dnfPackages: 'audacity',
      pacmanPackages: 'audacity',
    ),
    LinuxAppPreset(
      id: 'libreoffice',
      name: 'LibreOffice',
      description: 'Documents, spreadsheets, and presentations',
      category: 'Office',
      icon: Icons.description_rounded,
      aptPackages: 'libreoffice',
      dnfPackages: 'libreoffice',
      pacmanPackages: 'libreoffice-fresh',
    ),
    LinuxAppPreset(
      id: 'evince',
      name: 'Document Viewer (PDF)',
      description: 'Lightweight PDF, DjVu, and PostScript reader',
      category: 'Office',
      icon: Icons.picture_as_pdf_rounded,
      aptPackages: 'evince',
      dnfPackages: 'evince',
      pacmanPackages: 'evince',
    ),
    LinuxAppPreset(
      id: 'vlc',
      name: 'VLC Media Player',
      description: 'Play local video and audio files',
      category: 'Media',
      icon: Icons.play_circle_outline_rounded,
      aptPackages: 'vlc',
      dnfPackages: 'vlc',
      pacmanPackages: 'vlc',
    ),
    LinuxAppPreset(
      id: 'mpv',
      name: 'MPV Video Player',
      description: 'Ultra-lightweight video player for mobile CPUs',
      category: 'Media',
      icon: Icons.smart_display_rounded,
      aptPackages: 'mpv',
      dnfPackages: 'mpv',
      pacmanPackages: 'mpv',
    ),
    LinuxAppPreset(
      id: 'ffmpeg',
      name: 'FFmpeg',
      description: 'Video and audio conversion toolkit',
      category: 'Media',
      icon: Icons.movie_filter_rounded,
      aptPackages: 'ffmpeg',
      dnfPackages: 'ffmpeg-free',
      pacmanPackages: 'ffmpeg',
    ),
    LinuxAppPreset(
      id: 'chromium',
      name: 'Chromium Browser',
      description: 'Open-source web browser alternative to Firefox',
      category: 'Internet',
      icon: Icons.public_rounded,
      aptPackages: 'chromium',
      dnfPackages: 'chromium',
      pacmanPackages: 'chromium',
    ),
    LinuxAppPreset(
      id: 'filezilla',
      name: 'FileZilla',
      description: 'FTP, FTPS, and SFTP file transfer client',
      category: 'Internet',
      icon: Icons.cloud_upload_rounded,
      aptPackages: 'filezilla',
      dnfPackages: 'filezilla',
      pacmanPackages: 'filezilla',
    ),
    LinuxAppPreset(
      id: 'cli-tools',
      name: 'htop & fastfetch',
      description: 'System monitor and terminal info tools',
      category: 'Utilities',
      icon: Icons.monitor_heart_outlined,
      aptPackages: 'htop fastfetch',
      dnfPackages: 'htop fastfetch',
      pacmanPackages: 'htop fastfetch',
    ),
    LinuxAppPreset(
      id: 'archive-tools',
      name: 'Archive & Network CLI',
      description: 'curl, wget, unzip, 7-Zip, and OpenSSH client',
      category: 'Utilities',
      icon: Icons.folder_zip_rounded,
      aptPackages: 'curl wget unzip p7zip-full openssh-client',
      dnfPackages: 'curl wget unzip p7zip openssh-clients',
      pacmanPackages: 'curl wget unzip p7zip openssh',
    ),
    LinuxAppPreset(
      id: 'nmap',
      name: 'Nmap & Netcat',
      description: 'Network scanner and TCP/UDP diagnostics',
      category: 'Security',
      icon: Icons.radar_rounded,
      aptPackages: 'nmap netcat-openbsd',
      dnfPackages: 'nmap nmap-ncat',
      pacmanPackages: 'nmap openbsd-netcat',
    ),
    LinuxAppPreset(
      id: 'wireshark',
      name: 'Wireshark',
      description: 'Network protocol and packet analyzer',
      category: 'Security',
      icon: Icons.security_rounded,
      aptPackages: 'wireshark',
      dnfPackages: 'wireshark',
      pacmanPackages: 'wireshark-qt',
    ),
  ];
}
