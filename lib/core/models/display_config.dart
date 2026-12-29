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

enum DesktopEnvironment {
  openbox('openbox', 'Openbox'),
  xfce4('xfce4', 'XFCE4'),
  lxqt('lxqt', 'LXQt'),
  plasmaMobile('plasma-mobile', 'KDE Plasma'),
  phosh('phosh', 'Phosh');

  const DesktopEnvironment(this.code, this.label);
  final String code;
  final String label;

  static DesktopEnvironment fromCode(String? value) {
    if (value == null) return DesktopEnvironment.openbox;
    if (value == 'kde') return plasmaMobile;
    return DesktopEnvironment.values.firstWhere(
      (de) => de.code == value,
      orElse: () => DesktopEnvironment.xfce4,
    );
  }
}

enum PerformanceProfile {
  auto('Auto', 'Adapt to memory, battery saver and heat at launch'),
  lite('Lite', 'Lower rendering and memory use'),
  balanced('Balanced', 'Moderate resolution and rendering load'),
  performance(
      'Performance', 'Native resolution and unrestricted renderer threads');

  const PerformanceProfile(this.label, this.description);
  final String label;
  final String description;
}

class DisplayConfig {
  const DisplayConfig({
    this.profile = PerformanceProfile.auto,
    this.shortcuts = true,
    this.reduceResolution = false,
    this.scalePercent = 100,
    this.touchMode = TouchInputMode.directTouch,
    this.desktopEnvironment = DesktopEnvironment.openbox,
    this.audioEnabled = true,
    this.displayTarget = ':0',
    this.mouseHelper = false,
    this.tapToMove = true,
    this.invertScrolling = false,
    this.pointerCapture = false,
    this.scaleTouchpad = true,
    this.shareStorage = true,
    this.gpuAcceleration = true,
  });

  final PerformanceProfile profile;
  final bool shortcuts;
  final bool reduceResolution;
  final int scalePercent;
  final TouchInputMode touchMode;
  final DesktopEnvironment desktopEnvironment;
  final bool audioEnabled;
  final String displayTarget;
  final bool mouseHelper;
  final bool tapToMove;
  final bool invertScrolling;
  final bool pointerCapture;
  final bool scaleTouchpad;
  final bool shareStorage;
  final bool gpuAcceleration;

  int get gdkScale => scalePercent >= 250 ? 3 : (scalePercent >= 175 ? 2 : 1);

  DisplayConfig copyWith({
    PerformanceProfile? profile,
    bool? shortcuts,
    bool? reduceResolution,
    int? scalePercent,
    TouchInputMode? touchMode,
    DesktopEnvironment? desktopEnvironment,
    bool? audioEnabled,
    String? displayTarget,
    bool? mouseHelper,
    bool? tapToMove,
    bool? invertScrolling,
    bool? pointerCapture,
    bool? scaleTouchpad,
    bool? shareStorage,
    bool? gpuAcceleration,
  }) {
    return DisplayConfig(
      profile: profile ?? this.profile,
      shortcuts: shortcuts ?? this.shortcuts,
      reduceResolution: reduceResolution ?? this.reduceResolution,
      scalePercent: scalePercent ?? this.scalePercent,
      touchMode: touchMode ?? this.touchMode,
      desktopEnvironment: desktopEnvironment ?? this.desktopEnvironment,
      audioEnabled: audioEnabled ?? this.audioEnabled,
      displayTarget: displayTarget ?? this.displayTarget,
      mouseHelper: mouseHelper ?? this.mouseHelper,
      tapToMove: tapToMove ?? this.tapToMove,
      invertScrolling: invertScrolling ?? this.invertScrolling,
      pointerCapture: pointerCapture ?? this.pointerCapture,
      scaleTouchpad: scaleTouchpad ?? this.scaleTouchpad,
      shareStorage: shareStorage ?? this.shareStorage,
      gpuAcceleration: gpuAcceleration ?? this.gpuAcceleration,
    );
  }

  Map<String, dynamic> toMap() => {
        'performanceProfile': profile.name,
        'shortcuts': shortcuts,
        'reduceResolution': reduceResolution,
        'scalePercent': scalePercent,
        'gdkScale': gdkScale,
        'touchMode': touchMode.code,
        'desktopEnvironment': desktopEnvironment.code,
        'audioEnabled': audioEnabled,
        'displayTarget': displayTarget,
        'mouseHelper': mouseHelper,
        'tapToMove': tapToMove,
        'invertScrolling': invertScrolling,
        'pointerCapture': pointerCapture,
        'scaleTouchpad': scaleTouchpad,
        'shareStorage': shareStorage,
        'gpuAcceleration': gpuAcceleration,
      };
}
