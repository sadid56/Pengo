package dev.linuxmobile.app.engine

import android.app.ActivityManager
import android.os.SystemClock
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.system.Os
import android.system.OsConstants
import android.system.ErrnoException
import dev.linuxmobile.app.service.LinuxSessionService
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import dev.linuxmobile.app.DesktopApplication

class LinuxEngine private constructor(private val context: Context) {

    private val lowMemoryDevice by lazy {
        val manager = context.getSystemService(ActivityManager::class.java)
        val memory = ActivityManager.MemoryInfo()
        manager.getMemoryInfo(memory)
        manager.isLowRamDevice || memory.totalMem in 1L..(3L * 1024 * 1024 * 1024)
    }

    private val executor = Executors.newCachedThreadPool()
    private val sessions = Executors.newSingleThreadExecutor()
    private val builder = ProotCommandBuilder(context)
    private val statsCollector = SystemStatsCollector(context, executor)
    private val installer = RootfsInstaller(context, builder) { stage, value, message ->
        installStage = stage
        installProgress = value
        installMessage = message
    }

    @Volatile
    private var wmProcess: Process? = null

    @Volatile
    private var runningContainerId: String? = null

    @Volatile
    private var x11ServerProcess: Process? = null

    private val guests = SessionProcesses(
        hostPid = android.os.Process.myPid(),
        uid = android.os.Process.myUid(),
        signal = { pid, force ->
            try {
                Os.kill(pid, if (force) OsConstants.SIGKILL else OsConstants.SIGTERM)
            } catch (e: ErrnoException) {
                if (e.errno != OsConstants.ESRCH) LogBus.log("[stop] PID $pid: ${e.message}")
            }
        },
    )

    @Volatile
    private var activeAppName: String? = null

    @Volatile
    private var installInProgress: Boolean = false

    @Volatile
    private var installStage: String? = null

    @Volatile
    private var installProgress: Double = 0.0

    @Volatile
    private var installMessage: String? = null

    fun getSystemStatsAsync(onResult: (Map<String, Any?>) -> Unit) {
        executor.execute {
            val running = runningContainerId?.takeIf { isSessionRunning() }
            onResult(statsCollector.collect(running, running?.let { guests.ramMb(it) }))
        }
    }

