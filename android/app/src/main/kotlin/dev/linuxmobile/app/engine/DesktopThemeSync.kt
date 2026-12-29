package dev.linuxmobile.app.engine

import java.io.File

/**
 * Syncs the Android app theme (Auto / Light / Dark) into every supported guest DE
 * and toolkit before launching a session, preserving existing user preferences.
 */
internal object DesktopThemeSync {

    fun apply(rootfsDir: File, de: String, isDark: Boolean, username: String = "mobile") {
        val candidate = File(rootfsDir, "home/$username")
        val home = if (candidate.isDirectory) candidate else File(rootfsDir, "home/mobile")
        if (!home.isDirectory) return

        runCatching { applyGtk(home, isDark) }
        runCatching {
            when (de) {
                "openbox" -> applyOpenboxLite(home, isDark)
                "lxqt" -> applyLxqt(rootfsDir, home, isDark)
                "xfce4" -> applyXfce(rootfsDir, home, isDark)
                "plasma-mobile" -> applyPlasma(rootfsDir, home, isDark)
            }
        }
    }

    fun gsettingsCommand(isDark: Boolean): String {
        val scheme = if (isDark) "prefer-dark" else "prefer-light"
        return "command -v gsettings >/dev/null 2>&1 && " +
            "gsettings set org.gnome.desktop.interface color-scheme '$scheme' >/dev/null 2>&1 || true; "
    }

    private fun applyGtk(home: File, isDark: Boolean) {
        val gtk3 = File(home, ".config/gtk-3.0/settings.ini")
        updateIniKey(gtk3, "Settings", "gtk-application-prefer-dark-theme", if (isDark) "1" else "0")

        val gtk4 = File(home, ".config/gtk-4.0/settings.ini")
        if (gtk4.isFile) {
            removeIniKey(gtk4, "Settings", "gtk-application-prefer-dark-theme")
        }
    }

    private fun applyOpenboxLite(home: File, isDark: Boolean) {
        val conf = File(home, ".config/lm-lite.conf")
        val existingCity = if (conf.isFile) {
            val raw = conf.readText()
            if (raw.isNotEmpty()) raw.substring(1) else ""
        } else {
            ""
        }
        conf.parentFile?.mkdirs()
        conf.writeText((if (isDark) "0" else "1") + existingCity)
    }

    private fun applyLxqt(rootfsDir: File, home: File, isDark: Boolean) {
        val themesDir = File(rootfsDir, "usr/share/lxqt/themes")
        val preferred = if (isDark) "dark" else "light"
        val theme = when {
            File(themesDir, preferred).isDirectory -> preferred
            File(themesDir, "system").isDirectory -> "system"
            else -> preferred
        }
        val conf = File(home, ".config/lxqt/lxqt.conf")
        updateIniKey(conf, "General", "__userfile__", "true")
        updateIniKey(conf, "General", "theme", theme)
        updateIniKey(conf, "General", "icon_theme", "Adwaita")
        // Load official palette colors dynamically from the guest's installed
        // /usr/share/lxqt/palettes/ (zero hardcoded hex values).
        updateIniKey(conf, "General", "icon_follow_color_scheme", "true")
        updateIniKey(conf, "Qt", "style", "Fusion")
        applyLxqtSystemPalette(rootfsDir, conf, isDark)

        // Disable daemons requiring systemd/UPower/logind (prevents "Power Management crashed"
        // popup on older pre-built LXQt images as well as fresh installs).
        val autostartDir = File(home, ".config/autostart").apply { mkdirs() }
        for (app in listOf("lxqt-powermanagement", "lxqt-policykit-agent")) {
            val desktop = File(autostartDir, "$app.desktop")
            if (!desktop.isFile) {
                desktop.writeText("[Desktop Entry]\nType=Application\nHidden=true\n")
            }
        }

        // Replace default LXQt panel (which shows empty "Drop application icons here"
        // quicklaunch) without overwriting panels that already have user-pinned apps.
        val panel = File(home, ".config/lxqt/panel.conf")
        val panelText = if (panel.isFile) panel.readText() else ""
        val hasEmptyQuicklaunch = panelText.contains("quicklaunch") && !panelText.contains("apps\\")
        if (!panel.isFile || !panelText.contains("__userfile__=true") || hasEmptyQuicklaunch) {
            panel.parentFile?.mkdirs()
            panel.writeText(
                """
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
                """.trimIndent() + "\n",
            )
        }
    }

