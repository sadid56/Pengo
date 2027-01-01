package dev.pengo.app.nativeui

import android.content.Context
import android.os.SystemClock
import android.text.InputType
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.SurfaceView
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import nu.shel.wldroid.compositor.CompositorSession

class WaylandView(context: Context) : SurfaceView(context) {
    var session: CompositorSession? = null
    private val input get() = session?.input
    private val keyboard = KeyCharacterMap.load(KeyCharacterMap.VIRTUAL_KEYBOARD)
    private val ime = context.getSystemService(InputMethodManager::class.java)

    init {
        isFocusable = true
        isFocusableInTouchMode = true
        isClickable = true
    }

    override fun onCheckIsTextEditor() = true

    fun showKeyboard() {
        requestFocus()
        if (ime.showSoftInput(this, 0)) {
            input?.notifyImeShown()
        }
    }

    fun hideKeyboard() {
        ime.hideSoftInputFromWindow(windowToken, 0)
        input?.notifyImeHidden()
    }

    fun tapKey(key: Int, ctrl: Boolean = false) {
        val t = SystemClock.uptimeMillis()
        if (ctrl) input?.sendKeyEvent(KeyEvent.KEYCODE_CTRL_LEFT, 0, t)
        input?.sendKeyEvent(key, 0, t)
        input?.sendKeyEvent(key, 1, t)
        if (ctrl) input?.sendKeyEvent(KeyEvent.KEYCODE_CTRL_LEFT, 1, t)
    }

    private fun text(value: CharSequence): Boolean {
        val target = input ?: return false
        if (target.hasActiveTextInput()) {
            target.commitText(value.toString())
            return true
        }
        val events = keyboard.getEvents(value.toString().toCharArray()) ?: return false
        for (event in events) target.sendKeyEvent(event.keyCode, event.action, event.eventTime)
        return true
    }

    override fun onCreateInputConnection(info: EditorInfo): InputConnection {
        info.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or
            InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        info.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or
            EditorInfo.IME_ACTION_NONE
        return object : BaseInputConnection(this, false) {
            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean =
                text != null && this@WaylandView.text(text)

            override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
                repeat(beforeLength.coerceIn(0, 128)) { tapKey(KeyEvent.KEYCODE_DEL) }
                repeat(afterLength.coerceIn(0, 128)) { tapKey(KeyEvent.KEYCODE_FORWARD_DEL) }
                return true
            }

            override fun performEditorAction(actionCode: Int): Boolean {
                tapKey(KeyEvent.KEYCODE_ENTER)
                return true
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.isSystem || event.keyCode == KeyEvent.KEYCODE_BACK || input == null) {
            return super.dispatchKeyEvent(event)
        }
        if (event.action == KeyEvent.ACTION_MULTIPLE) return event.characters?.let(::text) ?: false
        input?.sendKeyEvent(event.keyCode, event.action, event.eventTime)
        return true
    }

    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        val target = input ?: return super.onGenericMotionEvent(event)
        return when (event.actionMasked) {
            MotionEvent.ACTION_HOVER_MOVE -> {
                target.sendPointerMotion(event.x, event.y, event.eventTime)
                true
            }
            MotionEvent.ACTION_SCROLL -> {
                val dx = -event.getAxisValue(MotionEvent.AXIS_HSCROLL) * 16f
                val dy = -event.getAxisValue(MotionEvent.AXIS_VSCROLL) * 16f
                target.sendPointerScroll(dx, dy, event.eventTime)
                true
            }
            else -> super.onGenericMotionEvent(event)
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val target = input ?: return false
        val action = event.actionMasked
        if (action == MotionEvent.ACTION_DOWN) {
            requestFocus()
            requestUnbufferedDispatch(event)
        }
        // Route hardware mouse events through the Wayland pointer interface.
        if (event.getToolType(0) == MotionEvent.TOOL_TYPE_MOUSE) {
            target.sendPointerMotion(event.x, event.y, event.eventTime)
            when (action) {
                MotionEvent.ACTION_DOWN ->
                    target.sendPointerButton(mapMouseButton(event.actionButton), 1, event.eventTime)
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL ->
                    target.sendPointerButton(mapMouseButton(event.actionButton), 0, event.eventTime)
            }
            return true
        }
        val indices = if (action == MotionEvent.ACTION_MOVE || action == MotionEvent.ACTION_CANCEL)
            0 until event.pointerCount else event.actionIndex..event.actionIndex
        val type = when (action) {
            MotionEvent.ACTION_POINTER_DOWN -> MotionEvent.ACTION_DOWN
            MotionEvent.ACTION_POINTER_UP -> MotionEvent.ACTION_UP
            else -> action
        }
        for (i in indices) {
            target.sendTouchEvent(event.getPointerId(i), type, event.getX(i), event.getY(i), event.eventTime)
        }
        if (action == MotionEvent.ACTION_UP) performClick()
        return true
    }

    private fun mapMouseButton(androidButton: Int): Int = when (androidButton) {
        MotionEvent.BUTTON_SECONDARY -> 0x111 // BTN_RIGHT
        MotionEvent.BUTTON_TERTIARY -> 0x112  // BTN_MIDDLE
        else -> 0x110                         // BTN_LEFT
    }

    override fun performClick(): Boolean {
        super.performClick()
        showKeyboard()
        return true
    }
}
