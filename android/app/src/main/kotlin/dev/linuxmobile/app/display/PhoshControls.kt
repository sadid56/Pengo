package dev.linuxmobile.app.display

import android.app.Activity
import dev.linuxmobile.app.engine.RuntimePaths
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.FileObserver
import android.provider.Settings
import android.widget.Button
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import java.lang.ref.WeakReference

internal object PhoshControls {
    private var observer: FileObserver? = null
    private var slider: WeakReference<SeekBar>? = null

    fun initial(context: Context): Int = runCatching {
        (Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS) *
            100 / 255).coerceIn(1, 100)
    }.getOrDefault(50)

    private fun brightness(activity: Activity, percent: Int) {
        val window = activity.window
        window.attributes = window.attributes.apply {
            screenBrightness = percent.coerceIn(1, 100) / 100f
        }
        slider?.get()?.progress = percent
    }

    @Suppress("DEPRECATION")
    fun attach(activity: Activity) {
        detach()
        if (!activity.getSharedPreferences("desktop", 0).getBoolean("phosh", false)) return
        val owner = WeakReference(activity)
        observer = object : FileObserver(RuntimePaths.displayTmp(activity).path, FileObserver.CLOSE_WRITE) {
            override fun onEvent(event: Int, path: String?) {
                if (path == null || !path.startsWith("lm-brightness-")) return
                val value = path.removePrefix("lm-brightness-").toIntOrNull() ?: return
                val screen = owner.get() ?: return
                if (value in 1..100) screen.runOnUiThread {
                    if (observer === this && !screen.isDestroyed) brightness(screen, value)
                }
            }
        }.also { it.startWatching() }
    }

    fun detach() {
        observer?.stopWatching()
        observer = null
        slider = null
    }

    fun show(activity: Activity) {
        val audio = activity.getSystemService(AudioManager::class.java)
        val stream = AudioManager.STREAM_MUSIC
        val pad = (20 * activity.resources.displayMetrics.density).toInt()
        val layout = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, 0)
        }
        fun control(label: String, limit: Int, value: Int, update: (Int) -> Unit): SeekBar {
            layout.addView(TextView(activity).apply { text = label })
            return SeekBar(activity).apply {
                max = limit
                progress = value
                minimumHeight = pad * 2
                setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                    override fun onProgressChanged(bar: SeekBar, level: Int, user: Boolean) {
                        if (user) update(level)
                    }
                    override fun onStartTrackingTouch(bar: SeekBar) = Unit
                    override fun onStopTrackingTouch(bar: SeekBar) = Unit
                })
                layout.addView(this)
            }
        }
        val current = activity.window.attributes.screenBrightness
        val dialog = AlertDialog.Builder(activity).setTitle("Phosh controls")
            .setView(layout).setPositiveButton("Done", null).create()
        val brightnessBar = control("Linux window brightness", 100,
            if (current < 0) initial(activity) else (current * 100).toInt()) {
            brightness(activity, it)
            dialog.window?.let { w ->
                w.attributes = w.attributes.apply { screenBrightness = it.coerceIn(1, 100) / 100f }
            }
        }
        slider = WeakReference(brightnessBar)
        control("Android media volume", audio.getStreamMaxVolume(stream), audio.getStreamVolume(stream)) {
            runCatching { audio.setStreamVolume(stream, it, 0) }.onFailure {
                audio.adjustStreamVolume(stream, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
            }
        }
        for ((label, action) in listOf("Wi-Fi" to Settings.ACTION_WIFI_SETTINGS,
            "Bluetooth" to Settings.ACTION_BLUETOOTH_SETTINGS,
            "Battery" to Settings.ACTION_BATTERY_SAVER_SETTINGS,
            "Display" to Settings.ACTION_DISPLAY_SETTINGS)) {
            layout.addView(Button(activity).apply {
                text = label
                setOnClickListener {
                    dialog.dismiss()
                    runCatching { activity.startActivity(Intent(action)) }.onFailure {
                        Toast.makeText(activity, "Settings unavailable", Toast.LENGTH_SHORT).show()
                    }
                }
            })
        }
        dialog.setOnDismissListener { if (slider?.get() === brightnessBar) slider = null }
        dialog.show()
    }
}
