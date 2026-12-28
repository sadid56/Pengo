# ARM64 image contract

Edit `config/desktops.json` and run `python3 tool/generate_catalog.py` when changing support. Add the corresponding package list, launcher and prerequisite checks before enabling another desktop. Run the generator with `--check` to verify the Flutter and Android tables.

## Image layout

| Guest path | Purpose |
| --- | --- |
| /etc/linux-mobile/image.json | Schema, runtime version, ARM64 architecture, container ID, desktop and package manager |
| /var/lib/linux-mobile/image-version | Runtime layout version 2 |
| /var/lib/linux-mobile/prebuilt.ready | Desktop ID checked during installation |
| /usr/local/bin/lm-session | Launch the selected desktop with the device display environment |
| /usr/local/bin/lm-health | Check the mobile account, runtime and selected launcher |
| /home/mobile | User files and desktop defaults for UID 1050 |

The native ARM64 workflow installs packages, compiles desktop caches and removes machine identities, SSH host keys and private keyrings. The packing audit compares the extracted archive with its retained file inventory. Installed size counts hard links separately because Android can require copies. Actual usage varies with filesystem allocation and subsequent package updates.

The Android installer verifies the archive before extraction, generates a machine ID, sets up DNS and initializes Arch keys locally. The app stores separate temporary files and shared memory under `files/runtime/<container-id>`. PRoot guests share the app UID. Only run software you trust.

## Signing and rollout

1. Keep a dedicated RSA signing key outside the repository. Store the PEM private key in the GitHub Actions secret `LM_ROOTFS_PRIVATE_KEY`. Set the Actions variable `LM_ROOTFS_PUBLIC_KEY` to the single-line base64 DER public key produced by `openssl pkey -in /secure/rootfs.pem -pubout -outform DER | openssl base64 -A`. Use a separate Android signing keystore.
2. Run **Build Pre-built ARM64 Rootfs Images** with both inputs set to **all**. The first signed release requires the complete matrix. Later partial builds verify the previous manifest before carrying entries forward.
3. Confirm that the release contains the expected archives, `manifest.json` and its detached SHA256withRSA signature `manifest.json.sig`. Use the same public key when building the app. Builds without this key accept only archive digests pinned in `android/app/src/main/assets/rootfs-pins.json`. Those builds reject replacements until updated.
4. Test fresh install, cancellation and resume, terminal-only use, desktop start, stop, restart and switching on ARM64. The destructive smoke runner in `tool/desktop_smoke.dart` is for disposable emulators only. Check low-memory hardware separately before release.

A failed signature or digest check blocks installation. During an interrupted publication restore matching archives and signed metadata together. Key rotation needs a coordinated app update and a full image release.
