package dev.linuxmobile.app

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Minimal UEFI BGRT-style boot splash shown until the Linux desktop paints its first frame. */
internal class BootSplashView(
    context: Context,
    distroId: String,
    deCode: String,
) : FrameLayout(context) {

    private val spinner: BrandSpinnerView

    init {
        val d = context.resources.displayMetrics.density
        val brand = brandColorFor(distroId)
        val title = distroLabelFor(distroId)
        val subtitle = deLabelFor(deCode)

        setBackgroundColor(Color.rgb(11, 14, 20))
        isClickable = true
        isFocusable = false

        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val emblemSize = (92 * d).toInt()
        val emblemPad = (18 * d).toInt()
        val emblemHolder = FrameLayout(context).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 26 * d
                setColor(withAlpha(brand, 38))
                setStroke((1.5f * d).toInt(), withAlpha(brand, 110))
            }
            setPadding(emblemPad, emblemPad, emblemPad, emblemPad)
            addView(
                DistroEmblemView(context, distroId, brand),
                LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
            )
        }
        container.addView(emblemHolder, LinearLayout.LayoutParams(emblemSize, emblemSize))

        container.addView(TextView(context).apply {
            text = title
            textSize = 20f
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setTextColor(Color.rgb(235, 240, 248))
            gravity = Gravity.CENTER
            setPadding(0, (18 * d).toInt(), 0, (2 * d).toInt())
        })

        container.addView(TextView(context).apply {
            text = subtitle
            textSize = 13f
            setTextColor(Color.rgb(148, 160, 180))
            gravity = Gravity.CENTER
        })

        spinner = BrandSpinnerView(context, brand)
        val spinnerSize = (30 * d).toInt()
        container.addView(
            spinner,
            LinearLayout.LayoutParams(spinnerSize, spinnerSize).apply {
                topMargin = (28 * d).toInt()
            },
        )

        addView(
            container,
            LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ),
        )
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        spinner.start()
    }

    override fun onDetachedFromWindow() {
        spinner.stop()
        super.onDetachedFromWindow()
    }

    companion object {
        private fun withAlpha(color: Int, alpha: Int): Int =
            Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color))

        private fun brandColorFor(id: String): Int = when {
            id.startsWith("debian") -> Color.rgb(0xD7, 0x0A, 0x53)
            id.startsWith("kali") -> Color.rgb(0xE5, 0x39, 0x35)
            id.startsWith("fedora") -> Color.rgb(0x51, 0xA2, 0xDA)
            else -> Color.rgb(0x17, 0x93, 0xD1)
        }

        private fun distroLabelFor(id: String): String = when {
            id.startsWith("debian") -> "Debian"
            id.startsWith("kali") -> "Kali Linux"
            id.startsWith("fedora") -> "Fedora"
            else -> "Arch Linux"
        }

        private fun deLabelFor(de: String): String = when (de) {
            "openbox" -> "Openbox"
            "xfce4" -> "XFCE4"
            "lxqt" -> "LXQt"
            "plasma-mobile" -> "KDE Plasma"
            "phosh" -> "Phosh"
            else -> "Desktop"
        }
    }
}

private class BrandSpinnerView(
    context: Context,
    private val brand: Int,
) : View(context) {

    private var angle = 0f
    private var animator: ValueAnimator? = null
    private val rect = RectF()
    private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = Color.argb(45, 255, 255, 255)
    }
    private val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        color = brand
    }

    fun start() {
        if (animator != null) return
        animator = ValueAnimator.ofFloat(0f, 360f).apply {
            duration = 950L
            repeatCount = ValueAnimator.INFINITE
            interpolator = LinearInterpolator()
            addUpdateListener {
                angle = it.animatedValue as Float
                invalidate()
            }
            start()
        }
    }

    fun stop() {
        animator?.cancel()
        animator = null
    }

    override fun onDraw(canvas: Canvas) {
        val stroke = width * 0.1f
        val pad = stroke / 2f + 1f
        trackPaint.strokeWidth = stroke
        arcPaint.strokeWidth = stroke
        rect.set(pad, pad, width - pad, height - pad)
        canvas.drawOval(rect, trackPaint)
        canvas.drawArc(rect, angle - 90f, 92f, false, arcPaint)
    }
}

