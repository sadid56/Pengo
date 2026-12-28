package dev.linuxmobile.app.display

import android.app.Activity
import android.os.FileObserver
import android.view.View
import dev.linuxmobile.app.DesktopApplication

/** A Linux focus flag highlights the always-available keyboard button without inspecting input. */
@Suppress("DEPRECATION")
internal class KeyboardHint(activity: Activity) {
    private val button = activity.window.decorView.findViewWithTag<View>(DesktopApplication.TAG_KBD_BTN)
    private val flag = activity.filesDir.resolve("shared_tmp/lm-typing-focus")
    private var active = false
    private val dim = Runnable {
        button.alpha = 0.6f
    }
    private val observer = object : FileObserver(flag.parentFile!!.path,
        FileObserver.CREATE or FileObserver.DELETE) {
        override fun onEvent(event: Int, path: String?) {
            if (path == flag.name) button.post { if (active) refresh() }
        }
    }

    fun start() {
        active = true
        button.visibility = View.VISIBLE
        observer.startWatching()
        refresh()
    }

    private fun refresh() {
        button.removeCallbacks(dim)
        if (flag.exists()) reveal() else button.postDelayed(dim, 120)
    }

    fun reveal() {
        button.removeCallbacks(dim)
        button.visibility = View.VISIBLE
        button.alpha = 1.0f
        button.postDelayed(dim, 6000)
    }

    fun stop() {
        active = false
        observer.stopWatching()
        button.removeCallbacks(dim)
        dim.run()
    }
}
