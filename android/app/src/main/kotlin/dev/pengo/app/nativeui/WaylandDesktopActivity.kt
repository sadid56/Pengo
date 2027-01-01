package dev.pengo.app.nativeui

import android.app.AlertDialog
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.view.SurfaceHolder
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import dev.pengo.app.R
import kotlinx.coroutines.*
import nu.shel.wldroid.compositor.CompositorConfig
import nu.shel.wldroid.compositor.CompositorSession
import nu.shel.wldroid.compositor.CompositorState
import java.io.File

/**
 * Prototype native Wayland host activity for PRoot guest desktops (KDE Plasma
 * Wayland & Phosh). Runs directly on WLDroid's AHardwareBuffer/dmabuf Wayland
 * compositor without Termux:X11 (libXlorie).
 *
 * Launch with intent extras:
 *   - "distroId": container ID (e.g. "arch-plasma", "debian-phosh", "fedora-plasma")
 *   - "de": desktop environment code ("plasma-mobile" or "phosh")
 *   - "touchMode": "direct" or "trackpad"
 *   - "gpuAcceleration": Boolean
 */
class WaylandDesktopActivity : ComponentActivity(), SurfaceHolder.Callback {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val runtime by lazy { NativeRuntime(this) }
    private val waylandView by lazy { WaylandView(this) }
    private val status by lazy { label("Starting Wayland compositor…", 12) }
    private val logFile by lazy { File(filesDir, "native/wayland-guest.log") }
    private var session: CompositorSession? = null
    private var guest: Process? = null
    private var prepared = false
    private val density get() = resources.displayMetrics.density
    private fun dp(size: Int) = (size * density).toInt()

    private val distroId get() = intent.getStringExtra(EXTRA_DISTRO_ID) ?: "debian-phosh"
    private val de get() = intent.getStringExtra(EXTRA_DE) ?: "phosh"
    private val touchMode get() = intent.getStringExtra(EXTRA_TOUCH_MODE) ?: "direct"
    private val gpuEnabled get() = intent.getBooleanExtra(EXTRA_GPU, true)

    private fun label(value: String, size: Int) = TextView(this).apply {
        text = value
        textSize = size.toFloat()
        setTextColor(Color.rgb(205, 222, 253))
        setPadding(dp(12), dp(6), dp(12), dp(6))
    }

