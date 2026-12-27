package dev.linuxmobile.app

import android.app.Activity
import android.os.FileObserver
import android.view.View

/** A Linux focus flag drives visibility without inspecting input or polling. */
@Suppress("DEPRECATION")
internal class KeyboardHint(activity: Activity) {
    private val button = activity.window.decorView.findViewWithTag<View>(DesktopApplication.TAG_KBD_BTN)
    private val flag = activity.filesDir.resolve("shared_tmp/lm-typing-focus")
    private var active = false
    private val hide = Runnable { button.visibility = View.GONE }
    private val observer = object : FileObserver(flag.parentFile!!.path,
        FileObserver.CREATE or FileObserver.DELETE) {
        override fun onEvent(event: Int, path: String?) {
            if (path == flag.name) button.post { if (active) refresh() }
        }
    }

    fun start() {
        active = true
        observer.startWatching()
        refresh()
    }

    private fun refresh() {
        button.removeCallbacks(hide)
        if (flag.exists()) reveal() else button.postDelayed(hide, 120)
    }

    fun reveal() {
        button.removeCallbacks(hide)
        button.visibility = View.VISIBLE
        button.postDelayed(hide, 6000)
    }

    fun stop() {
        active = false
        observer.stopWatching()
        button.removeCallbacks(hide)
        hide.run()
    }
}
