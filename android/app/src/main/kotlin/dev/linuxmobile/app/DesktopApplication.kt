package dev.linuxmobile.app

import android.app.Activity
import android.app.Application.ActivityLifecycleCallbacks
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import com.termux.x11.LorieApp
import com.termux.x11.MainActivity as DisplayActivity
import kotlin.math.abs

class DesktopApplication : LorieApp(), ActivityLifecycleCallbacks {
    override fun onCreate() {
        super.onCreate()
        registerActivityLifecycleCallbacks(this)
    }

    override fun onActivityResumed(activity: Activity) {
        if (activity !is DisplayActivity) return
        displayRef = java.lang.ref.WeakReference(activity)
        val callback = activity.window.callback ?: return
        if (callback !is DesktopGestures) {
            activity.window.callback = DesktopGestures(activity, callback)
        }
        attachKeyboardToggle(activity)
        attachLoadingOverlay(activity)
        enableImmersiveFullscreen(activity)
    }

    private fun enableImmersiveFullscreen(activity: DisplayActivity) {
        val window = activity.window ?: return
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            window.insetsController?.let { controller ->
                controller.hide(
                    android.view.WindowInsets.Type.statusBars() or
                        android.view.WindowInsets.Type.navigationBars(),
                )
                controller.systemBarsBehavior =
                    android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                )
        }
    }

    private fun attachLoadingOverlay(activity: DisplayActivity) {
        val decor = activity.window.decorView as? ViewGroup ?: return
        if (decor.findViewWithTag<View>(TAG_LOADING) != null) return
        if (runCatching { activity.lorieView.connected() }.getOrDefault(false)) return

        val d = activity.resources.displayMetrics.density
        val overlay = FrameLayout(activity).apply {
            tag = TAG_LOADING
            setBackgroundColor(Color.rgb(20, 24, 32))
            isClickable = false
            isFocusable = false
        }
        val box = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            addView(ProgressBar(activity).apply {
                isIndeterminate = true
            })
            addView(TextView(activity).apply {
                text = "Starting desktop…"
                textSize = 15f
                setTextColor(Color.rgb(232, 237, 245))
                setPadding(0, (14 * d).toInt(), 0, (4 * d).toInt())
            })
            addView(TextView(activity).apply {
                text = "First launch may take a few seconds"
                textSize = 12f
                setTextColor(Color.rgb(154, 165, 184))
            })
        }
        overlay.addView(
            box,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ),
        )
        decor.addView(
            overlay,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )

        val handler = Handler(Looper.getMainLooper())
        var ticks = 0
        val dismiss = {
            if (overlay.parent != null) {
                overlay.animate()
                    .alpha(0f)
                    .setDuration(260)
                    .withEndAction { decor.removeView(overlay) }
                    .start()
            }
        }
        val check = object : Runnable {
            override fun run() {
                ticks++
                val ready = runCatching { activity.lorieView.connected() }.getOrDefault(false)
                if (activity.isFinishing || activity.isDestroyed) return
                if ((ready && ticks >= 6) || ticks >= 50) {
                    dismiss()
                } else {
                    handler.postDelayed(this, 300)
                }
            }
        }
        handler.postDelayed(check, 300)
    }

    private fun attachKeyboardToggle(activity: DisplayActivity) {
        val decor = activity.window.decorView as? ViewGroup ?: return
        if (decor.findViewWithTag<ImageButton>(TAG_KBD_BTN) != null) return
        val d = activity.resources.displayMetrics.density
        val size = (44 * d).toInt()
        val margin = (14 * d).toInt()
        val btn = ImageButton(activity).apply {
            tag = TAG_KBD_BTN
            setImageResource(android.R.drawable.ic_menu_edit)
            imageTintList = android.content.res.ColorStateList.valueOf(Color.WHITE)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.argb(145, 25, 32, 44))
                setStroke((1 * d).toInt(), Color.argb(70, 255, 255, 255))
            }
            contentDescription = "Toggle Keyboard"
            setOnClickListener { activity.toggleKeyboardVisibility() }
        }
        val params = FrameLayout.LayoutParams(size, size, Gravity.BOTTOM or Gravity.END).apply {
            rightMargin = margin
            bottomMargin = margin
        }
        decor.addView(btn, params)
    }

    companion object {
        private const val TAG_KBD_BTN = "lm_kbd_toggle"
        private const val TAG_LOADING = "lm_loading_overlay"
        @Volatile
        private var displayRef: java.lang.ref.WeakReference<DisplayActivity>? = null
        @Volatile
        private var closingProgrammatically = false

        fun closeDisplay() {
            val activity = displayRef?.get() ?: return
            displayRef = null
            closingProgrammatically = true
            activity.runOnUiThread {
                try {
                    if (!activity.isFinishing && !activity.isDestroyed) {
                        activity.finish()
                    }
                } finally {
                    closingProgrammatically = false
                }
            }
        }
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) {
        if (activity !is DisplayActivity) return
        if (displayRef?.get() === activity) {
            displayRef = null
        }
        if (activity.isFinishing && !closingProgrammatically) {
            runCatching {
                dev.linuxmobile.app.engine.LinuxEngine
                    .getInstance(activity.applicationContext)
                    .stopSession()
            }
        }
    }
}

// Keep one- and two-finger motion on the original XInput path. Once three
// contacts take over, cancel the previous stream so no touch is left pressed.
private class DesktopGestures(
    private val display: DisplayActivity,
    private val delegate: Window.Callback,
) : Window.Callback by delegate {
    private var tracking = false
    private var fired = false
    private var startX = 0f
    private var startY = 0f
    private val threshold = 64f * display.resources.displayMetrics.density

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        val action = event.actionMasked
        if (action == MotionEvent.ACTION_DOWN) tracking = false
        if (!tracking && action == MotionEvent.ACTION_POINTER_DOWN && event.pointerCount == 3 &&
            display.getSharedPreferences("desktop", 0).getBoolean("shortcuts", true) &&
            display.lorieView.connected()
        ) {
            val cancel = MotionEvent.obtain(event)
            cancel.action = MotionEvent.ACTION_CANCEL
            delegate.dispatchTouchEvent(cancel)
            cancel.recycle()
            tracking = true
            fired = false
            startX = centerX(event)
            startY = centerY(event)
        }
        if (!tracking) return delegate.dispatchTouchEvent(event)
        if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) tracking = false
        if (event.pointerCount != 3 || action == MotionEvent.ACTION_POINTER_UP) fired = true
        if (action == MotionEvent.ACTION_MOVE && !fired) {
            val dx = centerX(event) - startX
            val dy = centerY(event) - startY
            if (maxOf(abs(dx), abs(dy)) >= threshold) {
                fired = true
                when {
                    abs(dy) > abs(dx) -> chord(if (dy < 0) KeyEvent.KEYCODE_META_LEFT else KeyEvent.KEYCODE_ESCAPE)
                    dx < 0 -> chord(KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_TAB)
                    else -> chord(KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_TAB)
                }
            }
        }
        return true
    }

    private fun centerX(e: MotionEvent) = (e.getX(0) + e.getX(1) + e.getX(2)) / 3f
    private fun centerY(e: MotionEvent) = (e.getY(0) + e.getY(1) + e.getY(2)) / 3f

    private fun chord(vararg keys: Int) {
        val view = display.lorieView
        if (!view.connected()) return
        for (key in keys) view.sendKeyEvent(0, key, true)
        for (i in keys.indices.reversed()) view.sendKeyEvent(0, keys[i], false)
    }
}
