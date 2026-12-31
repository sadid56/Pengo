package dev.linuxmobile.app.engine

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object LogBus : EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    fun log(distroId: String?, message: String) {
        emit(mapOf("distroId" to (distroId ?: "system"), "type" to "log", "message" to message))
    }

    fun progress(distroId: String, stage: String, value: Double, message: String) {
        emit(
            mapOf(
                "type" to "progress", "distroId" to distroId,
                "stage" to stage,
                "value" to value,
                "message" to message,
            )
        )
    }

    fun installSize(distroId: String, download: Long, required: Long, free: Long) {
        emit(mapOf(
            "type" to "install_size", "distroId" to distroId,
            "download" to download, "required" to required, "free" to free,
        ))
    }

    fun removeProgress(distroId: String, deletedBytes: Long, totalBytes: Long) {
        emit(
            mapOf(
                "type" to "remove_progress",
                "distroId" to distroId,
                "deletedBytes" to deletedBytes,
                "totalBytes" to totalBytes,
            ),
        )
    }

    fun shellCommandState(distroId: String, running: Boolean) {
        emit(
            mapOf(
                "type" to "shell_command",
                "distroId" to distroId,
                "running" to running,
            ),
        )
    }

    fun stateChanged() {
        emit(mapOf("type" to "state"))
    }

    private fun emit(payload: Map<String, Any>) {
        mainHandler.post {
            sink?.success(payload)
        }
    }
}
