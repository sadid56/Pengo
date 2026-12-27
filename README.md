# Linux Mobile

Run Linux desktops (**Debian**, **Fedora**, **Arch Linux**) on ARM64 Android using PRoot and embedded Termux:X11.

- **Desktops:** Openbox (Linux Mobile Lite), XFCE4, LXQt, KDE Plasma, Phosh
- **Usage:** Pick a distro → tap **Start** → choose a desktop environment

## Linux Mobile Lite

Openbox is first in the picker. Existing desktop preferences are preserved. Tap the mint grid in the dock to return home or the overlapping windows for running tasks. **Software** lists installed applications. Search also works from the home screen. Swipe up from the dock to return home or sideways to switch windows.

Use the sliders beside Search to adjust the glass tint and optionally enter a city. The launcher sends that city to wttr.in every 30 minutes for a Celsius reading. Leave it empty to disable requests. The weather symbol is a shortcut, not a live conditions indicator.

The shell runs inside the Linux image. Building the APK alone does not provide it. Once the workflow is on GitHub, run **Build Pre-built ARM64 Rootfs Images** with desktop **openbox** and distro **all**. The workflow builds the GTK3 shell on ARM64, tests it on a virtual X server and packages it with the window manager and apps. Verify these files under the **rootfs-latest** release before distributing the APK.

- `debian-openbox-arm64.tar.gz`
- `kali-openbox-arm64.tar.gz`
- `fedora-openbox-arm64.tar.gz`
- `arch-openbox-arm64.tar.gz`

For local Linux testing, install GTK3, libwnck3 and X11 development headers, a C compiler, pkg-config, Openbox, Xvfb, xauth and xwininfo. Run `bash native/lite/build.sh` followed by `xvfb-run -a bash native/lite/smoke.sh`.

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

## Rootfs size reports

Every ARM64 image job compares the original gzip packaging with a sorted, maximum-level gzip archive. The existing filenames and Android extraction path are unchanged. See the GitHub Actions job summary for compressed bytes saved and the largest remaining paths. The separate `audit-<distro>-<desktop>` artifact contains the retained inventory and exclusion log for 14 days.

These images target Android PRoot. Boot files, guest kernel modules, kernel firmware payloads, transient files, package download caches, man pages, Info manuals and selected release notes are omitted. The packaging step preserves package databases, translations, fonts, desktop assets and userspace graphics libraries. Package verification tools can report omitted files as missing, and later package upgrades may recreate them.

Before upload, the job unpacks the final archive and compares file hashes, modes, ownership and symlink targets with the retained inventory. It checks desktop binaries and package database access inside the extracted image. For a small Linux packaging test, install Python 3, GNU tar, gzip and pigz and run `bash .github/rootfs/test.sh`.
