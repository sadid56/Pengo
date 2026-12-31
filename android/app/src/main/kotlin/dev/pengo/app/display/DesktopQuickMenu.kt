package dev.pengo.app.display

import androidx.core.content.edit
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.termux.x11.MainActivity as DisplayActivity
import dev.pengo.app.MainActivity
import dev.pengo.app.R
import dev.pengo.app.engine.LinuxEngine
import kotlin.math.abs

/**
 * Draggable Material 3 floating Desktop Tools button that expands inline into
 * a compact action bar without stealing focus from LorieView (so IME keyboard
 * toggling works reliably every time).
 */
internal object DesktopQuickMenu {
    private const val TAG_ROOT = "lm_kbd_toggle"
    private const val TERMUX_X11_CHANGE_PREF = "com.termux.x11.CHANGE_PREFERENCE"

    private val SURFACE_BAR = Color.argb(232, 22, 27, 37)
    private val SURFACE_BTN = Color.argb(200, 24, 30, 42)
    private val ON_SURFACE = Color.rgb(232, 237, 245)
    private val PRIMARY = Color.rgb(138, 180, 248)
    private val SECONDARY = Color.rgb(129, 201, 149)
    private val TERTIARY = Color.rgb(197, 138, 249)
    private val ERROR = Color.rgb(242, 139, 130)
    private val RIPPLE = Color.argb(56, 255, 255, 255)

