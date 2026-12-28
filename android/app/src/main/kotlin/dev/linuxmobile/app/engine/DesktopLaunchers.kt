package dev.linuxmobile.app.engine

/** Builds desktop-specific startup commands, one-time config seeds, and ready checks. */
internal object DesktopLaunchers {

    fun lxqtSetup(de: String): String = if (de == "lxqt") {
        "if [ ! -f ~/.config/lxqt/.lm-defaults-v3 ]; then " +
            "mkdir -p ~/.config/lxqt ~/.config/autostart && " +
            "printf '[General]\\nwindow_manager=openbox\\n' > ~/.config/lxqt/session.conf && " +
            "ICON_THEME=Adwaita; [ -d /usr/share/icons/Papirus ] && ICON_THEME=Papirus; " +
            "printf '[General]\\ntheme=dark\\nicon_theme=%s\\n' \"${'$'}ICON_THEME\" > ~/.config/lxqt/lxqt.conf && " +
            "printf '[General]\\n__userfile__=true\\npanels=panel1\\n\\n" +
            "[panel1]\\nalignment=Left\\nposition=Bottom\\npanelSize=36\\niconSize=22\\nwidth=100\\nwidth-percent=true\\n" +
            "plugins=mainmenu, taskbar, statusnotifier, tray, volume, worldclock\\n\\n" +
            "[mainmenu]\\ntype=mainmenu\\n\\n" +
            "[taskbar]\\ntype=taskbar\\nbuttonWidth=160\\n\\n" +
            "[statusnotifier]\\ntype=statusnotifier\\n\\n" +
            "[tray]\\ntype=tray\\n\\n" +
            "[volume]\\ntype=volume\\n\\n" +
            "[worldclock]\\ntype=worldclock\\n' > ~/.config/lxqt/panel.conf && " +
            "printf '[Desktop Entry]\\nType=Application\\nHidden=true\\n' > ~/.config/autostart/lxqt-powermanagement.desktop && " +
            "printf '[Desktop Entry]\\nType=Application\\nHidden=true\\n' > ~/.config/autostart/lxqt-policykit-agent.desktop && " +
            "touch ~/.config/lxqt/.lm-defaults-v3; fi; "
    } else {
        ""
    }

    fun xfceSetup(sessionCmd: String): String = if (sessionCmd == "startxfce4") {
        "if [ ! -f ~/.config/xfce4/.lm-defaults-v1 ] && command -v xfconf-query >/dev/null; then " +
            "xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s false && " +
            "xfconf-query -c xsettings -p /Net/EnableAnimations -n -t bool -s false && " +
            "xfconf-query -c xfce4-desktop -p /desktop-icons/single-click -n -t bool -s true && " +
            "{ [ ! -d /usr/share/icons/Papirus ] || " +
            "xfconf-query -c xsettings -p /Net/IconThemeName -n -t string -s Papirus; } && " +
            "touch ~/.config/xfce4/.lm-defaults-v1; fi; "
    } else {
        ""
    }

    fun readyWatcher(de: String): String {
        val readyCheck = when (de) {
            "phosh" -> "[ -S /tmp/runtime-mobile/wayland-0 ] && grep -qsx 'phosh' /proc/[0-9]*/comm"
            "plasma-mobile" -> "grep -qsx 'plasmashell' /proc/[0-9]*/comm"
            "lxqt" -> "grep -qsx 'lxqt-panel' /proc/[0-9]*/comm"
            "openbox" -> "grep -qsx 'lm-lite' /proc/[0-9]*/comm"
            else -> "grep -qsx 'xfce4-panel' /proc/[0-9]*/comm"
        }
        val settleDelay = when (de) {
            "phosh" -> "1.4"
            "plasma-mobile" -> "1.2"
            "openbox" -> "0.7"
            else -> "0.9"
        }
        return "(i=0; while [ \"${'$'}i\" -lt 80 ]; do " +
            "if $readyCheck; then sleep $settleDelay; : > /tmp/lm-desktop-ready; break; fi; " +
            "sleep 0.25; i=${'$'}((i+1)); done) & "
    }
}
