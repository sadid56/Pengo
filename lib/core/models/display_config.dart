enum TouchInputMode {
  directTouch('direct', 'Direct Touch'),
  trackpad('trackpad', 'Trackpad');

  const TouchInputMode(this.code, this.label);
  final String code;
  final String label;

  static TouchInputMode fromCode(String? value) {
    return TouchInputMode.values.firstWhere(
      (mode) => mode.code == value,
      orElse: () => TouchInputMode.directTouch,
    );
  }
}

enum GpuMode {
  auto('auto', 'Auto'),
  software('software', 'CPU (llvmpipe)'),
  turnip('turnip', 'Turnip + Zink'),
  virgl('virgl', 'VirGL');

  const GpuMode(this.code, this.label);
  final String code;
  final String label;

  static GpuMode fromCode(String? value) {
    return GpuMode.values.firstWhere(
      (mode) => mode.code == value,
      orElse: () => GpuMode.auto,
    );
  }
}

enum DesktopEnvironment {
  xfce4('xfce4', 'XFCE4'),
  plasmaMobile('plasma-mobile', 'Plasma Mobile'),
  phosh('phosh', 'Phosh'),
  gnomeWayland('gnome-wayland', 'GNOME Wayland'),
  openbox('openbox', 'Minimal');

  const DesktopEnvironment(this.code, this.label);
  final String code;
  final String label;

  static DesktopEnvironment fromCode(String? value, {required bool isDebian}) {
    if (!isDebian) {
      return value == 'openbox' ? openbox : xfce4;
    }
    if (value == 'kde') return plasmaMobile;
    if (value == 'gnome') return gnomeWayland;
    return DesktopEnvironment.values.firstWhere(
      (de) => de.code == value,
      orElse: () => DesktopEnvironment.xfce4,
    );
  }
}

class DisplayConfig {
  const DisplayConfig({
    this.shortcuts = true,
    this.reduceResolution = false,
    this.scalePercent = 100,
    this.touchMode = TouchInputMode.directTouch,
    this.gpuMode = GpuMode.auto,
    this.desktopEnvironment = DesktopEnvironment.xfce4,
    this.audioEnabled = true,
    this.borderlessApps = true,
    this.displayTarget = ':0',
    this.mouseHelper = false,
    this.tapToMove = true,
    this.invertScrolling = false,
    this.pointerCapture = false,
    this.scaleTouchpad = true,
  });

  final bool shortcuts;
  final bool reduceResolution;
  final int scalePercent;
  final TouchInputMode touchMode;
  final GpuMode gpuMode;
  final DesktopEnvironment desktopEnvironment;
  final bool audioEnabled;
  final bool borderlessApps;
  final String displayTarget;
  final bool mouseHelper;
  final bool tapToMove;
  final bool invertScrolling;
  final bool pointerCapture;
  final bool scaleTouchpad;

  int get gdkScale => scalePercent >= 250 ? 3 : (scalePercent >= 175 ? 2 : 1);

  DisplayConfig copyWith({
    bool? shortcuts,
    bool? reduceResolution,
    int? scalePercent,
    TouchInputMode? touchMode,
    GpuMode? gpuMode,
    DesktopEnvironment? desktopEnvironment,
    bool? audioEnabled,
    bool? borderlessApps,
    String? displayTarget,
    bool? mouseHelper,
    bool? tapToMove,
    bool? invertScrolling,
    bool? pointerCapture,
    bool? scaleTouchpad,
  }) {
    return DisplayConfig(
      shortcuts: shortcuts ?? this.shortcuts,
      reduceResolution: reduceResolution ?? this.reduceResolution,
      scalePercent: scalePercent ?? this.scalePercent,
      touchMode: touchMode ?? this.touchMode,
      gpuMode: gpuMode ?? this.gpuMode,
      desktopEnvironment: desktopEnvironment ?? this.desktopEnvironment,
      audioEnabled: audioEnabled ?? this.audioEnabled,
      borderlessApps: borderlessApps ?? this.borderlessApps,
      displayTarget: displayTarget ?? this.displayTarget,
      mouseHelper: mouseHelper ?? this.mouseHelper,
      tapToMove: tapToMove ?? this.tapToMove,
      invertScrolling: invertScrolling ?? this.invertScrolling,
      pointerCapture: pointerCapture ?? this.pointerCapture,
      scaleTouchpad: scaleTouchpad ?? this.scaleTouchpad,
    );
  }

  Map<String, dynamic> toMap() => {
        'shortcuts': shortcuts,
        'reduceResolution': reduceResolution,
        'scalePercent': scalePercent,
        'gdkScale': gdkScale,
        'touchMode': touchMode.code,
        'gpuMode': gpuMode.code,
        'desktopEnvironment': desktopEnvironment.code,
        'audioEnabled': audioEnabled,
        'borderlessApps': borderlessApps,
        'displayTarget': displayTarget,
        'mouseHelper': mouseHelper,
        'tapToMove': tapToMove,
        'invertScrolling': invertScrolling,
        'pointerCapture': pointerCapture,
        'scaleTouchpad': scaleTouchpad,
      };
}
