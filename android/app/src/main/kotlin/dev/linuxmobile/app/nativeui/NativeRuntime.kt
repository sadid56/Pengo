package dev.linuxmobile.app.nativeui

import android.content.Context
import android.system.Os
import nu.shel.wldroid.compositor.XkbExtractor
import java.io.File
import java.nio.file.Files

/** Only signed APK libraries are executed. Private storage holds data and links. */
class NativeRuntime(private val context: Context) {
    private val libs = File(context.applicationInfo.nativeLibraryDir)
    private val root = File(context.filesDir, "native")
    val home = File(root, "home")
    private val bin = File(root, "bin")
    private val fonts = File(root, "fonts")
    val runtime = File(root, "wayland-runtime")
    val cacheDir get() = root.absolutePath
    val xkb = File(root, "xkb")
    val log = File(root, "terminal.log")
    private val fontConfig = File(root, "fonts.conf")
    private val rc = File(root, "bashrc")
    private val shell = File(libs, "liblm_bash.so")
    private val terminal = File(libs, "liblm_foot.so")

    private fun asset(name: String, file: File) {
        if (file.isFile && file.length() > 0) return
        file.parentFile?.mkdirs()
        val partial = File(file.path + ".part")
        context.assets.open("native/$name").use { stream ->
            partial.outputStream().use { stream.copyTo(it) }
        }
        check(partial.renameTo(file)) { "Could not prepare $name" }
    }

    private fun link(name: String, target: File) {
        val path = File(bin, name)
        if (Files.isSymbolicLink(path.toPath())) {
            if (Os.readlink(path.path) == target.path) return
            Files.delete(path.toPath())
        }
        Os.symlink(target.path, path.path)
    }

    suspend fun prepare() {
        check(shell.canExecute() && terminal.canExecute()) { "ARM64 runtime missing from APK" }
        listOf(home, bin, fonts, runtime, File(root, "tmp"), File(root, "cache")).forEach {
            check(it.isDirectory || it.mkdirs()) { "Could not create ${it.name}" }
        }
        Os.chmod(runtime.path, 448)
        XkbExtractor(context).extract(xkb.path)
        for (name in listOf("DejaVuSansMono.ttf", "DejaVuSansMono-Bold.ttf")) {
            asset(name, File(fonts, name))
        }
        asset("xterm-256color", File(root, "terminfo/x/xterm-256color"))
        fontConfig.writeText("""<fontconfig>
            <dir>${fonts.path}</dir>
            <cachedir>${root.path}/cache</cachedir>
            <alias><family>monospace</family><prefer><family>DejaVu Sans Mono</family></prefer></alias>
        </fontconfig>""")
        val bb = File(libs, "libbusybox.so")
        link("busybox", bb)
        link("bash", shell)
        link("sh", shell)
        val applets = ProcessBuilder(File(bin, "busybox").path, "--list").apply {
            environment()["LD_LIBRARY_PATH"] = libs.path
        }.start()
        applets.inputStream.bufferedReader().useLines { lines ->
            lines.filter { it.matches(Regex("[a-zA-Z0-9_.+-]+")) && it !in listOf("bash", "sh") }
                .forEach { link(it, bb) }
        }
        check(applets.waitFor() == 0) { "BusyBox startup failed" }
        rc.writeText("""
            export PS1='\[\033[1;36m\]\w\[\033[0m\] \$ '
            export HISTFILE="${'$'}HOME/.bash_history"
            alias ll='ls -lah'
            printf '\033[1;36mLinux Mobile\033[0m  •  ARM64 / Wayland\n'
            if [ -r ~/.bashrc ]; then . ~/.bashrc; fi
        """.trimIndent())
    }

    fun launch(socket: String, fontPixels: Int): Process {
        val tmpDir = File(root, "tmp").apply { mkdirs() }
        // liblm_foot.so's SHM pool template is patched to a relative path (././.../foot-wayland-shm-...),
        // so foot must run with a writable CWD (tmpDir) while starting the user shell in home (-D).
        val command = ProcessBuilder(
            shell.path, "-c",
            "cd \"\$1\" && shift && exec \"\$@\"",
            "lm-launch",
            tmpDir.path,
            terminal.path, "-F", "-t", "xterm-256color",
            "-D", home.path,
            "-f", "DejaVu Sans Mono:pixelsize=$fontPixels",
            "-o", "workers=2", "-o", "resize-by-cells=no",
            "-o", "pad=6x6", "-o", "security.osc52=disabled",
            shell.path, "--noprofile", "--rcfile", rc.path, "-i",
        )
        command.directory(tmpDir)
        command.environment().apply {
            put("HOME", home.path)
            put("SHELL", File(bin, "bash").path)
            put("PATH", "${bin.path}:/system/bin")
            put("LD_LIBRARY_PATH", libs.path)
            put("TMPDIR", "${root.path}/tmp")
            put("LANG", "C.UTF-8")
            put("TERMINFO", "${root.path}/terminfo")
            put("FONTCONFIG_FILE", fontConfig.path)
            put("FONTCONFIG_PATH", root.path)
            put("XKB_CONFIG_ROOT", xkb.path)
            put("XDG_RUNTIME_DIR", runtime.path)
            put("XDG_CACHE_HOME", "${root.path}/cache")
            put("XDG_SESSION_TYPE", "wayland")
            put("WAYLAND_DISPLAY", socket)
        }
        return command.redirectErrorStream(true).redirectOutput(log).start()
    }
}
