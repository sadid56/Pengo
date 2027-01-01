package dev.pengo.app.distros

import android.graphics.Color

internal enum class DistroSpec(
    val id: String,
    val displayName: String,
    val brandColor: Int,
    val packageManager: String,
) {
    DEBIAN("debian", "Debian", Color.rgb(0xD7, 0x0A, 0x53), "apt"),
    KALI("kali", "Kali Linux", Color.rgb(0xE5, 0x39, 0x35), "apt"),
    FEDORA("fedora", "Fedora", Color.rgb(0x51, 0xA2, 0xDA), "dnf"),
    ARCH("arch", "Arch Linux", Color.rgb(0x17, 0x93, 0xD1), "pacman");

    fun xfceInstallHint(): String = when (this) {
        FEDORA -> "sudo dnf install -y xfce4-session xfce4-panel xfdesktop xfwm4 xfce4-terminal"
        ARCH -> "sudo pacman -S --noconfirm xfce4 xfce4-terminal"
        DEBIAN, KALI -> "sudo apt-get update && sudo apt-get install -y --no-install-recommends xfce4 xfce4-terminal"
    }

    fun mobileInstallCommand(mode: String): String? {
        return when (this) {
            ARCH -> {
                val pkgs = when (mode) {
                    "plasma-mobile" -> "plasma-desktop plasma-workspace kwin xorg-xwayland qt6-wayland dolphin konsole systemsettings plasma-pa breeze breeze-icons"
                    "phosh" -> "phosh phoc xorg-xwayland python-gobject gnome-settings-daemon librsvg xorg-xrandr"
                    else -> return null
                }
                "pacman -Sy --noconfirm --needed $pkgs"
            }
            FEDORA -> {
                val pkgs = when (mode) {
                    "plasma-mobile" -> "plasma-desktop plasma-workspace plasma-workspace-wayland kwin-wayland xorg-x11-server-Xwayland qt6-qtwayland dolphin konsole plasma-systemsettings plasma-pa breeze-icon-theme"
                    "phosh" -> "phosh phoc xorg-x11-server-Xwayland python3-gobject dbus-tools gnome-settings-daemon librsvg2 xrandr"
                    else -> return null
                }
                "dnf install -y $pkgs"
            }
            DEBIAN, KALI -> {
                val pkgs = when (mode) {
                    "plasma-mobile" -> "plasma-desktop plasma-workspace kwin-wayland xwayland qt6-wayland dolphin konsole systemsettings plasma-pa breeze kf6-breeze-icon-theme"
                    "phosh" -> "phosh phoc xwayland python3-gi dbus-bin gnome-settings-daemon-common gnome-settings-daemon librsvg2-common"
                    else -> return null
                }
                "export DEBIAN_FRONTEND=noninteractive; apt-get update && " +
                    "apt-get install -y --no-install-recommends $pkgs x11-xserver-utils"
            }
        }
    }

    companion object {
        fun fromId(containerOrDistroId: String): DistroSpec {
            val prefix = containerOrDistroId.substringBefore('-')
            return entries.firstOrNull { it.id == prefix } ?: DEBIAN
        }
    }
}
