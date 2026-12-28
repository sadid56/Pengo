package dev.linuxmobile.app.engine

/** Publishes /tmp/lm-desktop-ready once the guest desktop shell is running. */
internal object DesktopLaunchers {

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
