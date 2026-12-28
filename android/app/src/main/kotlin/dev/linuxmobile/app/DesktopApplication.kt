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
        PhoshControls.attach(activity)
        attachKeyboardToggle(activity)
        keyboard?.stop()
        keyboard = KeyboardHint(activity).also { it.start() }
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
        val started = android.os.SystemClock.elapsedRealtime()
        val dismiss = {
            if (overlay.parent != null) {
                overlay.animate()
                    .alpha(0f)
                    .setDuration(140)
                    .withEndAction { decor.removeView(overlay) }
                    .start()
            }
        }
        val check = object : Runnable {
            override fun run() {
                if (activity.isFinishing || activity.isDestroyed || overlay.parent == null) return
                val ready = runCatching { activity.lorieView.connected() }.getOrDefault(false)
                val elapsed = android.os.SystemClock.elapsedRealtime() - started
                if (ready || elapsed >= 15_000L) {
                    dismiss()
                } else {
                    handler.postDelayed(this, if (elapsed < 1000) 50L else 250L)
                }
            }
        }
        overlay.postOnAnimation(check)
    }

    private var keyboard: KeyboardHint? = null
    internal fun revealKeyboard() { keyboard?.reveal() }

    private fun attachKeyboardToggle(activity: DisplayActivity) {
        val decor = activity.window.decorView as? ViewGroup ?: return
        if (decor.findViewWithTag<ImageButton>(TAG_KBD_BTN) != null) return
        val d = activity.resources.displayMetrics.density
        val size = (44 * d).toInt()
        val margin = (14 * d).toInt()
        val btn = ImageButton(activity).apply {
            tag = TAG_KBD_BTN
            visibility = View.VISIBLE
            alpha = 0.6f
            setImageResource(android.R.drawable.ic_menu_edit)
            imageTintList = android.content.res.ColorStateList.valueOf(Color.WHITE)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.argb(170, 25, 32, 44))
                setStroke((1 * d).toInt(), Color.argb(90, 255, 255, 255))
            }
            contentDescription = "Toggle Keyboard"
            setOnClickListener {
                activity.toggleKeyboardVisibility()
            }
            if (activity.getSharedPreferences("desktop", 0).getBoolean("phosh", false)) {
                contentDescription = "Keyboard. Hold for Phosh controls"
                setOnLongClickListener { PhoshControls.show(activity); true }
            }
        }
        val params = FrameLayout.LayoutParams(size, size, Gravity.BOTTOM or Gravity.END).apply {
            rightMargin = margin
            bottomMargin = margin
        }
        decor.addView(btn, params)
    }

    companion object {
        internal const val TAG_KBD_BTN = "lm_kbd_toggle"
        private const val TAG_LOADING = "lm_loading_overlay"
        // Accessed only on the main looper. finish() returns before onDestroy.
        private var displayRef: java.lang.ref.WeakReference<DisplayActivity>? = null
        private val pending = java.util.WeakHashMap<DisplayActivity, java.util.concurrent.CountDownLatch>()

        fun closeDisplayAndWait() {
            check(Looper.myLooper() != Looper.getMainLooper())
            val closed = java.util.concurrent.CountDownLatch(1)
            Handler(Looper.getMainLooper()).post {
                val activity = displayRef?.get()
                if (activity == null || activity.isDestroyed) {
                    closed.countDown()
                } else {
                    pending[activity] = closed
                    if (!activity.isFinishing) activity.finish()
                }
            }
            check(closed.await(5, java.util.concurrent.TimeUnit.SECONDS)) {
                "Desktop is still closing. Please retry."
            }
        }
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) {
        if (activity is DisplayActivity) displayRef = java.lang.ref.WeakReference(activity)
    }
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) {
        if (activity is DisplayActivity) {
            keyboard?.stop()
            keyboard = null
            PhoshControls.detach()
            (activity.window.callback as? DesktopGestures)?.clearPending()
        }
    }
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) {
        if (activity !is DisplayActivity) return
        val current = displayRef?.get() === activity
        if (current) {
            displayRef = null
        }
        val closed = pending.remove(activity)
        // Let Android finish tearing down the window after the lifecycle callback.
        if (closed != null) Handler(Looper.getMainLooper()).post { closed.countDown() }
        if (current && activity.isFinishing && closed == null) {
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
    private var tapCandidate = false
    private var startX = 0f
    private var startY = 0f
    private val threshold = 64f * display.resources.displayMetrics.density

    private val density = display.resources.displayMetrics.density
    private val slop = android.view.ViewConfiguration.get(display).scaledTouchSlop
    private val handler = Handler(Looper.getMainLooper())
    private var pending: MotionEvent? = null
    private var edgeY = 0f
    private val releaseDown = Runnable { forwardDown(false) }

    fun clearPending() {
        handler.removeCallbacks(releaseDown)
        pending?.recycle()
        pending = null
    }

    private fun forwardDown(asSwipe: Boolean) {
        val down = pending ?: return
        pending = null
        handler.removeCallbacks(releaseDown)
        if (asSwipe) down.setLocation(down.x, edgeY)
        try {
            delegate.dispatchTouchEvent(down)
        } finally {
            down.recycle()
        }
    }

    // Start inside the mandatory system gesture area's inner boundary.
    // Only inward drags get an edge origin. Taps and long presses retain their coordinates.
    private fun queuePhoshDown(e: MotionEvent): Boolean {
        if (!display.getSharedPreferences("desktop", 0).getBoolean("phoshDirect", false) ||
            e.getToolType(0) != MotionEvent.TOOL_TYPE_FINGER) return false
        val view = display.lorieView
        if (!view.connected() || view.height < 200 * density) return false
        val rect = android.graphics.Rect()
        if (!view.getGlobalVisibleRect(rect)) return false
        val decor = display.window.decorView
        if (e.x !in (rect.left + rect.width() * .25f)..(rect.left + rect.width() * .75f)) return false
        val insets = decor.rootWindowInsets
        if (android.os.Build.VERSION.SDK_INT >= 30 &&
            insets?.isVisible(android.view.WindowInsets.Type.ime()) == true) return false
        @Suppress("DEPRECATION")
        val mandatory = if (android.os.Build.VERSION.SDK_INT >= 29)
            insets?.mandatorySystemGestureInsets else null
        val top = maxOf(28 * density, (mandatory?.top ?: 0) + 4 * density)
        val bottom = maxOf(28 * density, (mandatory?.bottom ?: 0) + 4 * density)
        val band = 28 * density
        edgeY = when {
            rect.top <= top && e.y in top..(top + band) -> rect.top + 1f
            decor.height - rect.bottom <= bottom &&
                decor.height - e.y in bottom..(bottom + band) -> rect.bottom - 2f
            else -> return false
        }
        pending = MotionEvent.obtain(e)
        handler.postDelayed(releaseDown, 150)
        return true
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        val action = event.actionMasked
        if (action == MotionEvent.ACTION_DOWN) {
            tracking = false
            clearPending()
            if (queuePhoshDown(event)) return true
        }
        pending?.let { down ->
            if (action == MotionEvent.ACTION_CANCEL) {
                clearPending()
                return true
            }
            val dx = abs(event.x - down.x)
            val dy = event.y - down.y
            if (action == MotionEvent.ACTION_MOVE && maxOf(dx, abs(dy)) < slop) return true
            val inward = if (edgeY < down.y) dy else -dy
            forwardDown(action == MotionEvent.ACTION_MOVE && inward >= slop && inward > dx)
        }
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
            tapCandidate = true
            startX = centerX(event)
            startY = centerY(event)
        }
        if (!tracking) return delegate.dispatchTouchEvent(event)
        if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) tracking = false
        if (action == MotionEvent.ACTION_POINTER_UP && event.pointerCount == 3 &&
            tapCandidate && !fired && event.eventTime - event.downTime < 400) {
            (display.application as? DesktopApplication)?.revealKeyboard()
        }
        if (event.pointerCount != 3 || action == MotionEvent.ACTION_POINTER_UP) fired = true
        if (action == MotionEvent.ACTION_MOVE && !fired) {
            val dx = centerX(event) - startX
            val dy = centerY(event) - startY
            if (maxOf(abs(dx), abs(dy)) > slop) tapCandidate = false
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
