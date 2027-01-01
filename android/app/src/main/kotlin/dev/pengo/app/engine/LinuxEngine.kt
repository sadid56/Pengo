package dev.pengo.app.engine

import android.app.ActivityManager
import android.os.SystemClock
import android.content.ComponentName
import androidx.core.content.edit
import android.content.Context
import android.content.Intent
import androidx.core.net.toUri
import android.os.Build
import android.provider.Settings
import android.system.Os
import android.system.OsConstants
import android.system.ErrnoException
import dev.pengo.app.display.PhoshControls
import dev.pengo.app.distros.DistroSpec
import dev.pengo.app.service.LinuxSessionService
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import dev.pengo.app.DesktopApplication

class LinuxEngine internal constructor(private val context: DesktopApplication) {

    private val lowMemoryDevice by lazy {
        val manager = context.getSystemService(ActivityManager::class.java)
        val memory = ActivityManager.MemoryInfo()
        manager.getMemoryInfo(memory)
        manager.isLowRamDevice || memory.totalMem in 1L..(3L * 1024 * 1024 * 1024)
    }

    // Keep blocking child output drains separate from metrics and installation work.
    private val executor = Executors.newFixedThreadPool(if (lowMemoryDevice) 3 else 5)
    private val installPool = Executors.newFixedThreadPool(if (lowMemoryDevice) 1 else 2)
    private val drains = Executors.newFixedThreadPool(if (lowMemoryDevice) 8 else 14)
    private val sessions = Executors.newSingleThreadExecutor()
    private val builder = ProotCommandBuilder(context)
    private val sudoBridge = SudoBridge(context, builder, drains)
    private val statsCollector = SystemStatsCollector(context, executor)
    // Used for stateless helpers (isInstalled, distroDir, remove, hasPartialInstall).
    private val installer = RootfsInstaller(context, builder)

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
                if (e.errno != OsConstants.ESRCH) LogBus.log(runningContainerId, "[stop] PID $pid: ${e.message}")
            }
        },
    )

    @Volatile
    private var activeAppName: String? = null

    private class ActiveInstall(
        val installer: RootfsInstaller,
        @Volatile var stage: String = "downloading",
        @Volatile var progress: Double = 0.0,
        @Volatile var message: String = "",
        @Volatile var cancelled: Boolean = false,
    )

    private val activeInstalls = ConcurrentHashMap<String, ActiveInstall>()
    private val installInProgress get() = activeInstalls.isNotEmpty()

    fun getSystemStatsAsync(onResult: (Map<String, Any?>) -> Unit) {
        executor.execute {
            val running = runningContainerId?.takeIf { isSessionRunning() }
            onResult(statsCollector.collect(running, running?.let { guests.ramMb(it) }))
        }
    }

    fun uninstallApp() {
        val intent = Intent(
            Intent.ACTION_DELETE,
            "package:${context.packageName}".toUri(),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun snapshot(distroId: String): Map<String, Any?> {
        val missing = builder.missingBinaries()
        val owner = runningContainerId?.takeIf { isSessionRunning() }
        val active = activeInstalls[distroId]
        val inProgress = active != null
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
            "installStage" to active?.stage,
            "installProgress" to (active?.progress ?: 0.0),
            "installMessage" to active?.message,
            "sessionRunning" to (owner == distroId),
            "runningContainerId" to owner,
            "activeAppName" to activeAppName?.takeIf { owner == distroId },
            "archAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"),
            "adrenoGpu" to GpuDetector.hasAdrenoDevice(),
            "username" to DesktopAccounts.username(context, distroId),
            "sudoPasswordSet" to DesktopAccounts.hasPassword(context, distroId),
            "sharedStoragePath" to (builder.ensureSharedStorageDir()?.absolutePath ?: ""),
            "externalDisplayConnected" to hasExternalDisplay(),
        )
    }

    fun setSudoPassword(id: String, password: String?, currentPassword: String?) {
        DesktopAccounts.change(context, id, password, currentPassword)
        LogBus.stateChanged()
    }

    fun setLinuxAccount(id: String, username: String, password: String?) {
        RootfsCatalog.validate(id)
        check(!installer.isInstalled(id) && !activeInstalls.containsKey(id)) {
            "Desktop already configured. Use Settings to change its password."
        }
        DesktopAccounts.configure(context, id, username, password)
        LogBus.stateChanged()
    }

    private fun hasExternalDisplay(): Boolean = runCatching {
        val dm = context.getSystemService(android.hardware.display.DisplayManager::class.java)
        dm != null && (dm.getDisplays(android.hardware.display.DisplayManager.DISPLAY_CATEGORY_PRESENTATION).isNotEmpty() ||
            dm.displays.size > 1)
    }.getOrDefault(false)

    private fun hasHardwareKeyboard(): Boolean =
        context.resources.configuration.keyboard == android.content.res.Configuration.KEYBOARD_QWERTY

    fun installDistro(
        distroId: String,
        rootfsUrl: String,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        val label = DistroSpec.fromId(distroId).displayName
        if (installer.isInstalled(distroId)) {
            LogBus.log(distroId, "$label is already installed")
            LogBus.progress(distroId, "ready", 1.0, "$label already installed")
            onComplete(Result.success(Unit))
            return
        }
        lateinit var slot: ActiveInstall
        val jobInstaller = RootfsInstaller(context, builder) { stage, value, message ->
            slot.stage = stage
            slot.progress = value
            slot.message = message
        }
        jobInstaller.begin(distroId)
        slot = ActiveInstall(
            installer = jobInstaller,
            stage = "downloading",
            progress = 0.0,
            message = "Preparing $label installation...",
        )
        if (activeInstalls.putIfAbsent(distroId, slot) != null) {
            onComplete(Result.failure(IllegalStateException("$label is already installing")))
            return
        }
        val activeCount = activeInstalls.size
        startForegroundService(
            if (activeCount > 1) "Installing $activeCount desktops..." else "Installing $label...",
        )
        installPool.execute {
            var outcome: Result<Unit> = Result.success(Unit)
            var succeeded = false
            try {
                jobInstaller.install(distroId, rootfsUrl)
                statsCollector.invalidateStorage()
                succeeded = true
            } catch (t: Throwable) {
                val message = t.message ?: "Install error"
                LogBus.log(distroId, "[error] $message")
                LogBus.progress(distroId, "error", 0.0, message)
                outcome = Result.failure(t)
            } finally {
                val wasCancelled = slot.cancelled
                if (wasCancelled) {
                    runCatching {
                        jobInstaller.remove(distroId)
                        File(context.filesDir, "downloads").listFiles()?.filter {
                            it.name.startsWith("$distroId-rootfs.")
                        }?.forEach { it.delete() }
                        statsCollector.invalidateStorage()
                    }.onFailure { LogBus.log(distroId, "[cancel] ${it.message}") }
                    outcome = Result.failure(IllegalStateException("Installation cancelled"))
                } else if (succeeded) {
                    val deSuffix = distroId.substringAfter('-', "")
                    val deName = when (deSuffix) {
                        "xfce4" -> "XFCE4"
                        "lxqt" -> "LXQt"
                        "plasma" -> "KDE Plasma"
                        "phosh" -> "Phosh"
                        else -> ""
                    }
                    val fullName = if (deName.isNotEmpty()) "$label · $deName" else label
                    LinuxSessionService.notifyDesktopReady(
                        context = context,
                        title = "$fullName ready",
                        body = "Installation complete. Open Pengo to start your desktop.",
                    )
                }
                activeInstalls.remove(distroId, slot)
                if (activeInstalls.isEmpty() && !isSessionRunning()) {
                    stopForegroundService()
                }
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

    private fun mobileInstallCommand(distroId: String, mode: String): String? =
        DistroSpec.fromId(distroId).mobileInstallCommand(mode)

    private fun prepareMobileShell(distroId: String, mode: String) {
        val install = mobileInstallCommand(distroId, mode) ?: return
        val root = installer.distroDir(distroId)
        val marker = File(root, "var/lib/linux-mobile/$mode.ready")
        val isWayland = mode == "phosh" || mode == "plasma-mobile"
        if (mode == "phosh") {
            val power = RootfsArchive.member(builder.tmpDir(distroId), "phosh_power.py")
            context.assets.open(power.name).use { input ->
                power.outputStream().use { input.copyTo(it) }
            }
        }
        if (isWayland) {
            val script = RootfsArchive.member(builder.tmpDir(distroId), "mobile_wayland.sh")
            context.assets.open(script.name).use { input ->
                script.outputStream().use { input.copyTo(it) }
            }
        }
        if (mode == "plasma-mobile") {
            val shim = RootfsArchive.member(builder.tmpDir(distroId), "liblm-udev-shim.so")
            context.assets.open(shim.name).use { input ->
                shim.outputStream().use { input.copyTo(it) }
            }
            shim.setReadable(true, false)
            shim.setExecutable(true, false)
        }
        fun ready(): Boolean {
            if (!isWayland) return true
            val probe = builder.buildProcess(
                rootfsDir = root, command = listOf("/bin/sh", "/tmp/mobile_wayland.sh", mode, "--check"),
            ).start()
            probe.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { LogBus.log(distroId, "[$mode] $it") }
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
                lines.forEach { LogBus.log(distroId, "[$mode] $it") }
            }
            check(process.waitFor() == 0) { "Could not install $mode. Check Console." }
            check(ready()) { "$mode still missing required components. Check Console." }
            marker.parentFile?.mkdirs()
            marker.writeText(install)
        } finally {
            stopForegroundService()
        }
    }

    private fun desktopProfile(config: Map<String, Any?>): String {
        val selected = config["performanceProfile"]
        if (selected is String && selected in setOf("lite", "balanced", "performance")) return selected
        val power = context.getSystemService(android.os.PowerManager::class.java)
        val memory = ActivityManager.MemoryInfo()
        context.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        val hot = Build.VERSION.SDK_INT >= 29 &&
            power.currentThermalStatus >= android.os.PowerManager.THERMAL_STATUS_MODERATE
        return when {
            lowMemoryDevice || memory.lowMemory || power.isPowerSaveMode || hot -> "lite"
            memory.totalMem < 7L * 1024 * 1024 * 1024 -> "balanced"
            else -> "performance"
        }
    }

    private fun startSession(distroId: String, config: Map<String, Any?>) {
        val started = SystemClock.elapsedRealtime()
        val requestedDe = config["desktopEnvironment"] as? String ?: error("Desktop required")
        RootfsCatalog.validate(distroId, requestedDe)
        requireInstalled(distroId)
        check(!isSessionRunning()) { "Stop the running desktop first" }
        stopCurrentSession()
        prepareMobileShell(distroId, requestedDe)
        if (requestedDe == "plasma-mobile" && Build.VERSION.SDK_INT >= 29) {
            val touchMode = if (config["touchMode"] == "trackpad") "trackpad" else "direct"
            val gpuEnabled = (config["gpuAcceleration"] as? Boolean) ?: true
            context.getSharedPreferences("desktop", 0).edit {
                putString("bootDistro", distroId)
                putString("bootDe", requestedDe)
                putString("bootTouch", touchMode)
                putBoolean("bootGpu", gpuEnabled)
            }
            LogBus.log(distroId, "[wayland] Launching $distroId on native WLDroid Wayland compositor (no X11)")
            LogBus.stateChanged()
            return
        }
        // Let the X server initialize while we prepare preferences and the guest.
        val embedded = hasEmbeddedDisplay()
        if (x11Owner != distroId) stopX11()
        val coldStart = embedded && !isX11ServerAlive()
        if (coldStart) startX11Server(distroId)
        val profile = desktopProfile(config)
        applyPointerPrefs(config, profile)
        LogBus.log(distroId, "Desktop profile: $profile")

        val audioEnabled = config["audioEnabled"] as? Boolean ?: true
        val socketPath = ProotCommandBuilder.DBUS_SESSION_SOCKET
        val rootfsDir = installer.distroDir(distroId)
        val sessionCmd = if (File(rootfsDir, "var/lib/linux-mobile/image-version").isFile &&
            File(rootfsDir, "usr/local/bin/lm-session").canExecute()) {
            val input = if (config["touchMode"] == "trackpad") "trackpad" else "direct"
            "/usr/local/bin/lm-session $input"
        } else when (requestedDe) {
            "lxqt" -> "env XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=LXQt QT_QPA_PLATFORM=xcb QT_X11_NO_MITSHM=1 startlxqt"
            "plasma-mobile" -> {
                val input = if (config["touchMode"] == "trackpad") "trackpad" else "direct"
                "/bin/sh /tmp/mobile_wayland.sh plasma $input"
            }
            "phosh" -> {
                val input = if (config["touchMode"] == "trackpad") "trackpad" else "direct"
                "/bin/sh /tmp/mobile_wayland.sh phosh $input"
            }
            else -> {
                check(File(rootfsDir, "usr/bin/startxfce4").exists()) {
                    "XFCE4 not installed yet. Install via Console: ${xfceInstallHint(distroId)}"
                }
                disableXfceCompositing(rootfsDir)
                "startxfce4"
            }
        }
        val pipeName = "audio-${System.nanoTime()}.pcm"
        val audioCmd = if (audioEnabled) {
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
        File(builder.tmpDir(distroId), "lm-desktop-ready").delete()
        context.getSharedPreferences("desktop", 0).edit {
            putString("bootDistro", distroId)
            putString("bootDe", requestedDe)
        }
        val isDark = resolveDarkTheme(config)
        val guestUser = DesktopAccounts.username(context, distroId)
        val distroHost = DistroSpec.fromId(distroId).id
        SudoBridge.applyUserToRootfs(rootfsDir, guestUser)
        SudoBridge.applyShellPrompt(rootfsDir, guestUser, distroHost)
        DesktopThemeSync.apply(rootfsDir, requestedDe, isDark, guestUser)
        val gsettingsCmd = DesktopThemeSync.gsettingsCommand(isDark)
        val rootBg = if (isDark) "#0B0E14" else "#EEF2F7"
        val readyWatcher = DesktopLaunchers.readyWatcher(requestedDe)
        val initCmd =
            "rm -f $socketPath && dbus-daemon --session --address=unix:path=$socketPath --fork && " +
                "${gsettingsCmd}${audioCmd}xsetroot -solid '$rootBg' >/dev/null 2>&1 || true; " +
                "${readyWatcher}exec $sessionCmd"

        val pb = builder.buildProcess(
            rootfsDir = installer.distroDir(distroId),
            command = listOf("/bin/sh", "-c", initCmd),
            killOnExit = true,
            asRoot = false,
            displayConfig = config,
        )

        // Keep renderer tuning local to the desktop, away from terminal workloads.
        val env = pb.environment()
        sudoBridge.start(distroId, rootfsDir)?.let { info ->
            env["LM_SUDO_PORT"] = info.port.toString()
            env["LM_SUDO_TOKEN"] = info.token
            env["LM_SUDO_AUTH"] = if (info.passwordRequired) "1" else "0"
        }
        val gpuEnabled = (config["gpuAcceleration"] as? Boolean) ?: true
        if (gpuEnabled && GpuDetector.hasAdrenoDevice()) {
            LogBus.log(distroId, "[gpu] Adreno GPU acceleration enabled (Turnip + Zink)")
        }
        if (hasExternalDisplay()) {
            LogBus.log(distroId, "[display] External display detected — native landscape mode")
        }
        env["LM_PERFORMANCE_PROFILE"] = profile
        if (profile != "performance") {
            val cpus = Runtime.getRuntime().availableProcessors()
            val lpThreads = if (profile == "lite") {
                minOf(4, cpus)
            } else {
                minOf(6, maxOf(2, cpus - 1))
            }
            val arenaMax = if (profile == "lite") 2 else 4
            env["LP_NUM_THREADS"] = lpThreads.toString()
            env["MALLOC_ARENA_MAX"] = minOf(arenaMax, cpus).toString()
            if (profile == "lite") {
                env["KWIN_COMPOSE"] = "Q"
                env["GSK_RENDERER"] = "cairo"
                env["QT_QUICK_BACKEND"] = "software"
                env["QSG_RENDER_LOOP"] = "basic"
            }
        }
        if (requestedDe == "phosh") {
            pb.environment()["LM_BRIGHTNESS"] =
                PhoshControls.initial(context).toString()
        }
        if (embedded) {
            val socket = File(builder.tmpDir(distroId), ".X11-unix/X0")
            waitForFile(distroId, socket, timeoutMs = 15000L)
            check(socket.exists() && isX11ServerAlive()) { "Embedded X11 failed. Check Console." }
        }
        val process = guests.start(pb, distroId)
        runningContainerId = distroId
        wmProcess = process
        val elapsed = SystemClock.elapsedRealtime() - started
        LogBus.log(distroId, "[startup] $requestedDe process launched in ${elapsed}ms (cold X11: $coldStart)")
        if (audioEnabled) drains.execute {
            LinuxAudio.play(distroId, File(builder.tmpDir(distroId), pipeName)) {
                wmProcess === process && process.isAlive
            }
        }
        val label = "${distroId.substringBefore('-')} • $requestedDe"
        activeAppName = requestedDe
        startForegroundService("$label running")

        drains.execute {
            readOutput(distroId, process, "session")
            sessions.execute {
                if (wmProcess === process) stopSessionSafely()
            }
        }

        LogBus.log(distroId, "Started $label session")
        LogBus.stateChanged()
    }

    private fun readOutput(distroId: String, process: Process, label: String) {
        try {
            process.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { LogBus.log(distroId, "[$label] $it") }
            }
        } catch (e: java.io.IOException) {
            // Android can close the pipe while a worker is blocked in readLine.
            LogBus.log(distroId, "[$label] Output closed: ${e.message}")
        }
        process.waitFor()
        guests.finished(process)
    }

    fun stopSession(expected: String? = null, done: ((Result<Unit>) -> Unit)? = null) {
        sessions.execute {
            val result = if (expected != null && expected != runningContainerId) {
                Result.failure(IllegalStateException("Desktop changed"))
            } else stopSessionSafely()
            done?.invoke(result)
        }
    }

    private fun stopSessionSafely() = runCatching { stopCurrentSession() }
        .onFailure { LogBus.log(runningContainerId, "[stop] ${it.message}") }

    private fun stopCurrentSession() {
        val distroId = runningContainerId ?: return
        if (wmProcess != null || activeAppName != null) {
            sudoBridge.stop()
            DesktopApplication.closeDisplayAndWait()
            LogBus.log(distroId, "[stop] Display closed, stopping Linux processes")
            guests.stop(runningContainerId)
            File(builder.tmpDir(distroId), "lm-desktop-ready").delete()
            wmProcess = null
            runningContainerId = null
            activeAppName = null
            stopForegroundService()
            LogBus.log(distroId, "Stopped Linux session")
            LogBus.stateChanged()
        }
    }

    private val x11Library get() = File(context.applicationInfo.nativeLibraryDir, "libXlorie.so")

    private fun hasEmbeddedDisplay() = x11Library.isFile

    private fun isX11ServerAlive(): Boolean = x11ServerProcess?.isAlive == true

    private var x11Owner: String? = null

    private fun stopX11() {
        val process = x11ServerProcess
        if (process != null && process.isAlive) {
            process.destroy()
            if (!process.waitFor(1, TimeUnit.SECONDS)) {
                process.destroyForcibly()
                check(process.waitFor(1, TimeUnit.SECONDS)) { "Display server did not exit" }
            }
        }
        x11Owner = null
    }

    private fun resolveXkbDir(distroId: String): File? {
        val own = File(installer.distroDir(distroId), "usr/share/X11/xkb")
        if (own.isDirectory) return own
        val distrosRoot = File(context.filesDir, "distros")
        val other = distrosRoot.listFiles()
            ?.asSequence()
            ?.map { File(it, "usr/share/X11/xkb") }
            ?.firstOrNull { it.isDirectory }
        if (other != null) return other
        // Fall back to the XKB keymaps bundled inside the APK so X11 never fails
        // even on older rootfs images that omitted xkeyboard-config.
        val bundled = File(context.filesDir, "xkb-bundled")
        if (!File(bundled, "rules/evdev").isFile) {
            runCatching {
                bundled.mkdirs()
                kotlinx.coroutines.runBlocking {
                    nu.shel.wldroid.compositor.XkbExtractor(context).extract(bundled.absolutePath)
                }
            }
        }
        return bundled.takeIf { it.isDirectory && it.list()?.isNotEmpty() == true }
    }

    private fun startX11Server(distroId: String) {
        try {
            val x11Dir = RootfsArchive.member(builder.tmpDir(distroId), ".X11-unix").apply { mkdirs() }
            File(x11Dir, "X0").delete()
            val apkPath = context.applicationInfo.sourceDir
            val xkbDir = resolveXkbDir(distroId)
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
            pb.environment()["TMPDIR"] = builder.tmpDir(distroId).absolutePath
            pb.environment()["HOME"] = context.filesDir.absolutePath
            if (xkbDir != null) {
                pb.environment()["XKB_CONFIG_ROOT"] = xkbDir.absolutePath
            } else {
                LogBus.log(distroId, "[x11] Missing /usr/share/X11/xkb — install xkeyboard-config (Arch/Fedora) or xkb-data (Debian/Kali)")
            }
            val process = pb.start()
            x11Owner = distroId
            x11ServerProcess = process
            LogBus.log(distroId, "Started embedded Termux:X11 server (:0, Unix socket)")
            drains.execute {
                readOutput(distroId, process, "x11")
                if (x11ServerProcess === process) {
                    x11ServerProcess = null
                }
            }
        } catch (t: Throwable) {
            LogBus.log(distroId, "[x11] Could not auto-start X11 server: ${t.message}")
        }
    }

    private fun waitForFile(distroId: String, file: File, timeoutMs: Long) {
        val start = SystemClock.elapsedRealtime()
        while (SystemClock.elapsedRealtime() - start < timeoutMs) {
            if (file.exists()) {
                LogBus.log(distroId, "[x11] Socket ready: ${file.name}")
                return
            }
            if (!isX11ServerAlive()) {
                LogBus.log(distroId, "[x11] Server exited before creating socket")
                return
            }
            Thread.sleep(if (SystemClock.elapsedRealtime() - start < 1000) 25L else 150L)
        }
        LogBus.log(distroId, "[x11] Timed out waiting for X11 socket ${file.name}")
    }

    fun shutdown() {
        stopSession()
        sessions.execute { guests.stop(); stopX11() }
        for (slot in activeInstalls.values) {
            slot.cancelled = true
            slot.installer.cancel()
        }
    }

    fun cancelInstall(distroId: String) {
        val slot = activeInstalls[distroId] ?: return
        if (slot.cancelled) return
        slot.cancelled = true
        slot.message = "Cancelling setup…"
        slot.installer.cancel()
        LogBus.log(distroId, "Cancelling setup for $distroId")
        LogBus.stateChanged()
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
        check(!isSessionRunning() || runningContainerId == distroId) { "Another desktop is running" }
        applyPointerPrefs(config)
        val startedNow = !isSessionRunning()
        if (startedNow) {
            startSession(distroId, config)
        }

        val owner = wmProcess
        executor.execute {
            if (startedNow) {
                waitForDbusSocket(distroId)
            }

            val pb = builder.buildProcess(
                rootfsDir = installer.distroDir(distroId),
                command = listOf("/bin/sh", "-c", command),
                asRoot = false,
                displayConfig = config,
            )

            if (config["desktopEnvironment"] == "phosh" || config["desktopEnvironment"] == "plasma-mobile") {
                val runtime = File(builder.tmpDir(distroId), "runtime-mobile")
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
                    LogBus.log(distroId, "[error] No Wayland socket. Check compositor startup logs.")
                    return@execute
                }
                pb.environment().remove("DISPLAY")
                pb.environment().putAll(mapOf(
                    "GDK_SCALE" to "1", "QT_SCALE_FACTOR" to "1",
                    "XDG_CURRENT_DESKTOP" to (
                        if (config["desktopEnvironment"] == "phosh") "Phosh:GNOME" else "KDE"
                    ),
                    "MOZ_ENABLE_WAYLAND" to "1",
                ))
                pb.environment().putAll(mapOf(
                    "WAYLAND_DISPLAY" to socket.name, "XDG_SESSION_TYPE" to "wayland",
                    "GDK_BACKEND" to "wayland", "QT_QPA_PLATFORM" to "wayland",
                ))
            }
            // Socket discovery can finish after Stop or a subsequent start.
            sessions.execute launch@{
                if (owner == null || wmProcess !== owner || !owner.isAlive) return@launch
                val process = runCatching { guests.start(pb, distroId) }.getOrElse {
                    LogBus.log(distroId, "[error] Could not start $appName: ${it.message}")
                    return@launch
                }
                activeAppName = appName
                LogBus.log(distroId, "Launched $appName ($command)")
                LogBus.stateChanged()
                drains.execute {
                    readOutput(distroId, process, appName)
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

    private fun waitForDbusSocket(distroId: String, timeoutMs: Long = 2000L) {
        val socketFile = java.io.File(builder.tmpDir(distroId), "dbus-session")
        val deadline = System.currentTimeMillis() + timeoutMs
        while (!socketFile.exists() && System.currentTimeMillis() < deadline) {
            Thread.sleep(100)
        }
    }

    fun openX11Display() {
        val prefs = context.getSharedPreferences("desktop", 0)
        val bootDe = prefs.getString("bootDe", null)
        if (bootDe == "plasma-mobile" && Build.VERSION.SDK_INT >= 29) {
            val intent = Intent(context, dev.pengo.app.nativeui.WaylandDesktopActivity::class.java).apply {
                putExtra(dev.pengo.app.nativeui.WaylandDesktopActivity.EXTRA_DISTRO_ID,
                    prefs.getString("bootDistro", "arch-plasma"))
                putExtra(dev.pengo.app.nativeui.WaylandDesktopActivity.EXTRA_DE, bootDe)
                putExtra(dev.pengo.app.nativeui.WaylandDesktopActivity.EXTRA_TOUCH_MODE,
                    prefs.getString("bootTouch", "direct"))
                putExtra(dev.pengo.app.nativeui.WaylandDesktopActivity.EXTRA_GPU,
                    prefs.getBoolean("bootGpu", true))
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            return
        }
        val intent = Intent().apply {
            component = ComponentName(
                context.packageName,
                "$TERMUX_X11_PACKAGE.MainActivity",
            )
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun applyPointerPrefs(config: Map<String, Any?>, profile: String = desktopProfile(config)) {
        context.getSharedPreferences("desktop", 0).edit {
            putBoolean("phosh", config["desktopEnvironment"] == "phosh")
            putBoolean("phoshDirect", config["desktopEnvironment"] == "phosh" &&
                config["touchMode"] != "trackpad")
            putBoolean("shortcuts", config["shortcuts"] != false)
        }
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
            val externalDisplay = hasExternalDisplay()
            val reduced = !externalDisplay && config["reduceResolution"] == true
            putExtra("displayResolutionMode", if (reduced) "scaled" else "native")
            // Keep 1:1 native pixels when reduced resolution is off or on an external monitor.
            val scale = when {
                !reduced -> 100
                profile == "lite" -> 150
                profile == "balanced" -> 130
                else -> 120
            }
            putExtra("displayScale", scale.toString())
            putExtra("showAdditionalKbd", "false")
            putExtra("additionalKbdVisible", "false")
            putExtra("showIMEWhileExternalConnected", "true")
            putExtra("clipboardEnable", "true")
            putExtra("fullscreen", "true")
            val de = (config["desktopEnvironment"] as? String) ?: "xfce4"
            val orientation = when {
                externalDisplay -> "landscape"
                de == "phosh" -> "portrait"
                else -> "landscape"
            }
            putExtra("forceOrientation", orientation)
        }
        context.sendBroadcast(intent)
    }

    private fun resolveDarkTheme(config: Map<String, Any?>): Boolean =
        when (config["themeMode"] as? String) {
            "dark" -> true
            "light" -> false
            else -> (context.resources.configuration.uiMode and
                android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
                android.content.res.Configuration.UI_MODE_NIGHT_YES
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
                val rootfsDir = installer.distroDir(distroId)
                val guestUser = DesktopAccounts.username(context, distroId)
                SudoBridge.applyUserToRootfs(rootfsDir, guestUser)
                SudoBridge.applyShellPrompt(rootfsDir, guestUser, DistroSpec.fromId(distroId).id)
                val pb = builder.buildProcess(
                    rootfsDir = rootfsDir,
                    command = listOf("/bin/sh", "-c",
                        "if [ -x /bin/bash ]; then exec /bin/bash -il; else exec /bin/sh -il; fi"),
                    asRoot = root,
                    killOnExit = true,
                )
                mapOf("argv" to pb.command().toList(), "env" to pb.environment().toMap())
            })
        }
    }

    @Volatile
    private var activeShellProcess: Process? = null

    @Volatile
    private var activeShellDistro: String? = null

    @Volatile
    private var shellCancelled: Boolean = false

    fun runShellCommand(distroId: String, command: String, asRoot: Boolean = false) {
        requireInstalled(distroId)
        sessions.execute {
            try {
                requireInstalled(distroId)
                val pb = builder.buildProcess(
                    rootfsDir = installer.distroDir(distroId),
                    command = listOf("/bin/sh", "-c", command),
                    asRoot = asRoot,
                    killOnExit = true,
                )
                shellCancelled = false
                val process = guests.start(pb, distroId)
                activeShellProcess = process
                activeShellDistro = distroId
                LogBus.shellCommandState(distroId, running = true)
                drains.execute {
                    try {
                        readOutput(distroId, process, "console")
                        val code = process.exitValue()
                        if (shellCancelled) {
                            LogBus.log(distroId, "[cancelled]")
                        } else if (code == 0) {
                            LogBus.log(distroId, "[done]")
                        } else {
                            LogBus.log(distroId, "[exit $code]")
                        }
                    } finally {
                        if (activeShellProcess === process) {
                            activeShellProcess = null
                            activeShellDistro = null
                            LogBus.shellCommandState(distroId, running = false)
                        }
                    }
                }
            } catch (t: Throwable) {
                LogBus.shellCommandState(distroId, running = false)
                LogBus.log(distroId, "[error] ${t.message}")
            }
        }
    }

    fun cancelShellCommand(distroId: String) {
        val process = activeShellProcess ?: return
        if (activeShellDistro != null && activeShellDistro != distroId) return
        shellCancelled = true
        executor.execute {
            runCatching {
                process.destroy()
                if (!process.waitFor(1500, TimeUnit.MILLISECONDS)) {
                    process.destroyForcibly()
                    process.waitFor(1000, TimeUnit.MILLISECONDS)
                }
                // Remove stale pacman lockfile left behind after mid-install cancellation.
                if (distroId.startsWith("arch-")) {
                    File(installer.distroDir(distroId), "var/lib/pacman/db.lck").delete()
                }
            }
            if (activeShellProcess === process) {
                activeShellProcess = null
                activeShellDistro = null
            }
            LogBus.shellCommandState(distroId, running = false)
        }
    }

    fun searchPackagesAsync(
        distroId: String,
        query: String,
        done: (Result<List<Map<String, String>>>) -> Unit,
    ) {
        executor.execute {
            done(runCatching { searchPackages(distroId, query) })
        }
    }

    private fun searchPackages(distroId: String, rawQuery: String): List<Map<String, String>> {
        val query = rawQuery.trim()
        require(query.isEmpty() || query.matches(Regex("[a-zA-Z0-9._+-]{2,64}"))) {
            "Use 2–64 letters, digits, ., _, +, or -"
        }
        requireInstalled(distroId)
        val spec = DistroSpec.fromId(distroId)
        val rootfs = installer.distroDir(distroId)

        // When query is empty, fetch real package metadata directly from the distro's repo
        // for common ARM64 desktop/dev packages instead of using a static hardcoded list.
        val featured = when (spec.packageManager) {
            "pacman" -> "gimp inkscape krita blender audacity libreoffice-fresh evince vlc mpv ffmpeg chromium filezilla geany neovim tmux git python nodejs rust go sqlitebrowser htop fastfetch nmap wireshark-qt"
            "dnf" -> "gimp inkscape krita blender audacity libreoffice evince vlc mpv ffmpeg-free chromium filezilla geany neovim tmux git python3 nodejs rust golang sqlitebrowser htop fastfetch nmap wireshark"
            else -> "gimp inkscape krita blender audacity libreoffice evince vlc mpv ffmpeg chromium filezilla geany neovim tmux git python3 nodejs rustc golang sqlitebrowser htop fastfetch nmap wireshark"
        }

        val aptListsExist = File(rootfs, "var/lib/apt/lists").listFiles()
            ?.any { it.isFile && "_Packages" in it.name } == true
        val aptSync = if (aptListsExist) {
            ""
        } else {
            "DEBIAN_FRONTEND=noninteractive apt-get " +
                "-o APT::Sandbox::User=root -o Acquire::Languages=none " +
                "-o Acquire::Retries=1 -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 " +
                "update -qq >/dev/null 2>&1 || true; "
        }
        // On Fedora 45 (dnf5): skip huge optional filelists metadata, enable fastestmirror,
        // and prefer cached repodata (-C) before touching the network.
        val dnfBase = "LC_ALL=C dnf -q --setopt=optional_metadata_types= --setopt=metadata_expire=7d --setopt=fastestmirror=True"
        val dnfCacheExists = listOf("var/cache/libdnf5", "var/cache/dnf").any { rel ->
            File(rootfs, rel).walkTopDown().maxDepth(3).any { it.isFile && it.name.endsWith(".solv") }
        }
        val dnfPrefix = if (dnfCacheExists) "$dnfBase -C" else dnfBase

        val cmd = if (query.isEmpty()) {
            when (spec.packageManager) {
                // Single pacman invocation (10x faster than looping under PRoot).
                "pacman" -> "LC_ALL=C pacman -Si $featured 2>/dev/null | awk -F': ' '/^Name[[:space:]]*:/{n=\$2} /^Description[[:space:]]*:/{if(n!=\"\"){print n \" - \" \$2; n=\"\"}}'"
                "dnf" -> {
                    val run = "$dnfPrefix repoquery --available --queryformat='%{name} - %{summary}\\n' $featured 2>/dev/null | sort -u"
                    if (dnfCacheExists) {
                        "out=\$($run); if [ -n \"\$out\" ]; then printf '%s\\n' \"\$out\"; else $dnfBase repoquery --available --queryformat='%{name} - %{summary}\\n' $featured 2>/dev/null | sort -u; fi"
                    } else run
                }
                else -> "${aptSync}LC_ALL=C apt-cache --no-all-versions show $featured 2>/dev/null | awk '/^Package: /{n=substr(\$0,10)} /^Description(-en)?: /{if(n!=\"\"){print n \" - \" substr(\$0,index(\$0,\": \")+2); n=\"\"}}'"
            }
        } else {
            when (spec.packageManager) {
                "pacman" -> "LC_ALL=C pacman -Ss -- '$query' 2>/dev/null | head -n 80"
                "dnf" -> {
                    val run = "$dnfPrefix search -- '$query' 2>/dev/null | head -n 80"
                    if (dnfCacheExists) {
                        "out=\$($run); if [ -n \"\$out\" ]; then printf '%s\\n' \"\$out\"; else $dnfBase search -- '$query' 2>/dev/null | head -n 80; fi"
                    } else run
                }
                else -> "${aptSync}LC_ALL=C apt-cache search -- '$query' 2>/dev/null | head -n 50"
            }
        }
        val needsRoot = when (spec.packageManager) {
            "dnf" -> !dnfCacheExists
            "apt" -> !aptListsExist
            else -> false
        }
        val pb = builder.buildProcess(
            rootfsDir = rootfs,
            command = listOf("/bin/sh", "-c", cmd),
            asRoot = needsRoot,
            killOnExit = true,
        )
        val process = pb.start()
        val lines = process.inputStream.bufferedReader().readLines()
        process.waitFor(45, TimeUnit.SECONDS)
        if (process.isAlive) process.destroyForcibly()

        val parsed = if (query.isEmpty()) {
            parsePackageSearch("apt", lines) // unified "name - description" format
        } else {
            parsePackageSearch(spec.packageManager, lines)
        }
        if (parsed.isEmpty()) return emptyList()
        val installed = installedPackageSet(rootfs, spec.packageManager)
        return parsed
            .filter { row ->
                val pkg = row["name"].orEmpty()
                pkg.isNotEmpty() && pkg !in installed
            }
            .map { row ->
                val pkg = row["name"].orEmpty()
                val icon = findGuestIconPath(rootfs, pkg)
                buildMap {
                    put("name", pkg)
                    put("description", row["description"].orEmpty())
                    put("installed", "false")
                    if (icon != null) put("iconPath", icon)
                }
            }
    }

    private fun installedPackageSet(rootfs: File, pm: String): Set<String> = runCatching {
        val out = HashSet<String>()
        when (pm) {
            "pacman" -> {
                File(rootfs, "var/lib/pacman/local").listFiles()?.forEach { dir ->
                    if (dir.isDirectory) {
                        val name = dir.name.substringBeforeLast('-').substringBeforeLast('-')
                        if (name.isNotEmpty()) out.add(name)
                    }
                }
            }
            "dnf" -> {
                val pb = builder.buildProcess(
                    rootfsDir = rootfs,
                    command = listOf("/bin/sh", "-c", "rpm -qa --qf '%{NAME}\\n' 2>/dev/null"),
                    asRoot = false,
                    killOnExit = true,
                )
                val proc = pb.start()
                proc.inputStream.bufferedReader().forEachLine { line ->
                    val name = line.trim()
                    if (name.isNotEmpty()) out.add(name)
                }
                proc.waitFor(10, TimeUnit.SECONDS)
                if (proc.isAlive) proc.destroyForcibly()
            }
            "apt" -> {
                val status = File(rootfs, "var/lib/dpkg/status")
                if (status.isFile) {
                    var pkg = ""
                    status.forEachLine { line ->
                        when {
                            line.startsWith("Package: ") -> pkg = line.removePrefix("Package: ").trim()
                            line.startsWith("Status: ") && line.contains("install ok installed") && pkg.isNotEmpty() -> {
                                out.add(pkg)
                                pkg = ""
                            }
                            line.isEmpty() -> pkg = ""
                        }
                    }
                }
            }
        }
        out
    }.getOrDefault(emptySet())

    private fun findGuestIconPath(rootfs: File, pkg: String): String? {
        val base = pkg.lowercase().removeSuffix("-fresh").removeSuffix("-qt").removeSuffix("-free")
        val candidates = listOf(
            "usr/share/icons/hicolor/128x128/apps/$base.png",
            "usr/share/icons/hicolor/64x64/apps/$base.png",
            "usr/share/icons/hicolor/48x48/apps/$base.png",
            "usr/share/pixmaps/$base.png",
            "usr/share/icons/hicolor/48x48/apps/$pkg.png",
            "usr/share/pixmaps/$pkg.png",
        )
        return candidates.firstNotNullOfOrNull { rel ->
            File(rootfs, rel).takeIf { it.isFile }?.absolutePath
        }
    }

    private fun parsePackageSearch(pm: String, lines: List<String>): List<Map<String, String>> {
        val results = mutableListOf<Map<String, String>>()
        val seen = HashSet<String>()
        when (pm) {
            "pacman" -> {
                var i = 0
                while (i < lines.size && results.size < 40) {
                    val line = lines[i]
                    if (!line.startsWith(" ") && '/' in line) {
                        val pkg = line.substringAfter('/').substringBefore(' ').trim()
                        val desc = lines.getOrNull(i + 1)?.trim().orEmpty()
                        if (pkg.matches(Regex("[a-zA-Z0-9._+-]+")) && seen.add(pkg)) {
                            results.add(mapOf("name" to pkg, "description" to desc))
                        }
                        i += 2
                    } else {
                        i++
                    }
                }
            }
            "dnf" -> {
                val archSuffix = Regex("\\.(aarch64|noarch|x86_64|armhfp|i686|src)$")
                for (raw in lines) {
                    if (results.size >= 40) break
                    val line = raw.trim()
                    if (line.isEmpty() ||
                        line.startsWith("Matched fields:") ||
                        line.startsWith("===") ||
                        line.startsWith("Updating ") ||
                        line.startsWith("Repositories ") ||
                        line.startsWith("No matches")
                    ) {
                        continue
                    }
                    // Support both dnf4 ("pkg.arch : Summary") and dnf5 ("pkg.arch\tSummary").
                    val parts = when {
                        " : " in line -> line.split(" : ", limit = 2)
                        '\t' in line -> line.split('\t', limit = 2)
                        else -> line.split(Regex("\\s{2,}"), limit = 2)
                    }
                    if (parts.size < 2) continue
                    val rawName = parts[0].trim()
                    val pkg = rawName.replace(archSuffix, "")
                    val desc = parts[1].trim()
                    if (pkg.matches(Regex("[a-zA-Z0-9._+-]+")) && seen.add(pkg)) {
                        results.add(mapOf("name" to pkg, "description" to desc))
                    }
                }
            }
            else -> {
                for (line in lines) {
                    if (results.size >= 40) break
                    val idx = line.indexOf(" - ")
                    if (idx <= 0) continue
                    val pkg = line.substring(0, idx).trim()
                    val desc = line.substring(idx + 3).trim()
                    if (pkg.matches(Regex("[a-zA-Z0-9._+-]+")) && seen.add(pkg)) {
                        results.add(mapOf("name" to pkg, "description" to desc))
                    }
                }
            }
        }
        return results
    }

    fun removeDistro(distroId: String, done: (Result<Unit>) -> Unit) {
        sessions.execute {
            done(runCatching {
                check(!installInProgress) { "Wait for installation to finish" }
                if (runningContainerId == distroId) stopCurrentSession() else guests.stop(distroId)
                if (x11Owner == distroId) stopX11()
                installer.remove(distroId)
                DesktopAccounts.removed(context, distroId)
                statsCollector.invalidateStorage()
                Unit
            })
        }
    }

    private fun xfceInstallHint(distroId: String): String =
        DistroSpec.fromId(distroId).xfceInstallHint()

    private fun isSessionRunning(): Boolean {
        val process = wmProcess ?: return false
        return process.isAlive
    }

    private fun requireInstalled(distroId: String) {
        if (!installer.isInstalled(distroId)) {
            val name = DistroSpec.fromId(distroId).displayName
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
        fun getInstance(context: Context): LinuxEngine =
            (context.applicationContext as DesktopApplication).linuxEngine

        private const val TERMUX_X11_PACKAGE = "com.termux.x11"
        private const val TERMUX_X11_CHANGE_PREF = "com.termux.x11.CHANGE_PREFERENCE"
    }
}
