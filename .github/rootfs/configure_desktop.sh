#!/bin/sh
# Pre-bake clean, mobile-friendly defaults into the rootfs image during CI build.
# Usage: configure_desktop.sh <de> <rootfs_dir>
set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <de> <rootfs_dir>" >&2
  exit 1
fi

DE="$1"
ROOTFS="$2"

in_rootfs() {
  cmd="$1"
  shift
  chroot "$ROOTFS" /bin/sh -eu -c "$cmd" _ "$@"
}

write_rootfs_file() {
  in_rootfs 'mkdir -p "$(dirname "$1")" && cat > "$1"' "$1"
}

disable_unsupported_autostarts() {
  # Disable XDG autostart daemons requiring systemd/polkitd/UPower/logind
  # (unavailable in PRoot) by scanning the image's own /etc/xdg/autostart/.
  in_rootfs '
    [ -d /etc/xdg/autostart ] || exit 0
    mkdir -p /home/mobile/.config/autostart
    for file in /etc/xdg/autostart/*.desktop; do
      [ -f "$file" ] || continue
      name="$(basename "$file")"
      lower="$(printf "%s" "$name" | tr "[:upper:]" "[:lower:]")"
      case "$lower" in
        *polkit*|*policykit*|*powermanagement*|*power-manager*|*powerdevil*|*screensaver*|*light-locker*|*xscreensaver*|*discover.notifier*|*tracker-miner*)
          printf "[Desktop Entry]\nType=Application\nHidden=true\n" \
            > "/home/mobile/.config/autostart/$name"
          ;;
      esac
    done
    chown -R 1050:1050 /home/mobile/.config/autostart
  '
}

configure_firefox() {
  # Global Linux policy path read by Firefox and Firefox ESR across all distros.
  write_rootfs_file /etc/firefox/policies/policies.json <<'EOF'
{
  "policies": {
    "DisableTelemetry": true,
    "DisablePocket": true,
    "DisableFirefoxStudies": true,
    "DisableFeedbackCommands": true,
    "DontCheckDefaultBrowser": true,
    "HardwareAcceleration": false,
    "Preferences": {
      "dom.ipc.processCount": {
        "Value": 2,
        "Status": "default"
      },
      "browser.sessionstore.interval": {
        "Value": 60000,
        "Status": "default"
      },
      "browser.cache.disk.capacity": {
        "Value": 131072,
        "Status": "default"
      },
      "toolkit.cosmeticAnimations.enabled": {
        "Value": false,
        "Status": "default"
      },
      "general.smoothScroll": {
        "Value": false,
        "Status": "default"
      }
    }
  }
}
EOF
}

configure_lxqt() {
  write_rootfs_file /home/mobile/.config/lxqt/session.conf <<'EOF'
[General]
window_manager=openbox
leave_confirmation=false
EOF

  write_rootfs_file /home/mobile/.config/lxqt/lxqt.conf <<'EOF'
[General]
icon_theme=Adwaita
icon_follow_color_scheme=true

[Qt]
style=Fusion
EOF

  write_rootfs_file /home/mobile/.config/lxqt/panel.conf <<'EOF'
[General]
__userfile__=true
panels=panel1

[panel1]
alignment=Left
position=Bottom
panelSize=36
iconSize=22
width=100
width-percent=true
plugins=mainmenu, taskbar, statusnotifier, tray, volume, worldclock

[mainmenu]
type=mainmenu

[taskbar]
type=taskbar
buttonWidth=160

[statusnotifier]
type=statusnotifier

[tray]
type=tray

[volume]
type=volume

[worldclock]
type=worldclock
EOF

  # Hide non-functional power actions; Logout cleanly exits the session.
  in_rootfs '
    mkdir -p /home/mobile/.local/share/applications

    for entry in lxqt-shutdown lxqt-reboot lxqt-suspend lxqt-hibernate lxqt-lockscreen; do
      src="/usr/share/applications/$entry.desktop"
      if [ -f "$src" ]; then
        dst="/home/mobile/.local/share/applications/$entry.desktop"
        cp "$src" "$dst"
        printf "\nNoDisplay=true\nHidden=true\n" >> "$dst"
      fi
    done

    chown -R 1050:1050 /home/mobile/.config /home/mobile/.local
  '
}

configure_xfce4() {
  write_rootfs_file /home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="use_compositing" type="bool" value="false"/>
    <property name="vblank_mode" type="string" value="off"/>
    <property name="box_move" type="bool" value="true"/>
    <property name="box_resize" type="bool" value="true"/>
  </property>
</channel>
EOF

  write_rootfs_file /home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="EnableAnimations" type="bool" value="false"/>
    <property name="IconThemeName" type="string" value="Adwaita"/>
  </property>
</channel>
EOF

  write_rootfs_file /home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="desktop-icons" type="empty">
    <property name="single-click" type="bool" value="true"/>
  </property>
</channel>
EOF

  write_rootfs_file /home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="thunar" version="1.0">
  <property name="misc-thumbnail-mode" type="string" value="THUNAR_THUMBNAIL_MODE_NEVER"/>
</channel>
EOF

  in_rootfs 'chown -R 1050:1050 /home/mobile/.config/xfce4'
}

configure_plasma() {
  write_rootfs_file /home/mobile/.config/kwinrc <<'EOF'
[Compositing]
Enabled=false
OpenGLIsUnsafe=true
EOF

  write_rootfs_file /home/mobile/.config/kdeglobals <<'EOF'
[KDE]
AnimationDurationFactor=0
EOF

  write_rootfs_file /home/mobile/.config/baloofilerc <<'EOF'
[Basic Settings]
Indexing-Enabled=false
EOF

  in_rootfs 'chown -R 1050:1050 /home/mobile/.config'
}

configure_firefox
disable_unsupported_autostarts

case "$DE" in
  lxqt)
    configure_lxqt
    ;;
  xfce4)
    configure_xfce4
    ;;
  plasma)
    configure_plasma
    ;;
  *)
    ;;
esac
