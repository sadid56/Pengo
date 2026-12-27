# Next Target: Pre-built ARM64 Images (GitHub Releases)

To reduce first-time setup from ~10–15 minutes down to ~1–2 minutes with zero bandwidth cost:

1. **Primary Host — GitHub Releases (`rootfs-latest`)**
   - Workflow: [build-rootfs.yml](../.github/workflows/build-rootfs.yml) (runs on native `ubuntu-24.04-arm`).
   - Builds ready-to-use ARM64 rootfs archives (Debian, Ubuntu, Fedora, Arch Linux) with XFCE4, Firefox, fonts, and the `mobile` user pre-configured.
   - Unlimited free egress, global CDN, up to 2 GB per file, no credit card required.

2. **Skip On-Device Package Bootstrap**
   - On first **Start**, download straight from the GitHub Release asset and extract directly into the container.
   - Eliminates the slow `apt-get` / `pacman` / `dnf` package unpack step inside PRoot.

3. **Dynamic `manifest.json` + SHA-256 Verification**
   - Each release publishes `manifest.json` containing image URLs, sizes, and SHA-256 checksums.
   - Allows updating distros without shipping a new APK and verifies downloads against corruption.

4. **Optional Future Upgrades**
   - Mirror to **Cloudflare R2** (10 GB free tier, zero egress) if custom domain or extra redundancy is needed.
   - Add **Kali Linux** (high demand) and **Alpine Linux** (ultra-lightweight for low-storage phones).
