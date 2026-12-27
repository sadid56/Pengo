# Linux Mobile

Run Linux desktops (**Debian**, **Ubuntu**, **Fedora**, **Arch Linux**) on ARM64 Android using PRoot and embedded Termux:X11.

- **Desktops:** XFCE4, Minimal (Openbox), Phosh, Plasma Mobile, GNOME Wayland
- **Usage:** Pick a distro → tap **Start** → choose a desktop environment

## Build

Requires Flutter, Android SDK 36, JDK 17, Python 3, git, curl, and `patchelf`.

```bash
bash scripts/fetch_binaries.sh
bash scripts/prepare_x11.sh
flutter pub get
flutter build apk --release --target-platform android-arm64
```

APK output: `build/app/outputs/flutter-apk/app-release.apk`

## Docs & License

- Roadmap: [docs/roadmap.md](docs/roadmap.md)
- Embedded display uses [Termux:X11 v1.03.03](https://github.com/termux/termux-x11/tree/v1.03.03) (GPLv3 — see `assets/licenses/Termux-X11.txt`).
