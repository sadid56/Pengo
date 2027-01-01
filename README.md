# Pengo

Run Linux desktops (**Debian**, **Kali**, **Fedora**, **Arch Linux**) on ARM64 Android using PRoot and embedded Termux:X11.

- **Desktops:** XFCE4, LXQt, KDE Plasma, Phosh
- **Usage:** Pick a distro → choose a supported desktop → tap **Install** or **Start**

## Build

Requires Flutter, Android SDK 36 and 37, JDK 21, Python 3, git, curl, and `patchelf`.

```bash
bash scripts/fetch_binaries.sh
bash scripts/prepare_x11.sh
python3 native/packages.py
python3 native/bundle.py
flutter pub get
flutter build apk --debug --target-platform android-arm64
```

APK output: `build/app/outputs/flutter-apk/app-debug.apk`

## Docs & License

- Roadmap: [docs/roadmap.md](docs/roadmap.md)
- Embedded display uses [Termux:X11 v1.03.03](https://github.com/termux/termux-x11/tree/v1.03.03) (GPLv3 — see `assets/licenses/Termux-X11.txt`).

## Rootfs size reports

Every ARM64 image job compares the original gzip packaging with a sorted, maximum-level gzip archive. The existing filenames and Android extraction path are unchanged. See the GitHub Actions job summary for compressed bytes saved and the largest remaining paths. The separate `audit-<distro>-<desktop>` artifact contains the retained inventory and exclusion log for 14 days.

These images target Android PRoot. Boot files, guest kernel modules, kernel firmware payloads, transient files, package download caches, man pages, Info manuals and selected release notes are omitted. The packaging step preserves package databases, English and Bengali translations, fonts, desktop assets and userspace graphics libraries. Package verification tools can report omitted files as missing, and later package upgrades may recreate them.

Before upload, the job unpacks the final archive and compares file hashes, modes, ownership and symlink targets with the retained inventory. It checks desktop binaries and package database access inside the extracted image. For a small Linux packaging test, install Python 3, GNU tar, gzip and pigz and run `bash .github/rootfs/test.sh`.

### Release checks and signing

For local development use `flutter build apk --debug --target-platform android-arm64`.
Production builds require a private upload keystore. Set `LM_KEYSTORE_PATH`
to its absolute path, plus `LM_KEY_ALIAS`, `LM_STORE_PASSWORD` and
`LM_KEY_PASSWORD` in the build environment. In GitHub Actions use the same
three credential names and the base64-encoded keystore as `LM_KEYSTORE_BASE64`.
Keep the private key and backup outside the repository. Updates require the
same signing identity as the installed APK.

The release workflow runs Flutter, JVM, Phosh and rootfs checks before signing.
Run actual ARM64 device checks separately. For each supported image verify
installation, desktop readiness, terminal input, stop and restart. Confirm
another container can be removed without stopping the active desktop.
