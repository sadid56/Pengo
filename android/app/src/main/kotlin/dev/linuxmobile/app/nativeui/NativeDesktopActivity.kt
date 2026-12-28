package dev.linuxmobile.app.nativeui

import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import android.app.AlertDialog
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.view.SurfaceHolder
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import kotlinx.coroutines.*
import nu.shel.wldroid.compositor.CompositorConfig
import nu.shel.wldroid.compositor.CompositorSession
import nu.shel.wldroid.compositor.CompositorState
import java.io.File

/** Independent Android process so wlroots environment and lifecycle stay local. */
class NativeDesktopActivity : ComponentActivity(), SurfaceHolder.Callback {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val runtime by lazy { NativeRuntime(this) }
    private val waylandView by lazy { WaylandView(this) }
    private val panel by lazy { FrameLayout(this) }
    private val status by lazy { label("Preparing workspace…", 13) }
    private var session: CompositorSession? = null
    private var client: Process? = null
    private var prepared = false
    private val density get() = resources.displayMetrics.density
    private fun dp(size: Int) = (size * density).toInt()

    private fun label(value: String, size: Int) = TextView(this).apply {
        text = value
        textSize = size.toFloat()
        setTextColor(Color.rgb(205, 222, 253))
        setPadding(dp(14), dp(10), dp(14), dp(10))
    }

    private fun button(title: String, action: () -> Unit) = Button(this).apply {
        text = title
        isAllCaps = false
        textSize = 13f
        minimumWidth = 0
        minWidth = 0
        setPadding(0, 0, 0, 0)
        setTextColor(Color.rgb(183, 212, 255))
        setBackgroundResource(android.R.drawable.list_selector_background)
        setOnClickListener { action() }
    }