    fun attach(activity: DisplayActivity) {
        val decor = activity.window.decorView as? ViewGroup ?: return
        if (decor.findViewWithTag<View>(TAG_ROOT) != null) return

        val d = activity.resources.displayMetrics.density
        val btnSize = (44 * d).toInt()
        val margin = (14 * d).toInt()
        val prefs = activity.getSharedPreferences("desktop", Context.MODE_PRIVATE)
        val slop = ViewConfiguration.get(activity).scaledTouchSlop
        val handler = Handler(Looper.getMainLooper())
        val restAlpha = 0.72f

        var expanded = false

        val root = LinearLayout(activity).apply {
            tag = TAG_ROOT
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            isFocusable = false
            isFocusableInTouchMode = false
        }

        val bar = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            val hPad = (6 * d).toInt()
            val vPad = (4 * d).toInt()
            setPadding(hPad, vPad, hPad, vPad)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 16 * d
                setColor(SURFACE_BAR)
                setStroke((1 * d).toInt(), Color.argb(65, 255, 255, 255))
            }
            elevation = 6 * d
            isFocusable = false
        }

        lateinit var fab: ImageButton

        fun clampRootPosition(anchorRightEdge: Boolean = false, prevRight: Float = 0f) {
            root.post {
                val maxX = (decor.width - root.width).coerceAtLeast(0).toFloat()
                val maxY = (decor.height - root.height).coerceAtLeast(0).toFloat()
                val targetX = if (anchorRightEdge) prevRight - root.width else root.x
                root.x = targetX.coerceIn(0f, maxX)
                root.y = root.y.coerceIn(0f, maxY)
            }
        }

        fun collapse() {
            if (!expanded) return
            expanded = false
            val onRightHalf = (root.x + root.width / 2f) > decor.width / 2f
            val prevRight = root.x + root.width
            bar.visibility = View.GONE
            fab.alpha = restAlpha
            fab.setImageResource(R.drawable.ic_desktop_tools_m3)
            fab.background = rippleSurface(
                fillColor = SURFACE_BTN,
                radiusPx = 15 * d,
                strokeColor = Color.argb(75, 255, 255, 255),
                strokePx = (1 * d).toInt(),
            )
            fab.rotation = 90f
            fab.animate()
                .rotation(0f)
                .setDuration(180L)
                .setInterpolator(DecelerateInterpolator())
                .start()
            if (onRightHalf) {
                clampRootPosition(anchorRightEdge = true, prevRight = prevRight)
            }
        }

        fun rebuildBar() {
            bar.removeAllViews()
            val flutterPrefs = activity.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE,
            )
            val isPhosh = prefs.getBoolean("phosh", false)
            val isTrackpad = flutterPrefs.getString("flutter.touchMode", "direct") == "trackpad"
            val mouseHelper = flutterPrefs.getBoolean("flutter.mouseHelper", false)

            // 1. Keyboard toggle (keeps focus on LorieView!)
            bar.addView(iconAction(activity, d, R.drawable.ic_keyboard_m3, PRIMARY, "Keyboard") {
                collapse()
                toggleKeyboardReliable(activity)
            })

            // 2. Input mode toggle (Direct Touch <-> Trackpad)
            bar.addView(
                iconAction(
                    activity,
                    d,
                    R.drawable.ic_touch_m3,
                    if (isTrackpad) SECONDARY else ON_SURFACE,
                    "Input mode",
                    active = isTrackpad,
                ) {
                    val nextTrackpad = !isTrackpad
                    val code = if (nextTrackpad) "trackpad" else "direct"
                    flutterPrefs.edit {
                        putString("flutter.touchMode", code)
                    }
                    prefs.edit {
                        putBoolean("phoshDirect", isPhosh && !nextTrackpad)
                    }
                    val directPhosh = isPhosh && !nextTrackpad
                    val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
                        setPackage(activity.packageName)
                        addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
                        putExtra("touchMode", if (nextTrackpad) "1" else "3")
                        if (directPhosh) putExtra("showStylusClickOverride", "false")
                        putExtra("showMouseHelper", (mouseHelper && !directPhosh).toString())
                    }
                    activity.sendBroadcast(intent)
                    Toast.makeText(
                        activity,
                        if (nextTrackpad) "Trackpad mode" else "Direct Touch mode",
                        Toast.LENGTH_SHORT,
                    ).show()
                    rebuildBar()
                },
            )

            // 3. Mouse helper toggle (when Trackpad is active)
            if (isTrackpad) {
                bar.addView(
                    iconAction(
                        activity,
                        d,
                        R.drawable.ic_mouse_m3,
                        if (mouseHelper) SECONDARY else ON_SURFACE,
                        "Mouse helper",
                        active = mouseHelper,
                    ) {
                        val next = !mouseHelper
                        flutterPrefs.edit {
                            putBoolean("flutter.mouseHelper", next)
                        }
                        val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
                            setPackage(activity.packageName)
                            addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
                            putExtra("showMouseHelper", next.toString())
                        }
                        activity.sendBroadcast(intent)
                        rebuildBar()
                    },
                )
            }

            // 4. Quick Esc & Super keys
            bar.addView(keyAction(activity, d, "Esc") {
                sendChord(activity, intArrayOf(KeyEvent.KEYCODE_ESCAPE))
            })
            bar.addView(keyAction(activity, d, "Super") {
                sendChord(activity, intArrayOf(KeyEvent.KEYCODE_META_LEFT))
            })

            // 5. Phosh controls (brightness & volume)
            if (isPhosh) {
                bar.addView(iconAction(activity, d, R.drawable.ic_tune_m3, TERTIARY, "Phosh controls") {
                    collapse()
                    PhoshControls.show(activity)
                })
            }

            // 6. Back to Pengo app
            bar.addView(iconAction(activity, d, R.drawable.ic_home_m3, PRIMARY, "Back to app") {
                collapse()
                val intent = Intent(activity, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                activity.startActivity(intent)
            })

            // 7. Stop desktop session
            bar.addView(iconAction(activity, d, R.drawable.ic_power_m3, ERROR, "Stop desktop") {
                collapse()
                LinuxEngine.getInstance(activity.applicationContext).stopSession()
            })
        }

        fun expand() {
            if (expanded) return
            expanded = true
            rebuildBar()
            val onRightHalf = (root.x + fab.width / 2f) > decor.width / 2f
            val prevRight = root.x + root.width

            // Place the bar on the side with more room (left of FAB if on right half, else right).
            root.removeAllViews()
            val gap = (6 * d).toInt()
            if (onRightHalf) {
                root.addView(
                    bar,
                    LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                    ).apply { marginEnd = gap },
                )
                root.addView(fab, LinearLayout.LayoutParams(btnSize, btnSize))
            } else {
                root.addView(fab, LinearLayout.LayoutParams(btnSize, btnSize))
                root.addView(
                    bar,
                    LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                    ).apply { marginStart = gap },
                )
            }

            bar.alpha = 0f
            bar.scaleX = 0.90f
            bar.visibility = View.VISIBLE
            bar.animate()
                .alpha(1f)
                .scaleX(1f)
                .setDuration(160L)
                .setInterpolator(DecelerateInterpolator())
                .start()
            fab.alpha = 1f
            fab.setImageResource(R.drawable.ic_close_m3)
            fab.background = rippleSurface(
                fillColor = Color.argb(235, 36, 46, 66),
                radiusPx = btnSize / 2f,
                strokeColor = Color.argb(95, 255, 255, 255),
                strokePx = (1 * d).toInt(),
            )
            fab.rotation = -90f
            fab.animate()
                .rotation(0f)
                .setDuration(200L)
                .setInterpolator(DecelerateInterpolator())
                .start()
            clampRootPosition(anchorRightEdge = onRightHalf, prevRight = prevRight)
        }

        fab = ImageButton(activity).apply {
            visibility = View.VISIBLE
            alpha = restAlpha
            isFocusable = false
            isFocusableInTouchMode = false
            val pad = (11 * d).toInt()
            setPadding(pad, pad, pad, pad)
            scaleType = ImageView.ScaleType.FIT_CENTER
            setImageResource(R.drawable.ic_desktop_tools_m3)
            imageTintList = ColorStateList.valueOf(ON_SURFACE)
            background = rippleSurface(
                fillColor = SURFACE_BTN,
                radiusPx = 15 * d,
                strokeColor = Color.argb(75, 255, 255, 255),
                strokePx = (1 * d).toInt(),
            )
            elevation = 5 * d
            contentDescription = "Desktop tools. Tap to expand, hold for keyboard, drag to move"

            var downRawX = 0f
            var downRawY = 0f
            var startX = 0f
            var startY = 0f
            var dragging = false
            var longPressed = false
            val longPressTask = Runnable {
                if (!dragging) {
                    longPressed = true
                    performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
                    collapse()
                    toggleKeyboardReliable(activity)
                }
            }

            setOnTouchListener { _, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        downRawX = event.rawX
                        downRawY = event.rawY
                        startX = root.x
                        startY = root.y
                        dragging = false
                        longPressed = false
                        alpha = 1.0f
                        handler.postDelayed(longPressTask, 450L)
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        val dx = event.rawX - downRawX
                        val dy = event.rawY - downRawY
                        if (!dragging && (abs(dx) > slop || abs(dy) > slop)) {
                            dragging = true
                            handler.removeCallbacks(longPressTask)
                            if (expanded) collapse()
                        }
                        if (dragging) {
                            val maxX = (decor.width - root.width).coerceAtLeast(0).toFloat()
                            val maxY = (decor.height - root.height).coerceAtLeast(0).toFloat()
                            root.x = (startX + dx).coerceIn(0f, maxX)
                            root.y = (startY + dy).coerceIn(0f, maxY)
                        }
                        true
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        handler.removeCallbacks(longPressTask)
                        if (!expanded) alpha = restAlpha
                        if (dragging) {
                            prefs.edit {
                                putFloat("kbdBtnX", root.x)
                                putFloat("kbdBtnY", root.y)
                            }
                        } else if (event.actionMasked == MotionEvent.ACTION_UP && !longPressed) {
                            performClick()
                            if (expanded) collapse() else expand()
                        }
                        true
                    }
                    else -> false
                }
            }
        }

        root.addView(fab, LinearLayout.LayoutParams(btnSize, btnSize))
        val params = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.END,
        ).apply {
            rightMargin = margin
            bottomMargin = margin
        }
        decor.addView(root, params)

        if (prefs.contains("kbdBtnX") && prefs.contains("kbdBtnY")) {
            val savedX = prefs.getFloat("kbdBtnX", 0f)
            val savedY = prefs.getFloat("kbdBtnY", 0f)
            root.post {
                val maxX = (decor.width - root.width).coerceAtLeast(0).toFloat()
                val maxY = (decor.height - root.height).coerceAtLeast(0).toFloat()
                root.x = savedX.coerceIn(0f, maxX)
                root.y = savedY.coerceIn(0f, maxY)
            }
        }
    }

    private fun toggleKeyboardReliable(activity: DisplayActivity) {
        val view = activity.lorieView
        view.isFocusable = true
        view.isFocusableInTouchMode = true
        view.requestFocus()
        view.post {
            view.toggleKeyboardVisible()
        }
    }

    private fun iconAction(
        context: Context,
        d: Float,
        iconRes: Int,
        tint: Int,
        desc: String,
        active: Boolean = false,
        onClick: () -> Unit,
    ): ImageButton {
        val size = (38 * d).toInt()
        val pad = (9 * d).toInt()
        return ImageButton(context).apply {
            layoutParams = LinearLayout.LayoutParams(size, size).apply {
                val m = (2 * d).toInt()
                setMargins(m, 0, m, 0)
            }
            setPadding(pad, pad, pad, pad)
            scaleType = ImageView.ScaleType.FIT_CENTER
            setImageResource(iconRes)
            imageTintList = ColorStateList.valueOf(tint)
            contentDescription = desc
            isFocusable = false
            isFocusableInTouchMode = false
            background = rippleSurface(
                fillColor = if (active) withAlpha(tint, 44) else Color.TRANSPARENT,
                radiusPx = 12 * d,
            )
            setOnClickListener { onClick() }
        }
    }

    private fun keyAction(
        context: Context,
        d: Float,
        label: String,
        onClick: () -> Unit,
    ): TextView = TextView(context).apply {
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            (34 * d).toInt(),
        ).apply {
            val m = (2 * d).toInt()
            setMargins(m, 0, m, 0)
        }
        text = label
        textSize = 11.5f
        typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
        setTextColor(ON_SURFACE)
        gravity = Gravity.CENTER
        val hPad = (9 * d).toInt()
        setPadding(hPad, 0, hPad, 0)
        isFocusable = false
        isFocusableInTouchMode = false
        background = rippleSurface(
            fillColor = Color.argb(90, 52, 64, 88),
            radiusPx = 10 * d,
        )
        setOnClickListener { onClick() }
    }

    private fun rippleSurface(
        fillColor: Int,
        radiusPx: Float,
        strokeColor: Int = Color.TRANSPARENT,
        strokePx: Int = 0,
    ): RippleDrawable {
        val content = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx
            setColor(fillColor)
            if (strokePx > 0) setStroke(strokePx, strokeColor)
        }
        val mask = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx
            setColor(Color.WHITE)
        }
        return RippleDrawable(ColorStateList.valueOf(RIPPLE), content, mask)
    }

    private fun withAlpha(color: Int, alpha: Int): Int =
        Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color))

    private fun sendChord(activity: DisplayActivity, keys: IntArray) {
        val view = activity.lorieView
        if (!view.connected()) return
        for (k in keys) view.sendKeyEvent(0, k, true)
        for (i in keys.indices.reversed()) view.sendKeyEvent(0, keys[i], false)
    }
}
