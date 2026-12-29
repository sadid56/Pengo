package dev.linuxmobile.app.display

import android.app.Dialog
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import com.termux.x11.MainActivity as DisplayActivity
import dev.linuxmobile.app.MainActivity
import dev.linuxmobile.app.R
import dev.linuxmobile.app.engine.LinuxEngine

/** Material 3 quick-tools menu for the live embedded X11 desktop. */
internal object DesktopQuickMenu {
    private const val TERMUX_X11_CHANGE_PREF = "com.termux.x11.CHANGE_PREFERENCE"

    // Material 3 dark surface & accent tokens matching the Flutter app theme.
    private val SURFACE_HIGH = Color.rgb(27, 32, 43)
    private val SURFACE_HIGHEST = Color.rgb(38, 45, 60)
    private val ON_SURFACE = Color.rgb(230, 236, 245)
    private val ON_SURFACE_VARIANT = Color.rgb(154, 167, 188)
    private val PRIMARY = Color.rgb(138, 180, 248)
    private val SECONDARY = Color.rgb(129, 201, 149)
    private val TERTIARY = Color.rgb(197, 138, 249)
    private val ERROR = Color.rgb(242, 139, 130)
    private val RIPPLE = Color.argb(46, 255, 255, 255)

    fun show(activity: DisplayActivity) {
        if (activity.isFinishing || activity.isDestroyed) return
        val d = activity.resources.displayMetrics.density
        val desktopPrefs = activity.getSharedPreferences("desktop", Context.MODE_PRIVATE)
        val flutterPrefs = activity.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isPhosh = desktopPrefs.getBoolean("phosh", false)
        val isTrackpad = flutterPrefs.getString("flutter.touchMode", "direct") == "trackpad"
        val mouseHelper = flutterPrefs.getBoolean("flutter.mouseHelper", false)

        val dialog = Dialog(activity)
        dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)
        dialog.window?.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))

        val card = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            val hPad = (16 * d).toInt()
            val vPad = (18 * d).toInt()
            setPadding(hPad, vPad, hPad, (14 * d).toInt())
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 28 * d
                setColor(SURFACE_HIGH)
                setStroke((1 * d).toInt(), Color.argb(44, 255, 255, 255))
            }
            elevation = 8 * d
            alpha = 0f
            scaleX = 0.94f
            scaleY = 0.94f
        }

        // Header
        val header = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding((6 * d).toInt(), 0, (6 * d).toInt(), (12 * d).toInt())
        }
        header.addView(iconBadge(activity, d, R.drawable.ic_desktop_tools_m3, PRIMARY, sizeDp = 32, iconDp = 16))
        header.addView(TextView(activity).apply {
            text = "Desktop tools"
            textSize = 16f
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setTextColor(ON_SURFACE)
            setPadding((10 * d).toInt(), 0, 0, 0)
        })
        card.addView(header)

        // M3 tonal quick-key pills
        val keyRow = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val keys = listOf(
            "Esc" to intArrayOf(KeyEvent.KEYCODE_ESCAPE),
            "Super" to intArrayOf(KeyEvent.KEYCODE_META_LEFT),
            "Alt+Tab" to intArrayOf(KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_TAB),
            "Ctrl+C" to intArrayOf(KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_C),
        )
        keys.forEachIndexed { idx, (label, chord) ->
            keyRow.addView(
                quickKeyButton(activity, d, label) {
                    dialog.dismiss()
                    sendChord(activity, chord)
                },
                LinearLayout.LayoutParams(0, (38 * d).toInt(), 1f).apply {
                    if (idx > 0) marginStart = (6 * d).toInt()
                },
            )
        }
        card.addView(
            keyRow,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply {
                bottomMargin = (10 * d).toInt()
            },
        )

        card.addView(
            actionRow(
                context = activity,
                d = d,
                iconRes = R.drawable.ic_keyboard_m3,
                accent = PRIMARY,
                title = "Keyboard",
                subtitle = "Toggle on-screen keyboard",
            ) {
                dialog.dismiss()
                activity.toggleKeyboardVisibility()
            },
        )

        val currentMode = if (isTrackpad) "Trackpad" else "Direct"
        val nextMode = if (isTrackpad) "Direct Touch" else "Trackpad"
        card.addView(
            actionRow(
                context = activity,
                d = d,
                iconRes = R.drawable.ic_touch_m3,
                accent = SECONDARY,
                title = "Input mode",
                subtitle = "Switch to $nextMode",
                badgeText = currentMode,
                badgeColor = SECONDARY,
            ) {
                val newTrackpad = !isTrackpad
                val code = if (newTrackpad) "trackpad" else "direct"
                flutterPrefs.edit().putString("flutter.touchMode", code).apply()
                desktopPrefs.edit().putBoolean("phoshDirect", isPhosh && !newTrackpad).apply()
                val directPhosh = isPhosh && !newTrackpad
                val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
                    setPackage(activity.packageName)
                    addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
                    putExtra("touchMode", if (newTrackpad) "1" else "3")
                    if (directPhosh) putExtra("showStylusClickOverride", "false")
                    putExtra("showMouseHelper", (mouseHelper && !directPhosh).toString())
                }
                activity.sendBroadcast(intent)
                dialog.dismiss()
            },
        )

        if (isTrackpad) {
            card.addView(
                actionRow(
                    context = activity,
                    d = d,
                    iconRes = R.drawable.ic_mouse_m3,
                    accent = TERTIARY,
                    title = "Mouse helper",
                    subtitle = "On-screen left & right click buttons",
                    badgeText = if (mouseHelper) "On" else "Off",
                    badgeColor = if (mouseHelper) SECONDARY else ON_SURFACE_VARIANT,
                ) {
                    val next = !mouseHelper
                    flutterPrefs.edit().putBoolean("flutter.mouseHelper", next).apply()
                    val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
                        setPackage(activity.packageName)
                        addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
                        putExtra("showMouseHelper", next.toString())
                    }
                    activity.sendBroadcast(intent)
                    dialog.dismiss()
                },
            )
        }

        if (isPhosh) {
            card.addView(
                actionRow(
                    context = activity,
                    d = d,
                    iconRes = R.drawable.ic_tune_m3,
                    accent = TERTIARY,
                    title = "Phosh controls",
                    subtitle = "Brightness & Android media volume",
                ) {
                    dialog.dismiss()
                    PhoshControls.show(activity)
                },
            )
        }

        card.addView(divider(activity, d))

        card.addView(
            actionRow(
                context = activity,
                d = d,
                iconRes = R.drawable.ic_home_m3,
                accent = PRIMARY,
                title = "Back to Linux Mobile",
                subtitle = "Keep desktop running in background",
            ) {
                dialog.dismiss()
                val intent = Intent(activity, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                activity.startActivity(intent)
            },
        )

        card.addView(
            actionRow(
                context = activity,
                d = d,
                iconRes = R.drawable.ic_power_m3,
                accent = ERROR,
                title = "Stop desktop",
                subtitle = "Close X11 and stop Linux processes",
                titleColor = ERROR,
            ) {
                dialog.dismiss()
                LinuxEngine.getInstance(activity.applicationContext).stopSession()
            },
        )

        dialog.setContentView(card)
        dialog.window?.setLayout((320 * d).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT)
        dialog.show()
        card.animate()
            .alpha(1f)
            .scaleX(1f)
            .scaleY(1f)
            .setDuration(180L)
            .setInterpolator(DecelerateInterpolator())
            .start()
    }

    private fun rippleSurface(fillColor: Int, radiusPx: Float, strokeColor: Int = Color.TRANSPARENT, strokePx: Int = 0): RippleDrawable {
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

    private fun iconBadge(
        context: Context,
        d: Float,
        iconRes: Int,
        tint: Int,
        sizeDp: Int = 36,
        iconDp: Int = 18,
    ): FrameLayout {
        val size = (sizeDp * d).toInt()
        val iconSize = (iconDp * d).toInt()
        return FrameLayout(context).apply {
            layoutParams = LinearLayout.LayoutParams(size, size)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 11 * d
                setColor(withAlpha(tint, 38))
            }
            addView(
                ImageView(context).apply {
                    setImageResource(iconRes)
                    imageTintList = ColorStateList.valueOf(tint)
                    scaleType = ImageView.ScaleType.FIT_CENTER
                },
                FrameLayout.LayoutParams(iconSize, iconSize, Gravity.CENTER),
            )
        }
    }

    private fun quickKeyButton(
        context: Context,
        d: Float,
        label: String,
        onClick: () -> Unit,
    ): TextView = TextView(context).apply {
        text = label
        textSize = 12f
        typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
        setTextColor(ON_SURFACE)
        gravity = Gravity.CENTER
        isClickable = true
        isFocusable = true
        background = rippleSurface(
            fillColor = SURFACE_HIGHEST,
            radiusPx = 12 * d,
            strokeColor = Color.argb(38, 255, 255, 255),
            strokePx = (1 * d).toInt(),
        )
        setOnClickListener { onClick() }
    }

    private fun actionRow(
        context: Context,
        d: Float,
        iconRes: Int,
        accent: Int,
        title: String,
        subtitle: String,
        titleColor: Int = ON_SURFACE,
        badgeText: String? = null,
        badgeColor: Int = PRIMARY,
        onClick: () -> Unit,
    ): LinearLayout = LinearLayout(context).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = (52 * d).toInt()
        val hPad = (8 * d).toInt()
        val vPad = (8 * d).toInt()
        setPadding(hPad, vPad, hPad, vPad)
        isClickable = true
        isFocusable = true
        background = rippleSurface(Color.TRANSPARENT, 16 * d)

        addView(iconBadge(context, d, iconRes, accent))

        val textCol = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding((12 * d).toInt(), 0, (8 * d).toInt(), 0)
        }
        textCol.addView(TextView(context).apply {
            text = title
            textSize = 14f
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(titleColor)
        })
        textCol.addView(TextView(context).apply {
            text = subtitle
            textSize = 11.5f
            setTextColor(ON_SURFACE_VARIANT)
        })
        addView(textCol, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))

        if (badgeText != null) {
            addView(TextView(context).apply {
                text = badgeText
                textSize = 11f
                typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                setTextColor(badgeColor)
                setPadding((10 * d).toInt(), (4 * d).toInt(), (10 * d).toInt(), (4 * d).toInt())
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 999f
                    setColor(withAlpha(badgeColor, 36))
                }
            })
        }

        setOnClickListener { onClick() }
    }

    private fun divider(context: Context, d: Float): View = View(context).apply {
        setBackgroundColor(Color.argb(34, 255, 255, 255))
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            (1 * d).toInt().coerceAtLeast(1),
        ).apply {
            topMargin = (6 * d).toInt()
            bottomMargin = (6 * d).toInt()
        }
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