    fun uninstallApp() {
        val intent = Intent(
            Intent.ACTION_DELETE,
            Uri.parse("package:${context.packageName}"),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun snapshot(distroId: String): Map<String, Any?> {
        val missing = builder.missingBinaries()
        val inProgress = installInProgress
        return mapOf(
            "lowMemoryDevice" to lowMemoryDevice,
            "nativeReady" to (Build.VERSION.SDK_INT >= 29 && listOf(
                "liblm_foot.so", "liblm_bash.so", "libwldroid-compositor.so", "libbusybox.so",
            ).all { File(context.applicationInfo.nativeLibraryDir, it).isFile }),
            "binariesReady" to missing.isEmpty(),
            "missingBinaries" to missing,
            "x11Installed" to hasEmbeddedDisplay(),
            "distroInstalled" to installer.isInstalled(distroId),
            "installInProgress" to inProgress,
            "installResumable" to installer.hasPartialInstall(distroId),
            "rootfsExtracted" to installer.isExtracted(distroId),
            "installStage" to if (inProgress) installStage else null,
            "installProgress" to if (inProgress) installProgress else 0.0,
            "installMessage" to if (inProgress) installMessage else null,
            "sessionRunning" to isSessionRunning(),
            "activeAppName" to activeAppName,
            "archAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"),
        )
    }

    fun installDistro(
        distroId: String,
        rootfsUrl: String,
        bootstrapAsset: String,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        val label = when {
            distroId.startsWith("debian") -> "Debian"
            distroId.startsWith("kali") -> "Kali Linux"
            distroId.startsWith("fedora") -> "Fedora"
            else -> "Arch Linux"
        }
        if (installer.isInstalled(distroId)) {
            LogBus.log("$label is already installed")
            LogBus.progress("ready", 1.0, "$label already installed")
            onComplete(Result.success(Unit))
            return
        }
        synchronized(this) {
            if (installInProgress) {
                onComplete(Result.failure(IllegalStateException("Installation already in progress")))
                return
            }
            installInProgress = true
        }
        installStage = "downloading"
        installProgress = 0.0
        installMessage = "Preparing $label installation..."
        startForegroundService("Installing $label...")
        executor.execute {
            var outcome: Result<Unit> = Result.success(Unit)
            try {
                installer.install(distroId, rootfsUrl, bootstrapAsset)
                statsCollector.invalidateStorage()
            } catch (t: Throwable) {
                val message = t.message ?: "Install error"
                LogBus.log("[error] $message")
                LogBus.progress("error", 0.0, message)
                outcome = Result.failure(t)
            } finally {
                if (!isSessionRunning()) stopForegroundService()
                installInProgress = false
                installStage = null
                installProgress = 0.0
                installMessage = null
                LogBus.stateChanged()
            }
            onComplete(outcome)
        }
    }

    fun startSessionAsync(
        distroId: String,
        config: Map<String, Any?>,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        sessions.execute {
            val outcome = runCatching { startSession(distroId, config) }
            onComplete(outcome)
        }
    }

    private val mobilePackages = mapOf(
        "plasma-mobile" to "plasma-mobile plasma-workspace kwin-wayland qt6-wayland xwayland qml6-module-org-kde-kirigamiaddons-formcard",
        "phosh" to "phosh phoc xwayland python3-gi dbus-bin gnome-settings-daemon-common gnome-settings-daemon librsvg2-common",
    )

    private fun mobileInstallCommand(distroId: String, mode: String): String? {
        return when {
            distroId.startsWith("arch") -> {
                val pkgs = when (mode) {
                    "plasma-mobile" -> "plasma-mobile plasma-workspace kwin qt6-wayland xorg-xwayland xorg-xrandr"
                    "phosh" -> "phosh phoc python-gobject gnome-settings-daemon librsvg xorg-xrandr"
                    else -> return null
                }
                "pacman -Sy --noconfirm --needed $pkgs"
            }
            distroId.startsWith("fedora") -> {
                val pkgs = when (mode) {
                    "plasma-mobile" -> "plasma-mobile plasma-workspace kwin-wayland qt6-qtwayland xorg-x11-server-Xwayland xrandr"
                    "phosh" -> "phosh phoc python3-gobject dbus-tools gnome-settings-daemon librsvg2 xrandr"
                    else -> return null
                }
                "dnf install -y $pkgs"
            }
            else -> {
                val pkgs = mobilePackages[mode] ?: return null
                "export DEBIAN_FRONTEND=noninteractive; apt-get update && " +
                    "apt-get install -y --no-install-recommends $pkgs x11-xserver-utils"
            }
        }
    }

    private fun prepareMobileShell(distroId: String, mode: String) {
        val install = mobileInstallCommand(distroId, mode) ?: return
        val root = installer.distroDir(distroId)
        val marker = File(root, "var/lib/linux-mobile/$mode.ready")
        val verify = mode == "phosh"
        if (verify) {
            val power = File(builder.sharedTmpDir, "phosh_power.py")
            context.assets.open(power.name).use { input ->
                power.outputStream().use { input.copyTo(it) }
            }
            val script = File(builder.sharedTmpDir, "mobile_wayland.sh")
            context.assets.open(script.name).use { input ->
                script.outputStream().use { input.copyTo(it) }
            }
        }
        fun ready(): Boolean {
            if (!verify) return true
            val probe = builder.buildProcess(
                rootfsDir = root, command = listOf("/bin/sh", "/tmp/mobile_wayland.sh", mode, "--check"),
            ).start()
            probe.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { LogBus.log("[$mode] $it") }
            }
            return probe.waitFor() == 0
        }
        if (marker.exists() && ready()) return
        startForegroundService("Installing $mode packages")
        try {
            val process = builder.buildProcess(
                rootfsDir = root, command = listOf("/bin/sh", "-c", install), asRoot = true,
            ).start()
            process.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { LogBus.log("[$mode] $it") }
            }
            check(process.waitFor() == 0) { "Could not install $mode. Check Console." }
            check(ready()) { "$mode still missing required components. Check Console." }
            marker.parentFile?.mkdirs()
            marker.writeText(install)
        } finally {
            stopForegroundService()
        }
    }

    // The launcher receives only transport type and charge percentage.
    private fun writeLiteStatus() {
        runCatching {
            val battery = context.getSystemService(android.os.BatteryManager::class.java)
                .getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY)
            val net = context.getSystemService(android.net.ConnectivityManager::class.java)
            val caps = net.getNetworkCapabilities(net.activeNetwork)
            val link = when {
                caps == null -> "Offline"
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) -> "Wi-Fi"
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) -> "Mobile"
                else -> "Online"
            }
            val dir = builder.sharedTmpDir
            val tmp = File.createTempFile("lite-status-", ".tmp", dir)
            try {
                tmp.writeText(if (battery in 0..100) "$link   $battery%" else link)
                tmp.renameTo(File(dir, "lm-lite-status"))
            } finally {
                tmp.delete()
            }
        }
    }

    private fun startSession(distroId: String, config: Map<String, Any?>) {
        val started = SystemClock.elapsedRealtime()
        requireInstalled(distroId)
        stopCurrentSession()

        val requestedDe = config["desktopEnvironment"] as? String ?: "xfce4"
        prepareMobileShell(distroId, requestedDe)
        // Let the X server initialize while we prepare preferences and the guest.
        val embedded = hasEmbeddedDisplay()
        val coldStart = embedded && !isX11ServerAlive()
        if (coldStart) startX11Server(distroId)
        applyPointerPrefs(config)

        val audioEnabled = config["audioEnabled"] as? Boolean ?: true
        val socketPath = ProotCommandBuilder.DBUS_SESSION_SOCKET
        val rootfsDir = installer.distroDir(distroId)
        val sessionCmd = when (requestedDe) {
            "lxqt" -> "env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=LXQt QT_QPA_PLATFORM=xcb QT_X11_NO_MITSHM=1 startlxqt"
            "plasma-mobile" -> "env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=KDE startplasma-x11"
            "phosh" -> {
                val input = if (config["touchMode"] == "trackpad") "trackpad" else "direct"
                "/bin/sh /tmp/mobile_wayland.sh phosh $input"
            }
            "openbox" -> {
                check(File(rootfsDir, "usr/local/bin/lm-lite").isFile) {
                    "Linux Mobile Lite is missing from this Openbox image."
                }
                "env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=Openbox /usr/local/bin/lm-lite"
            }
            else -> {
                if (File(rootfsDir, "usr/bin/startxfce4").exists()) {
                    disableXfceCompositing(rootfsDir)
                    "startxfce4"
                } else {
                    LogBus.log(
                        "[de] XFCE4 not installed yet — falling back. Install via Console: " +
                            xfceInstallHint(distroId),
                    )
                    "openbox --replace"
                }
            }
        }
        val phoshAudio = audioEnabled
        val pipeName = "audio-${System.nanoTime()}.pcm"
        val audioCmd = if (phoshAudio) {
            // Match the socket used by PRoot clients. The guest has no Android sound device.
            "mkdir -p /tmp/pulse && chmod 700 /tmp/pulse && " +
                "PULSE_RUNTIME_PATH=/tmp/pulse pulseaudio -n --daemonize=yes " +
                "--log-target=stderr --exit-idle-time=-1 --use-pid-file=no " +
                "-L module-native-protocol-unix " +
                "-L 'module-pipe-sink sink_name=Android file=/tmp/$pipeName format=s16le rate=48000 channels=2' " +
                "-L module-suspend-on-idle || echo '[audio] PulseAudio startup failed'; "
        } else {
            ""
        }
        val lxqtSetup = if (requestedDe == "lxqt") {
            "if [ ! -f ~/.config/lxqt/.lm-defaults-v2 ]; then " +
                "mkdir -p ~/.config/lxqt ~/.config/autostart && " +
                "printf '[General]\\nwindow_manager=openbox\\n' > ~/.config/lxqt/session.conf && " +
                "ICON_THEME=Adwaita; [ -d /usr/share/icons/Papirus ] && ICON_THEME=Papirus; " +
                "printf '[General]\\ntheme=dark\\nicon_theme=%s\\n' \"${'$'}ICON_THEME\" > ~/.config/lxqt/lxqt.conf && " +
                "printf '[Desktop Entry]\\nType=Application\\nHidden=true\\n' > ~/.config/autostart/lxqt-powermanagement.desktop && " +
                "touch ~/.config/lxqt/.lm-defaults-v2; fi; "
        } else {
            ""
        }
        val lxqtSetup = if (requestedDe == "lxqt") {
            "if [ ! -f ~/.config/lxqt/.lm-defaults-v2 ]; then " +
                "mkdir -p ~/.config/lxqt ~/.config/autostart && " +
                "printf '[General]\\nwindow_manager=openbox\\n' > ~/.config/lxqt/session.conf && " +
                "ICON_THEME=Adwaita; [ -d /usr/share/icons/Papirus ] && ICON_THEME=Papirus; " +
                "printf '[General]\\ntheme=dark\\nicon_theme=%s\\n' \"${'$'}ICON_THEME\" > ~/.config/lxqt/lxqt.conf && " +
                "printf '[Desktop Entry]\\nType=Application\\nHidden=true\\n' > ~/.config/autostart/lxqt-powermanagement.desktop && " +
                "touch ~/.config/lxqt/.lm-defaults-v2; fi; "
        } else {
            ""
        }
        val xfceSetup = if (sessionCmd == "startxfce4") {
            // Only seed defaults once per profile. Retry if xfconf was unavailable.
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
        val focusScript = File(builder.sharedTmpDir, "typing_focus.py")
        context.assets.open(focusScript.name).use { input ->
            focusScript.outputStream().use { input.copyTo(it) }
        }
        File(builder.sharedTmpDir, "lm-typing-focus").delete()
        File(builder.sharedTmpDir, "lm-desktop-ready").delete()
        context.getSharedPreferences("desktop", 0).edit()
            .putString("bootDistro", distroId)
            .putString("bootDe", requestedDe)
            .apply()
        val readyCheck = when (requestedDe) {
            "phosh" -> "[ -S /tmp/runtime-mobile/wayland-0 ] && grep -qsx 'phosh' /proc/[0-9]*/comm"
            "plasma-mobile" -> "grep -qsx 'plasmashell' /proc/[0-9]*/comm"
            "lxqt" -> "grep -qsx 'lxqt-panel' /proc/[0-9]*/comm"
            "openbox" -> "grep -qsx 'lm-lite' /proc/[0-9]*/comm"
            else -> "grep -qsx 'xfce4-panel' /proc/[0-9]*/comm"
        }
        val settleDelay = when (requestedDe) {
            "phosh" -> "1.4"
            "plasma-mobile" -> "1.2"
            "openbox" -> "0.7"
            else -> "0.9"
        }
        val readyWatcher = "(i=0; while [ \"${'$'}i\" -lt 80 ]; do " +
            "if $readyCheck; then sleep $settleDelay; : > /tmp/lm-desktop-ready; break; fi; " +
            "sleep 0.25; i=${'$'}((i+1)); done) & "
        val initCmd =
            "rm -f $socketPath && dbus-daemon --session --address=unix:path=$socketPath --fork && " +
                "${audioCmd}xsetroot -solid '#0B0E14' >/dev/null 2>&1 || true; " +
                "if command -v python3 >/dev/null; then python3 -I /tmp/typing_focus.py & fi; " +
                "$readyWatcher" +
                "${xfceSetup}${lxqtSetup}exec $sessionCmd"

        val pb = builder.buildProcess(
            rootfsDir = installer.distroDir(distroId),
            command = listOf("/bin/sh", "-c", initCmd),
            killOnExit = true,
            asRoot = false,
            displayConfig = config,
        )

        if (requestedDe == "openbox") {
            pb.environment()["TZ"] = java.util.TimeZone.getDefault().id
            writeLiteStatus()
        }
        if (requestedDe == "phosh") {
            pb.environment()["LM_BRIGHTNESS"] =
                dev.linuxmobile.app.PhoshControls.initial(context).toString()
        }
        if (embedded) {
            val socket = File(builder.sharedTmpDir, ".X11-unix/X0")
            waitForFile(socket, timeoutMs = 15000L)
            check(socket.exists() && isX11ServerAlive()) { "Embedded X11 failed. Check Console." }
        }
        val process = guests.start(pb, distroId)
        runningContainerId = distroId
        wmProcess = process
        val elapsed = SystemClock.elapsedRealtime() - started
        LogBus.log("[startup] $requestedDe process launched in ${elapsed}ms (cold X11: $coldStart)")
        if (requestedDe == "openbox") executor.execute {
            while (wmProcess === process && process.isAlive) {
                if (process.waitFor(30, java.util.concurrent.TimeUnit.SECONDS)) break
                if (wmProcess === process) writeLiteStatus()
            }
        }
        if (phoshAudio) executor.execute {
            PhoshAudio.play(File(builder.sharedTmpDir, pipeName)) {
                wmProcess === process && process.isAlive
            }
        }
        val label = "${distroId.substringBefore('-')} • $requestedDe"
        activeAppName = requestedDe
        startForegroundService("$label running")

        executor.execute {
            readOutput(process, "session")
            sessions.execute {
                if (wmProcess === process) stopSessionSafely()
            }
        }

        LogBus.log("Started $label session")
        LogBus.stateChanged()
    }

    private fun readOutput(process: Process, label: String) {
        try {
            process.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { LogBus.log("[$label] $it") }
            }
        } catch (e: java.io.IOException) {
            // Android can close the pipe while a worker is blocked in readLine.
            LogBus.log("[$label] Output closed: ${e.message}")
        }
        process.waitFor()
        guests.finished(process)
    }

    fun stopSession(done: ((Result<Unit>) -> Unit)? = null) {
        sessions.execute {
            val result = stopSessionSafely()
            done?.invoke(result)
        }
    }

    private fun stopSessionSafely() = runCatching { stopCurrentSession() }
        .onFailure { LogBus.log("[stop] ${it.message}") }

    private fun stopCurrentSession() {
        if (guests.hasChildren() || wmProcess != null || activeAppName != null) {
            DesktopApplication.closeDisplayAndWait()
            LogBus.log("[stop] Display closed, stopping Linux processes")
            guests.stop()
            File(builder.sharedTmpDir, "lm-desktop-ready").delete()
            wmProcess = null
            runningContainerId = null
            activeAppName = null
            stopForegroundService()
            LogBus.log("Stopped Linux session")
            LogBus.stateChanged()
        }
    }

    private val x11Library get() = File(context.applicationInfo.nativeLibraryDir, "libXlorie.so")

    private fun hasEmbeddedDisplay() = x11Library.isFile

    private fun isX11ServerAlive(): Boolean = x11ServerProcess?.isAlive == true

    private fun startX11Server(distroId: String) {
        try {
            val x11Dir = File(builder.sharedTmpDir, ".X11-unix").apply { mkdirs() }
            File(x11Dir, "X0").delete()
            val apkPath = context.applicationInfo.sourceDir
            val xkbDir = File(installer.distroDir(distroId), "usr/share/X11/xkb")
            val pb = ProcessBuilder(
                "/system/bin/app_process",
                "/",
                "--nice-name=termux-x11",
                "$TERMUX_X11_PACKAGE.CmdEntryPoint",
                ":0",
                "-nolisten", "tcp",
            )
            pb.redirectErrorStream(true)
            pb.environment()["LM_X11_LIBRARY"] = x11Library.absolutePath
            pb.environment()["CLASSPATH"] = apkPath
            pb.environment()["TMPDIR"] = builder.sharedTmpDir.absolutePath
            pb.environment()["HOME"] = context.filesDir.absolutePath
            if (xkbDir.exists()) {
                pb.environment()["XKB_CONFIG_ROOT"] = xkbDir.absolutePath
            }
            val process = pb.start()
            x11ServerProcess = process
            LogBus.log("Started embedded Termux:X11 server (:0, Unix socket)")
            executor.execute {
                readOutput(process, "x11")
                if (x11ServerProcess === process) {
                    x11ServerProcess = null
                }
            }
        } catch (t: Throwable) {
            LogBus.log("[x11] Could not auto-start X11 server: ${t.message}")
        }
    }

    private fun waitForFile(file: File, timeoutMs: Long) {
        val start = SystemClock.elapsedRealtime()
        while (SystemClock.elapsedRealtime() - start < timeoutMs) {
            if (file.exists()) {
                LogBus.log("[x11] Socket ready: ${file.name}")
                return
            }
            if (!isX11ServerAlive()) {
                LogBus.log("[x11] Server exited before creating socket")
                return
            }
            Thread.sleep(if (SystemClock.elapsedRealtime() - start < 1000) 25L else 150L)
        }
        LogBus.log("[x11] Timed out waiting for X11 socket ${file.name}")
    }

    fun shutdown() {
        stopSession()
        installer.cancel()
        installInProgress = false
        installStage = null
        installProgress = 0.0
        installMessage = null
        LogBus.stateChanged()
    }

    fun cancelInstall(distroId: String) {
        installer.cancel()
        installInProgress = false
        installStage = null
        installProgress = 0.0
        installMessage = "Cancelling setup…"
        LogBus.log("Cancelling setup for $distroId and clearing partial files…")
        LogBus.stateChanged()
        executor.execute {
            runCatching { Thread.sleep(300) }
            runCatching { installer.remove(distroId) }
            statsCollector.invalidateStorage()
            val downloadsDir = File(context.filesDir, "downloads")
            if (downloadsDir.isDirectory) {
                downloadsDir.listFiles { file ->
                    file.name.startsWith("$distroId-rootfs")
                }?.forEach { file ->
                    runCatching { file.delete() }
                }
            }
            installMessage = null
            runCatching { stopForegroundService() }
            LogBus.log("Cancelled and cleared partial setup for $distroId")
            LogBus.stateChanged()
        }
    }

    fun launchAppAsync(
        distroId: String,
        appName: String,
        command: String,
        config: Map<String, Any?>,
        done: (Result<Unit>) -> Unit,
    ) {
        sessions.execute { done(runCatching { launchApp(distroId, appName, command, config) }) }
    }

    private fun launchApp(
        distroId: String,
        appName: String,
        command: String,
        config: Map<String, Any?>,
    ) {
        requireInstalled(distroId)
        applyPointerPrefs(config)
        val startedNow = !isSessionRunning()
        if (startedNow) {
            startSession(distroId, config)
        }

        val owner = wmProcess
        executor.execute {
            if (startedNow) {
                waitForDbusSocket()
            }

            val pb = builder.buildProcess(
                rootfsDir = installer.distroDir(distroId),
                command = listOf("/bin/sh", "-c", command),
                asRoot = false,
                displayConfig = config,
            )

            if (config["desktopEnvironment"] == "phosh") {
                val runtime = File(builder.sharedTmpDir, "runtime-mobile")
                val deadline = android.os.SystemClock.elapsedRealtime() + 15000L
                var socket: File? = null
                while (isSessionRunning() && android.os.SystemClock.elapsedRealtime() < deadline) {
                    socket = runtime.listFiles()?.firstOrNull { candidate ->
                        candidate.name.matches(Regex("wayland-[0-9]+")) && runCatching {
                            android.net.LocalSocket().use { client ->
                                client.connect(android.net.LocalSocketAddress(
                                    candidate.absolutePath, android.net.LocalSocketAddress.Namespace.FILESYSTEM,
                                ))
                            }
                        }.isSuccess
                    }
                    if (socket != null) break
                    Thread.sleep(200)
                }
                if (socket == null) {
                    LogBus.log("[error] No Wayland socket. Check compositor startup logs.")
                    return@execute
                }
                if (config["desktopEnvironment"] == "phosh") {
                    pb.environment().remove("DISPLAY")
                    pb.environment().putAll(mapOf(
                        "GDK_SCALE" to "1", "QT_SCALE_FACTOR" to "1",
                        "XDG_CURRENT_DESKTOP" to "Phosh:GNOME", "MOZ_ENABLE_WAYLAND" to "1",
                    ))
                }
                pb.environment().putAll(mapOf(
                    "WAYLAND_DISPLAY" to socket.name, "XDG_SESSION_TYPE" to "wayland",
                    "GDK_BACKEND" to "wayland", "QT_QPA_PLATFORM" to "wayland",
                ))
            }
            // Socket discovery can finish after Stop or a subsequent start.
            sessions.execute launch@{
                if (owner == null || wmProcess !== owner || !owner.isAlive) return@launch
                val process = runCatching { guests.start(pb, distroId) }.getOrElse {
                    LogBus.log("[error] Could not start $appName: ${it.message}")
                    return@launch
                }
                activeAppName = appName
                LogBus.log("Launched $appName ($command)")
                LogBus.stateChanged()
                executor.execute {
                    readOutput(process, appName)
                    sessions.execute {
                        if (wmProcess === owner && activeAppName == appName) {
                            activeAppName = null
                            LogBus.stateChanged()
                        }
                    }
                }
            }
        }

        if (hasEmbeddedDisplay()) {
            openX11Display()
        }
    }

    private fun waitForDbusSocket(timeoutMs: Long = 2000L) {
        val socketFile = java.io.File(builder.sharedTmpDir, "dbus-session")
        val deadline = System.currentTimeMillis() + timeoutMs
        while (!socketFile.exists() && System.currentTimeMillis() < deadline) {
            Thread.sleep(100)
        }
    }

    fun openX11Display() {
        val intent = Intent().apply {
            component = ComponentName(
                context.packageName,
                "$TERMUX_X11_PACKAGE.MainActivity",
            )
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun applyPointerPrefs(config: Map<String, Any?>) {
        context.getSharedPreferences("desktop", 0).edit()
            .putBoolean("phosh", config["desktopEnvironment"] == "phosh")
            .putBoolean("phoshDirect", config["desktopEnvironment"] == "phosh" &&
                config["touchMode"] != "trackpad")
            .putBoolean("shortcuts", config["shortcuts"] != false).apply()
        val touchMode = if ((config["touchMode"] as? String) == "trackpad") "1" else "3"
        val mouseHelper = (config["mouseHelper"] as? Boolean) ?: false
        val tapToMove = (config["tapToMove"] as? Boolean) ?: true
        val invertScrolling = (config["invertScrolling"] as? Boolean) ?: false
        val pointerCapture = (config["pointerCapture"] as? Boolean) ?: false
        val scaleTouchpad = (config["scaleTouchpad"] as? Boolean) ?: true
        val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
            setPackage(context.packageName)
            addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
            putExtra("touchMode", touchMode)
            val directPhosh = config["desktopEnvironment"] == "phosh" && touchMode == "3"
            if (directPhosh) putExtra("showStylusClickOverride", "false")
            putExtra("showMouseHelper", (mouseHelper && !directPhosh).toString())
            putExtra("tapToMove", tapToMove.toString())
            putExtra("invertScrolling", invertScrolling.toString())
            putExtra("pointerCapture", pointerCapture.toString())
            putExtra("scaleTouchpad", scaleTouchpad.toString())
            val reduced = config["reduceResolution"] == true
            putExtra("displayResolutionMode", if (reduced) "scaled" else "native")
            // Keep 1:1 native pixels when reduced resolution is off so icons/text stay crisp.
            putExtra("displayScale", if (reduced) "130" else "100")
            putExtra("showAdditionalKbd", "false")
            putExtra("additionalKbdVisible", "false")
            putExtra("showIMEWhileExternalConnected", "true")
            putExtra("clipboardEnable", "true")
            putExtra("fullscreen", "true")
            val de = (config["desktopEnvironment"] as? String) ?: "xfce4"
            val orientation = when (de) {
                "openbox" -> "auto"
                "phosh" -> "portrait"
                else -> "landscape"
            }
            putExtra("forceOrientation", orientation)
        }
        context.sendBroadcast(intent)
    }

    private fun disableXfceCompositing(rootfsDir: File) {
        try {
            val xfwmFile = File(
                rootfsDir,
                "home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml",
            )
            xfwmFile.parentFile?.mkdirs()
            if (!xfwmFile.exists()) {
                xfwmFile.writeText(
                    """<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="use_compositing" type="bool" value="false"/>
    <property name="vblank_mode" type="string" value="off"/>
    <property name="box_move" type="bool" value="true"/>
    <property name="box_resize" type="bool" value="true"/>
  </property>
</channel>
""",
                )
            }
        } catch (_: Throwable) {
        }
    }

    fun openBatterySettings() {
        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    // Launched on its own PTY, outside the desktop process registry.
    fun terminalConfig(distroId: String, root: Boolean, done: (Result<Map<String, Any>>) -> Unit) {
        executor.execute {
            done(runCatching {
                requireInstalled(distroId)
                check(builder.missingBinaries().isEmpty()) { "Linux runtime is incomplete" }
                val pb = builder.buildProcess(
                    rootfsDir = installer.distroDir(distroId),
                    command = listOf("/bin/sh", "-c",
                        "if [ -x /bin/bash ]; then exec /bin/bash -il; else exec /bin/sh -il; fi"),
                    asRoot = root,
                    killOnExit = true,
                )
                mapOf("argv" to pb.command().toList(), "env" to pb.environment().toMap())
            })
        }
    }

    fun runShellCommand(distroId: String, command: String) {
        requireInstalled(distroId)
        sessions.execute {
            try {
                requireInstalled(distroId)
                val pb = builder.buildProcess(
                    rootfsDir = installer.distroDir(distroId),
                    command = listOf("/bin/sh", "-c", command),
                    asRoot = false,
                )
                val process = guests.start(pb, distroId)
                executor.execute {
                    readOutput(process, "console")
                    val code = process.exitValue()
                    if (code != 0) LogBus.log("[exit $code]")
                }
            } catch (t: Throwable) {
                LogBus.log("[error] ${t.message}")
            }
        }
    }

    fun removeDistro(distroId: String, done: (Result<Unit>) -> Unit) {
        sessions.execute {
            done(runCatching {
                stopCurrentSession()
                installer.remove(distroId)
                statsCollector.invalidateStorage()
                Unit
            })
        }
    }

    private fun xfceInstallHint(distroId: String): String = when {
        distroId.startsWith("fedora") -> "sudo dnf install -y xfce4-session xfce4-panel xfdesktop xfwm4 xfce4-terminal"
        distroId.startsWith("arch") -> "sudo pacman -S --noconfirm xfce4 xfce4-terminal"
        else -> "sudo apt-get update && sudo apt-get install -y --no-install-recommends xfce4 xfce4-terminal"
    }

    private fun isSessionRunning(): Boolean {
        val process = wmProcess ?: return false
        return process.isAlive
    }

    private fun requireInstalled(distroId: String) {
        if (!installer.isInstalled(distroId)) {
            val name = when {
                distroId.startsWith("debian") -> "Debian"
                distroId.startsWith("ubuntu") -> "Ubuntu"
                distroId.startsWith("fedora") -> "Fedora"
                else -> "Arch Linux"
            }
            throw IllegalStateException("$name is not installed yet")
        }
        val missing = builder.missingBinaries()
        if (missing.isNotEmpty()) {
            throw IllegalStateException("Missing ARM64 binaries: ${missing.joinToString(", ")}")
        }
    }

    private fun startForegroundService(status: String) {
        val intent = Intent(context, LinuxSessionService::class.java).apply {
            action = LinuxSessionService.ACTION_START
            putExtra(LinuxSessionService.EXTRA_STATUS, status)
        }
        context.startForegroundService(intent)
    }

    private fun stopForegroundService() {
        runCatching {
            context.stopService(Intent(context, LinuxSessionService::class.java))
        }
    }

    companion object {
        @Volatile
        private var instance: LinuxEngine? = null

        fun getInstance(context: Context): LinuxEngine {
            return instance ?: synchronized(this) {
                instance ?: LinuxEngine(context.applicationContext).also { instance = it }
            }
        }

        private const val TERMUX_X11_PACKAGE = "com.termux.x11"
        private const val TERMUX_X11_CHANGE_PREF = "com.termux.x11.CHANGE_PREFERENCE"
    }
}