    private fun button(title: String, action: () -> Unit) = Button(this).apply {
        text = title
        isAllCaps = false
        textSize = 12f
        minimumWidth = 0
        minWidth = 0
        setPadding(0, 0, 0, 0)
        setTextColor(Color.rgb(183, 212, 255))
        setBackgroundResource(android.R.drawable.list_selector_background)
        setOnClickListener { action() }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = confirmExit()
        })
        val bar = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            setBackgroundColor(Color.rgb(19, 25, 36))
            addView(button("Esc") { waylandView.tapKey(KeyEvent.KEYCODE_ESCAPE) }, LinearLayout.LayoutParams(0, dp(42), 1f))
            addView(button("Super") { waylandView.tapKey(KeyEvent.KEYCODE_META_LEFT) }, LinearLayout.LayoutParams(0, dp(42), 1f))
            addView(button("Kbd") { waylandView.showKeyboard() }, LinearLayout.LayoutParams(0, dp(42), 1f))
            addView(button("Close") { confirmExit() }, LinearLayout.LayoutParams(0, dp(42), 1f))
        }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(19, 25, 36))
            addView(status)
            val panel = FrameLayout(this@WaylandDesktopActivity).apply { addView(waylandView) }
            addView(panel, LinearLayout.LayoutParams(-1, 0, 1f))
            addView(bar)
        }
        waylandView.holder.addCallback(this)
        setContentView(layout)
        scope.launch {
            try {
                withContext(Dispatchers.IO) { runtime.prepare() }
                prepared = true
                connect()
            } catch (e: Throwable) {
                if (isActive) failure("${e.javaClass.simpleName}: ${e.message}\n${e.stackTraceToString().take(600)}")
            }
        }
    }

    private fun connect() {
        if (!prepared || !waylandView.holder.surface.isValid || isFinishing) return
        scope.launch {
            try {
                val compositor = session ?: CompositorSession(
                    CompositorConfig(
                        cacheDir = runtime.cacheDir,
                        xkbBasePath = runtime.xkb.path,
                        xwaylandEnabled = false,
                    ),
                ).also { session = it }
                android.util.Log.i("PengoWayland", "Starting WLDroid compositor (state=${compositor.state.value})")
                when (compositor.state.value) {
                    CompositorState.PAUSED -> compositor.resume(waylandView.holder.surface)
                    CompositorState.RUNNING -> Unit
                    else -> compositor.start(waylandView.holder.surface)
                }
                waylandView.session = compositor
                if (waylandView.width > 0 && waylandView.height > 0) {
                    compositor.resizeOutput(waylandView.width, waylandView.height)
                }
                if (guest != null) return@launch
                var socket: String? = compositor.socketPath.value
                var tries = 0
                while (socket.isNullOrBlank() && tries < 50 && isActive) {
                    delay(100)
                    socket = compositor.socketPath.value
                    tries++
                }
                val resolvedSocket = checkNotNull(socket?.takeIf { it.isNotBlank() }) {
                    "WLDroid did not expose a Wayland socket (state=${compositor.state.value})"
                }
                android.util.Log.i("PengoWayland", "WLDroid socket ready: $resolvedSocket")
                status.text = "Launching $distroId on native Wayland…"
                val pb = withContext(Dispatchers.IO) {
                    logFile.parentFile?.mkdirs()
                    logFile.writeText("[wayland] socket=$resolvedSocket distro=$distroId de=$de gpu=$gpuEnabled\n")
                    WaylandGuestBridge.buildSessionProcess(
                        context = this@WaylandDesktopActivity,
                        distroId = distroId,
                        de = de,
                        hostSocketPath = resolvedSocket,
                        touchMode = touchMode,
                        gpuAcceleration = gpuEnabled,
                        logFile = logFile,
                    )
                }
                val process = withContext(Dispatchers.IO) { pb.start() }
                guest = process
                waylandView.requestFocus()
                scope.launch poll@{
                    repeat(150) {
                        if (guest !== process) return@poll
                        if (compositor.getClientCount() > 0) {
                            status.text = "$distroId · Native Wayland"
                            return@poll
                        }
                        delay(100)
                    }
                    if (guest === process) status.setText(R.string.native_timeout)
                }
                val exit = withContext(Dispatchers.IO) { process.waitFor() }
                if (guest === process) {
                    guest = null
                    if (exit == 0) finish()
                    else {
                        val text = logFile.takeIf { it.exists() }?.readText()?.trim().orEmpty()
                        failure("Exit $exit\n${text.takeLast(800)}")
                    }
                }
            } catch (e: Throwable) {
                if (isActive) failure("${e.javaClass.simpleName}: ${e.message}\n${e.stackTraceToString().take(600)}")
            }
        }
    }

    private fun failure(reason: String?) {
        android.util.Log.e("PengoWayland", "Failure: $reason")
        runCatching {
            logFile.parentFile?.mkdirs()
            logFile.appendText("\n[failure] ${reason ?: "<null>"}\n")
        }
        status.setText(R.string.native_unavailable)
        if (!isFinishing && !isDestroyed) {
            AlertDialog.Builder(this)
                .setTitle("Native Wayland failed")
                .setMessage(reason ?: "Check guest Wayland packages and logs.")
                .setPositiveButton("Back to workspace") { _, _ -> finish() }
                .show()
        }
    }

    override fun surfaceCreated(holder: SurfaceHolder) = connect()
    override fun surfaceChanged(holder: SurfaceHolder, format: Int, w: Int, h: Int) {
        if (session?.state?.value == CompositorState.RUNNING && w > 0 && h > 0) {
            session?.resizeOutput(w, h)
        }
    }
    override fun surfaceDestroyed(holder: SurfaceHolder) {
        waylandView.session = null
        session?.pause()
    }

    private fun confirmExit() {
        AlertDialog.Builder(this)
            .setTitle("Close Wayland desktop?")
            .setMessage("Running desktop apps will stop.")
            .setNegativeButton("Cancel", null)
            .setPositiveButton("Close") { _, _ -> finish() }
            .show()
    }

    override fun onDestroy() {
        scope.cancel()
        guest?.destroy()
        guest = null
        waylandView.holder.removeCallback(this)
        session?.stopAsync()
        super.onDestroy()
    }

    companion object {
        const val EXTRA_DISTRO_ID = "distroId"
        const val EXTRA_DE = "de"
        const val EXTRA_TOUCH_MODE = "touchMode"
        const val EXTRA_GPU = "gpuAcceleration"
    }
}
