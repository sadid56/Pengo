package dev.pengo.app.nativeui

import android.content.Context
import dev.pengo.app.engine.DesktopAccounts
import dev.pengo.app.engine.ProotCommandBuilder
import dev.pengo.app.engine.RootfsArchive
import dev.pengo.app.engine.RootfsInstaller
import java.io.File

/**
 * Connects a PRoot guest desktop (KDE Plasma Wayland or Phosh) directly to the
 * host WLDroid Wayland compositor socket, bypassing Termux:X11 entirely.
 *
 * Host WLDroid socket is bind-mounted at /tmp/runtime-host inside the guest so
 * nested guest compositors (kwin_wayland / phoc) can still allocate their own
 * child Wayland socket inside /tmp/runtime-mobile without collision.
 */
internal object WaylandGuestBridge {
    const val HOST_RUNTIME_GUEST_PATH = "/tmp/runtime-host"

    fun buildSessionProcess(
        context: Context,
        distroId: String,
        de: String,
        hostSocketPath: String,
        touchMode: String = "direct",
        gpuAcceleration: Boolean = true,
        logFile: File? = null,
    ): ProcessBuilder {
        val rawSocket = File(hostSocketPath)
        val hostSocket = if (rawSocket.isAbsolute) {
            rawSocket
        } else {
            File(context.filesDir, "native/wayland-runtime/$hostSocketPath")
        }
        val hostSocketDir = requireNotNull(hostSocket.parentFile) {
            "Invalid host Wayland socket path: $hostSocketPath"
        }
        val builder = ProotCommandBuilder(context)
        val installer = RootfsInstaller(context, builder)
        val rootfsDir = installer.distroDir(distroId)
        check(installer.isInstalled(distroId)) { "Desktop is not installed: $distroId" }

        // Ensure mobile_wayland.sh (and phosh_power.py for Phosh) are present in guest /tmp.
        val tmpDir = builder.tmpDir(distroId)
        val script = RootfsArchive.member(tmpDir, "mobile_wayland.sh")
        context.assets.open(script.name).use { input ->
            script.outputStream().use { input.copyTo(it) }
        }
        if (de == "phosh") {
            val power = RootfsArchive.member(tmpDir, "phosh_power.py")
            context.assets.open(power.name).use { input ->
                power.outputStream().use { input.copyTo(it) }
            }
        }
        if (de == "plasma" || de == "plasma-mobile") {
            val shim = RootfsArchive.member(tmpDir, "liblm-udev-shim.so")
            context.assets.open(shim.name).use { input ->
                shim.outputStream().use { input.copyTo(it) }
            }
            shim.setReadable(true, false)
            shim.setExecutable(true, false)
        }

        val mode = when (de) {
            "phosh" -> "phosh"
            "plasma", "plasma-mobile" -> "plasma"
            else -> error("Unsupported native Wayland desktop: $de")
        }
        val socketPath = ProotCommandBuilder.DBUS_SESSION_SOCKET
        val initCmd =
            "rm -f $socketPath && dbus-daemon --session --address=unix:path=$socketPath --fork && " +
                "exec /bin/sh /tmp/mobile_wayland.sh $mode $touchMode"

        val pb = builder.buildProcess(
            rootfsDir = rootfsDir,
            command = listOf("/bin/sh", "-c", initCmd),
            killOnExit = true,
            asRoot = false,
            displayConfig = mapOf(
                "desktopEnvironment" to (if (mode == "plasma") "plasma-mobile" else mode),
                "touchMode" to touchMode,
                "gpuAcceleration" to gpuAcceleration,
                "audioEnabled" to true,
            ),
        )

        // Mount the host WLDroid runtime dir separately from guest /tmp/runtime-mobile.
        val cmd = pb.command()
        val bindIdx = cmd.indexOf("-b").coerceAtLeast(1)
        cmd.addAll(bindIdx, listOf("-b", "${hostSocketDir.absolutePath}:$HOST_RUNTIME_GUEST_PATH"))

        val env = pb.environment()
        env.remove("DISPLAY")
        env["LM_NATIVE_WAYLAND"] = "1"
        env["WAYLAND_DISPLAY"] = "$HOST_RUNTIME_GUEST_PATH/${hostSocket.name}"
        env["XDG_SESSION_TYPE"] = "wayland"
        env["GDK_BACKEND"] = "wayland"
        env["QT_QPA_PLATFORM"] = "wayland"
        env["MOZ_ENABLE_WAYLAND"] = "1"
        env["USER"] = DesktopAccounts.username(context, distroId)

        if (logFile != null) {
            pb.redirectOutput(ProcessBuilder.Redirect.appendTo(logFile))
            pb.redirectErrorStream(true)
        }
        return pb
    }
}
