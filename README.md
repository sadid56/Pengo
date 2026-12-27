# Linux Mobile

Tap **Start** on the Workspace screen. On first use Linux Mobile downloads
Debian ARM64, installs XFCE and opens the built-in display. Use Wi-Fi and
keep the app open during setup. Tap Start again to retry an interrupted setup.
Existing installations are reused. This path runs inside PRoot and requires
no external Termux app, terminal commands or separate X11 installation.

## Optional native Termux

Open **Settings → Advanced → Native Termux** only if you want a separate
Termux session. It uses its own files and package manager. Stop one desktop
before switching.

1. Tap **Start XFCE** or **Start Weston**. If Termux is missing, confirm the download of the latest stable [official Termux](https://github.com/termux/termux-app/releases) ARM64 APK. If GitHub limits release lookup, the app uses the verified v0.118.3 release. Android may request permission to install apps from Linux Mobile. Confirm installation and open Termux once to initialize it.
2. To use the [RUN_COMMAND bridge](https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent),
   set `allow-external-apps=true` in `~/.termux/termux.properties` and run
   `termux-reload-settings`. This allows apps granted RUN_COMMAND to run commands as
   the Termux user. Only grant that permission to trusted apps.
3. In **Native Termux**, choose **Start XFCE** or **Start Weston**. Approve the
   command permission and retry if prompted. The first start installs packages in
   Termux. Watch the terminal for setup progress, the display opens automatically when ready.
   End the desktop from the desktop menu or interrupt the foreground Termux job.

XFCE runs directly under Termux. Weston runs a Wayland compositor nested on X11.
The session tries Zink when Vulkan reports Turnip and glxinfo confirms a hardware
renderer. Otherwise it requests CPU rendering. The CPU setting skips this test.
Inspect `$TMPDIR/linux-mobile/server.log` in Termux and run `glxinfo -B` in XFCE
to check the actual renderer. The optional glxinfo tool comes from mesa-demos.

## Debian and touch

Install Debian in the original workspace and select the desktop before starting.
The first start of a Wayland option installs additional packages inside Debian.
Follow progress in Console. These experimental sessions depend on compositor and
driver support and can fail on a phone. The Android display still uses X11.

- Plasma Mobile runs plasmashell with the mobile shell package under nested KWin.
- Phosh runs a GTK mobile shell under Phoc using the wlroots X11 backend.
- GNOME Wayland starts Debian 13 GNOME Shell in nested desktop mode.

Three-finger swipes send Super (up), Escape (down), Alt+Tab (left) or
Alt+Shift+Tab (right). Actions depend on shell key bindings. Disable **Three-finger
shortcuts** in Settings for unmodified multi-touch forwarding. Full compositor
gesture support depends on the nested input backend. Native resolution is the
default. **Reduce desktop resolution** lowers the pixel count at a cost in sharpness.

## Build

Use Flutter, Android SDK 36, JDK 17, Python 3, git, curl and patchelf.

```bash
bash scripts/fetch_binaries.sh
bash scripts/prepare_x11.sh
flutter pub get
flutter analyze --no-pub
flutter build apk --release --target-platform android-arm64
```

The release APK is in `build/app/outputs/flutter-apk/`. The development build
uses the local Android debug signing key. Configure release signing before publication.

The display module is built from [Termux:X11 v1.03.03](https://github.com/termux/termux-x11/tree/v1.03.03).
The preparation script checks the source revision and verifies the official APK
SHA-256 before extracting only the ARM64 X11 library. It adapts the host package,
Gradle configuration, launcher entry and JNI loading for this application.
Generated sources live in android/vendor. The upstream GPLv3 license is packaged
in assets/licenses/Termux-X11.txt. Distributors must comply with the license,
including corresponding source obligations for the combined app.
