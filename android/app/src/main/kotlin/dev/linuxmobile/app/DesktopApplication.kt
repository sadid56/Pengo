package dev.linuxmobile.app

import android.app.Activity
import android.app.Application.ActivityLifecycleCallbacks
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ViewGroup
import android.view.Window
import android.widget.FrameLayout
import android.widget.ImageButton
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
        @Volatile
        private var displayRef: java.lang.ref.WeakReference<DisplayActivity>? = null

        fun closeDisplay() {
            val activity = displayRef?.get() ?: return
            displayRef = null
            activity.runOnUiThread {
                if (!activity.isFinishing && !activity.isDestroyed) {
                    activity.finish()
                }
            }
        }
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit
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