    private fun applyLxqtSystemPalette(rootfsDir: File, conf: File, isDark: Boolean) {
        val palettesDir = File(rootfsDir, "usr/share/lxqt/palettes")
        if (!palettesDir.isDirectory) return
        val candidates = if (isDark) {
            listOf("Dark", "dark", "Graphite", "Frost")
        } else {
            listOf("Light", "light", "Clearlooks", "Silver")
        }
        val paletteFile = candidates
            .map { File(palettesDir, it) }
            .firstOrNull { it.isFile }
            ?: return
        var inPalette = false
        for (raw in paletteFile.readLines()) {
            val line = raw.trim()
            if (line.isEmpty() || line.startsWith("#") || line.startsWith(";")) continue
            if (line.startsWith("[") && line.endsWith("]")) {
                inPalette = line.equals("[Palette]", ignoreCase = true)
                continue
            }
            if (!inPalette) continue
            val eq = line.indexOf('=')
            if (eq > 0) {
                val key = line.substring(0, eq).trim()
                val value = line.substring(eq + 1).trim()
                if (key.isNotEmpty() && value.isNotEmpty()) {
                    updateIniKey(conf, "Palette", key, value)
                }
            }
        }
    }

    private fun applyXfce(rootfsDir: File, home: File, isDark: Boolean) {
        val themesDir = File(rootfsDir, "usr/share/themes")
        if (!themesDir.isDirectory) return

        val xsettings = File(home, ".config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml")
        val current = if (xsettings.isFile) readXmlStringProperty(xsettings, "ThemeName") else null
        val target = resolveGtkThemeVariant(themesDir, current, isDark) ?: return

        updateXmlStringProperty(xsettings, "xsettings", "Net", "ThemeName", target)

        if (File(themesDir, "$target/xfwm4").isDirectory) {
            val xfwm4 = File(home, ".config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml")
            updateXmlStringProperty(xfwm4, "xfwm4", "general", "theme", target)
        }
    }

    private fun resolveGtkThemeVariant(
        themesDir: File,
        current: String?,
        isDark: Boolean,
    ): String? {
        if (!current.isNullOrBlank()) {
            val matched = when {
                isDark && current.equals("Kali-Light", ignoreCase = true) -> "Kali-Dark"
                !isDark && current.equals("Kali-Dark", ignoreCase = true) -> "Kali-Light"
                isDark && !current.endsWith("-dark", ignoreCase = true) -> {
                    listOf("$current-dark", "$current-Dark").firstOrNull {
                        File(themesDir, it).isDirectory
                    }
                }
                !isDark && current.endsWith("-dark", ignoreCase = true) -> {
                    val base = current.dropLast(5)
                    base.takeIf { File(themesDir, it).isDirectory }
                }
                else -> current
            }
            if (matched != null && File(themesDir, matched).isDirectory) {
                return matched
            }
        }
        val candidates = if (isDark) {
            listOf("Kali-Dark", "Greybird-dark", "Adwaita-dark")
        } else {
            listOf("Kali-Light", "Greybird", "Adwaita")
        }
        return candidates.firstOrNull { File(themesDir, it).isDirectory }
    }

    private fun applyPlasma(rootfsDir: File, home: File, isDark: Boolean) {
        val schemesDir = File(rootfsDir, "usr/share/color-schemes")
        val scheme = if (isDark) "BreezeDark" else "BreezeLight"
        if (schemesDir.isDirectory && !File(schemesDir, "$scheme.colors").isFile) {
            return
        }
        val kdeglobals = File(home, ".config/kdeglobals")
        updateIniKey(kdeglobals, "General", "ColorScheme", scheme)
    }