    private fun row(vararg buttons: Button) = LinearLayout(this).apply {
        gravity = Gravity.CENTER
        for (item in buttons) addView(item, LinearLayout.LayoutParams(0, dp(48), 1f))
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = confirmExit()
        })
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(19, 25, 36))
            addView(status)
            panel.addView(waylandView)
            addView(panel, LinearLayout.LayoutParams(-1, 0, 1f))
            addView(row(
                button("Esc") { waylandView.tapKey(KeyEvent.KEYCODE_ESCAPE) },
                button("Tab") { waylandView.tapKey(KeyEvent.KEYCODE_TAB) },
                button("Ctrl C") { waylandView.tapKey(KeyEvent.KEYCODE_C, true) },
                button("↑") { waylandView.tapKey(KeyEvent.KEYCODE_DPAD_UP) },
                button("↓") { waylandView.tapKey(KeyEvent.KEYCODE_DPAD_DOWN) },
                button("Enter") { waylandView.tapKey(KeyEvent.KEYCODE_ENTER) },
            ))
            addView(row(
                button("Terminal") { if (client == null) connect() else waylandView.showKeyboard() },
                button("Files") { if (prepared) files(runtime.home) },
                button("Notes") { if (prepared) edit(File(runtime.home, "Notes.txt")) },
                button("Close") { confirmExit() },
            ))
        }
        waylandView.holder.addCallback(this)
        setContentView(layout)
        scope.launch {
            try {
                withContext(Dispatchers.IO) { runtime.prepare() }
                prepared = true
                connect()
            } catch (e: Exception) {
                if (isActive) failure(e.message)
            }
        }
    }

    private fun connect() {
        if (!prepared || !waylandView.holder.surface.isValid || isFinishing) return
        scope.launch {
            try {
                val compositor = session ?: CompositorSession(CompositorConfig(
                    cacheDir = runtime.cacheDir, xkbBasePath = runtime.xkb.path,
                    xwaylandEnabled = false,
                )).also { session = it }
                when (compositor.state.value) {
                    CompositorState.PAUSED -> compositor.resume(waylandView.holder.surface)
                    CompositorState.RUNNING -> Unit
                    else -> compositor.start(waylandView.holder.surface)
                }
                waylandView.session = compositor
                if (waylandView.width > 0 && waylandView.height > 0) {
                    compositor.resizeOutput(waylandView.width, waylandView.height)
                }
                if (client != null) return@launch
                val socket = checkNotNull(compositor.socketPath.value)
                val pixels = (14 * density).toInt().coerceIn(14, 60)
                status.text = "Opening Bash…"
                val process = runtime.launch(socket, pixels)
                client = process
                waylandView.requestFocus()
                scope.launch poll@{
                    repeat(100) {
                        if (client !== process) return@poll
                        if (compositor.getClientCount() > 0) {
                            status.text = "Linux Mobile    /    Wayland    /    ARM64"
                            return@poll
                        }
                        delay(100)
                    }
                    if (client === process) status.text = "No Wayland client yet. Close and retry."
                }
                val exit = withContext(Dispatchers.IO) { process.waitFor() }
                if (client === process) {
                    client = null
                    if (exit == 0) status.text = "Shell exited. Tap Terminal to restart."
                    else failure(runtime.log.takeIf { it.exists() }?.readText()?.takeLast(400) ?: "Exit $exit")
                }
            } catch (e: Exception) {
                if (isActive) failure(e.message)
            } catch (e: LinkageError) {
                failure(e.message)

            }
        }
    }

    private fun failure(reason: String?) {
        status.text = "Native session unavailable"
        if (!isFinishing && !isDestroyed) AlertDialog.Builder(this)
            .setTitle("Could not open the desktop")
            .setMessage(reason ?: "Check the Android runtime and available storage.")
            .setPositiveButton("Back to workspace") { _, _ -> finish() }.show()
    }

    override fun surfaceCreated(holder: SurfaceHolder) = connect()
    override fun surfaceChanged(holder: SurfaceHolder, format: Int, w: Int, h: Int) {
        if (session?.state?.value == CompositorState.RUNNING && w > 0 && h > 0) session?.resizeOutput(w, h)
    }
    override fun surfaceDestroyed(holder: SurfaceHolder) {
        waylandView.session = null
        session?.pause()
    }

    private fun files(dir: File) {
        val home = runtime.home.canonicalFile
        val entries = dir.listFiles()?.filter { it.canonicalFile.toPath().startsWith(home.toPath()) }
            ?.sortedWith(compareByDescending<File> { it.isDirectory }.thenBy { it.name }) ?: emptyList()
        val names = entries.map { if (it.isDirectory) "▸  ${it.name}" else it.name }
        val dialog = AlertDialog.Builder(this).setTitle(if (dir == home) "Home" else dir.name)
            .setItems(names.toTypedArray()) { _, index ->
                val file = entries[index]
                if (file.isDirectory) files(file.canonicalFile) else edit(file)
            }
            .setNeutralButton("New file") { _, _ ->
                val field = EditText(this).apply { hint = "Filename"; isSingleLine = true }
                AlertDialog.Builder(this).setTitle("New text file").setView(field)
                    .setNegativeButton("Cancel", null)
                    .setPositiveButton("Create") { _, _ ->
                        val name = field.text.toString().trim()
                        if (name.isNotEmpty() && '/' !in name && name !in listOf(".", "..")) {
                            val file = File(dir, name)
                            if (runCatching { file.createNewFile() }.getOrDefault(false)) edit(file)
                            else toast("Choose an unused filename")
                        }
                    }.show()
            }.setPositiveButton("Done", null)
        if (dir != home) dialog.setNegativeButton("Up") { _, _ -> files(dir.parentFile!!) }
        dialog.show()
    }

    private fun edit(file: File) {
        if (!file.canonicalFile.toPath().startsWith(runtime.home.canonicalFile.toPath()) ||
            (file.exists() && (!file.isFile || file.length() > 262144))) {
            toast("Open a text file up to 256 KB")
            return
        }
        val original = runCatching {
            if (file.exists()) file.readBytes().decodeToString(throwOnInvalidSequence = true) else ""
        }.getOrNull()
        if (original == null || '\u0000' in original) {
            toast("Only UTF-8 text files can be edited")
            return
        }
        val editor = EditText(this).apply {
            typeface = Typeface.MONOSPACE
            textSize = 15f
            minLines = 6
            gravity = Gravity.TOP
            setText(original)
        }
        val dialog = AlertDialog.Builder(this).setTitle(file.name)
            .setView(ScrollView(this).apply { addView(editor) })
            .setNegativeButton("Cancel", null).setPositiveButton("Save", null).show()
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
            runCatching {
                check(!file.exists() || file.readText() == original) { "File changed. Reopen it before saving." }
                file.writeText(editor.text.toString())
            }.onSuccess { dialog.dismiss() }.onFailure { toast(it.message ?: "Unable to save") }
        }
    }

    private fun toast(message: String) = Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    private fun confirmExit() {
        AlertDialog.Builder(this).setTitle("Close workspace?")
            .setMessage("Running terminal commands will stop. Saved files stay in your home folder.")
            .setNegativeButton("Cancel", null).setPositiveButton("Close") { _, _ -> finish() }.show()
    }

    override fun onDestroy() {
        scope.cancel()
        client?.destroy()
        client = null
        waylandView.holder.removeCallback(this)
        session?.stopAsync()
        super.onDestroy()
    }
}