private class DistroEmblemView(
    context: Context,
    private val distroId: String,
    private val brand: Int,
) : View(context) {

    private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = brand
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = brand
        style = Paint.Style.FILL
    }
    private val path = Path()

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        if (w <= 0f || h <= 0f) return
        path.reset()
        when {
            distroId.startsWith("debian") -> drawDebian(canvas, w, h)
            distroId.startsWith("kali") -> drawKali(canvas, w, h)
            distroId.startsWith("fedora") -> drawFedora(canvas, w, h)
            else -> drawArch(canvas, w, h)
        }
    }

    private fun drawDebian(canvas: Canvas, w: Float, h: Float) {
        val cx = w * 0.50f
        val cy = h * 0.44f
        val steps = 64
        for (i in 0..steps) {
            val t = i.toFloat() / steps
            val angle = (0.72f * PI.toFloat()) + t * (2.55f * PI.toFloat())
            val radius = (w * 0.44f) * (1f - t * 0.70f)
            val x = cx + cos(angle) * radius * 0.96f
            val y = cy + sin(angle) * radius * 1.02f +
                if (t < 0.22f) (0.22f - t) * h * 0.48f else 0f
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        strokePaint.strokeWidth = w * 0.135f
        canvas.drawPath(path, strokePaint)
        canvas.drawCircle(cx - w * 0.02f, cy + h * 0.03f, w * 0.075f, fillPaint)
    }

    private fun drawKali(canvas: Canvas, w: Float, h: Float) {
        strokePaint.strokeWidth = w * 0.085f
        path.moveTo(w * 0.88f, h * 0.90f)
        path.cubicTo(w * 0.84f, h * 0.72f, w * 0.64f, h * 0.64f, w * 0.50f, h * 0.58f)
        path.moveTo(w * 0.82f, h * 0.80f)
        path.cubicTo(w * 0.68f, h * 0.68f, w * 0.42f, h * 0.64f, w * 0.36f, h * 0.44f)
        path.moveTo(w * 0.36f, h * 0.44f)
        path.cubicTo(w * 0.38f, h * 0.24f, w * 0.56f, h * 0.22f, w * 0.68f, h * 0.34f)
        path.lineTo(w * 0.82f, h * 0.43f)
        path.lineTo(w * 0.74f, h * 0.48f)
        path.lineTo(w * 0.60f, h * 0.42f)
        path.moveTo(w * 0.44f, h * 0.28f)
        path.cubicTo(w * 0.32f, h * 0.16f, w * 0.16f, h * 0.12f, w * 0.06f, h * 0.14f)
        path.moveTo(w * 0.40f, h * 0.35f)
        path.cubicTo(w * 0.28f, h * 0.24f, w * 0.14f, h * 0.22f, w * 0.08f, h * 0.26f)
        path.moveTo(w * 0.37f, h * 0.42f)
        path.cubicTo(w * 0.26f, h * 0.34f, w * 0.16f, h * 0.33f, w * 0.12f, h * 0.37f)
        canvas.drawPath(path, strokePaint)
    }

    private fun drawFedora(canvas: Canvas, w: Float, h: Float) {
        val r = w * 0.45f
        val rect = RectF(w * 0.05f, h * 0.05f, w * 0.95f, h * 0.95f)
        canvas.drawRoundRect(rect, r, r, fillPaint)
        val cut = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = w * 0.115f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        canvas.drawCircle(w * 0.40f, h * 0.64f, w * 0.145f, cut)
        path.moveTo(w * 0.545f, h * 0.64f)
        path.lineTo(w * 0.545f, h * 0.36f)
        path.arcTo(
            RectF(w * 0.545f, h * 0.21f, w * 0.80f, h * 0.47f),
            180f,
            165f,
            false,
        )
        canvas.drawPath(path, cut)
        canvas.drawLine(w * 0.40f, h * 0.495f, w * 0.66f, h * 0.495f, cut)
    }

    private fun drawArch(canvas: Canvas, w: Float, h: Float) {
        path.moveTo(w * 0.50f, 0f)
        path.cubicTo(w * 0.45f, h * 0.14f, w * 0.40f, h * 0.25f, w * 0.34f, h * 0.37f)
        path.cubicTo(w * 0.38f, h * 0.41f, w * 0.43f, h * 0.45f, w * 0.50f, h * 0.49f)
        path.cubicTo(w * 0.42f, h * 0.46f, w * 0.36f, h * 0.43f, w * 0.31f, h * 0.41f)
        path.cubicTo(w * 0.21f, h * 0.61f, w * 0.11f, h * 0.80f, 0f, h)
        path.cubicTo(w * 0.15f, h * 0.91f, w * 0.27f, h * 0.85f, w * 0.37f, h * 0.83f)
        path.cubicTo(w * 0.37f, h * 0.79f, w * 0.36f, h * 0.75f, w * 0.37f, h * 0.70f)
        path.cubicTo(w * 0.38f, h * 0.60f, w * 0.44f, h * 0.55f, w * 0.50f, h * 0.55f)
        path.cubicTo(w * 0.56f, h * 0.55f, w * 0.62f, h * 0.60f, w * 0.63f, h * 0.70f)
        path.cubicTo(w * 0.64f, h * 0.75f, w * 0.63f, h * 0.79f, w * 0.63f, h * 0.83f)
        path.cubicTo(w * 0.73f, h * 0.85f, w * 0.85f, h * 0.91f, w, h)
        path.cubicTo(w * 0.89f, h * 0.80f, w * 0.79f, h * 0.61f, w * 0.69f, h * 0.41f)
        path.cubicTo(w * 0.64f, h * 0.43f, w * 0.58f, h * 0.46f, w * 0.50f, h * 0.49f)
        path.cubicTo(w * 0.57f, h * 0.45f, w * 0.62f, h * 0.41f, w * 0.66f, h * 0.37f)
        path.cubicTo(w * 0.60f, h * 0.25f, w * 0.55f, h * 0.14f, w * 0.50f, 0f)
        path.close()
        canvas.drawPath(path, fillPaint)
    }
}