    private fun updateIniKey(file: File, section: String, key: String, value: String) {
        file.parentFile?.mkdirs()
        val lines = if (file.isFile) file.readLines().toMutableList() else mutableListOf()
        val header = "[$section]"
        val sectionIdx = lines.indexOfFirst { it.trim() == header }
        val newEntry = "$key=$value"

        if (sectionIdx == -1) {
            if (lines.isNotEmpty() && lines.last().isNotBlank()) lines.add("")
            lines.add(header)
            lines.add(newEntry)
        } else {
            var endIdx = lines.size
            for (i in (sectionIdx + 1) until lines.size) {
                if (lines[i].trim().startsWith("[")) {
                    endIdx = i
                    break
                }
            }
            val keyIdx = (sectionIdx + 1 until endIdx).firstOrNull {
                lines[it].trimStart().startsWith("$key=")
            }
            if (keyIdx != null) {
                lines[keyIdx] = newEntry
            } else {
                lines.add(sectionIdx + 1, newEntry)
            }
        }
        file.writeText(lines.joinToString("\n") + "\n")
    }

    private fun removeIniKey(file: File, section: String, key: String) {
        val lines = file.readLines().toMutableList()
        val header = "[$section]"
        val sectionIdx = lines.indexOfFirst { it.trim() == header }
        if (sectionIdx == -1) return

        var endIdx = lines.size
        for (i in (sectionIdx + 1) until lines.size) {
            if (lines[i].trim().startsWith("[")) {
                endIdx = i
                break
            }
        }
        var changed = false
        for (i in (endIdx - 1) downTo (sectionIdx + 1)) {
            if (lines[i].trimStart().startsWith("$key=")) {
                lines.removeAt(i)
                changed = true
            }
        }
        if (changed) {
            file.writeText(lines.joinToString("\n") + "\n")
        }
    }

    private fun readXmlStringProperty(file: File, propName: String): String? {
        val regex = Regex("""<property\s+name="${Regex.escape(propName)}"\s+type="string"\s+value="([^"]*)"\s*/>""")
        return regex.find(file.readText())?.groupValues?.getOrNull(1)
    }

    private fun updateXmlStringProperty(
        file: File,
        channel: String,
        parentProp: String,
        propName: String,
        value: String,
    ) {
        file.parentFile?.mkdirs()
        val escaped = escapeXmlAttr(value)
        val propLine = """    <property name="$propName" type="string" value="$escaped"/>"""

        if (!file.isFile) {
            file.writeText(
                """<?xml version="1.0" encoding="UTF-8"?>
<channel name="$channel" version="1.0">
  <property name="$parentProp" type="empty">
$propLine
  </property>
</channel>
""",
            )
            return
        }

        val content = file.readText()
        val existing = Regex("""<property\s+name="${Regex.escape(propName)}"\s+type="string"\s+value="[^"]*"\s*/>""")
        if (existing.containsMatchIn(content)) {
            val replacement = java.util.regex.Matcher.quoteReplacement(propLine.trim())
            file.writeText(existing.replaceFirst(content, replacement))
            return
        }

        val parentOpen = Regex("""<property\s+name="${Regex.escape(parentProp)}"\s+type="empty"\s*>""")
        val parentMatch = parentOpen.find(content)
        if (parentMatch != null) {
            val insertAt = parentMatch.range.last + 1
            file.writeText(content.substring(0, insertAt) + "\n$propLine" + content.substring(insertAt))
            return
        }

        val closing = "</channel>"
        val closeIdx = content.lastIndexOf(closing)
        if (closeIdx != -1) {
            val block = "  <property name=\"$parentProp\" type=\"empty\">\n$propLine\n  </property>\n"
            file.writeText(content.substring(0, closeIdx) + block + content.substring(closeIdx))
        }
    }

    private fun escapeXmlAttr(value: String): String = value
        .replace("&", "&amp;")
        .replace("\"", "&quot;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
}
