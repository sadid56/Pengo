package dev.pengo.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import dev.pengo.app.engine.LinuxEngine
import dev.pengo.app.engine.LogBus
import dev.pengo.app.service.LinuxSessionService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var engine: LinuxEngine
    private val accountWorker = java.util.concurrent.Executors.newSingleThreadExecutor()


    private fun background(result: MethodChannel.Result, operation: () -> Any?) {
        accountWorker.execute {
            val outcome = runCatching(operation)
            mainHandler.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("DESKTOP_ERROR", it.message, null) },
                )
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var askedNotifications = false

    private fun ensureNotificationPermission() {
        if (askedNotifications || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        askedNotifications = true
        runCatching {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureEdgeToEdgeWindow()
    }

    @Suppress("DEPRECATION")
    private fun configureEdgeToEdgeWindow() {
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        } else {
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                )
        }
    }

    override fun onDestroy() {
        accountWorker.shutdown()
        if (isFinishing) {
            runCatching { LinuxEngine.getInstance(applicationContext).shutdown() }
            stopService(Intent(this, LinuxSessionService::class.java))
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = LinuxEngine.getInstance(applicationContext)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.pengo.app/logs",
        ).setStreamHandler(LogBus)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.pengo.app/engine",
        ).setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "startNativeWorkspace" -> {
                    check(Build.VERSION.SDK_INT >= 29) { "Native Wayland requires Android 10." }
                    startActivity(Intent(this, dev.pengo.app.nativeui.NativeDesktopActivity::class.java))
                    result.success(null)
                }
                "getRuntimeSnapshot" -> {
                    val distroId = call.argument<String>("distroId") ?: "debian-openbox"
                    background(result) { engine.snapshot(distroId) }
                }
                "getSystemStats" -> {
                    engine.getSystemStatsAsync { stats ->
                        mainHandler.post {
                            runCatching { result.success(stats) }
                        }
                    }
                }
                "uninstallApp" -> {
                    engine.uninstallApp()
                    result.success(null)
                }
                "installDistro" -> {
                    ensureNotificationPermission()
                    val distroId = call.argument<String>("distroId")!!
                    val rootfsUrl = call.argument<String>("rootfsUrl")!!
                    engine.installDistro(distroId, rootfsUrl) { outcome ->
                        mainHandler.post {
                            runCatching {
                                outcome.fold(
                                    onSuccess = { result.success(null) },
                                    onFailure = { result.error("INSTALL_ERROR", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "startSession" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.startSessionAsync(distroId, config) { outcome ->
                        mainHandler.post {
                            runCatching {
                                outcome.fold(
                                    onSuccess = { result.success(null) },
                                    onFailure = { result.error("SESSION_ERROR", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "stopSession" -> {
                    engine.stopSession(call.argument<String>("distroId")!!) { outcome ->
                        mainHandler.post {
                            outcome.fold(
                                onSuccess = { result.success(null) },
                                onFailure = { result.error("SESSION_ERROR", it.message, null) },
                            )
                        }
                    }
                }
                "cancelInstall" -> {
                    val distroId = call.argument<String>("distroId")!!
                    engine.cancelInstall(distroId)
                    result.success(null)
                }
                "launchApp" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val appName = call.argument<String>("appName")!!
                    val command = call.argument<String>("command")!!
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.launchAppAsync(distroId, appName, command, config) { outcome ->
                        mainHandler.post {
                            outcome.fold(
                                onSuccess = { result.success(null) },
                                onFailure = { result.error("LAUNCH_ERROR", it.message, null) },
                            )
                        }
                    }
                }
                "openX11Display" -> {
                    engine.openX11Display()
                    result.success(null)
                }
                "openBatterySettings" -> {
                    engine.openBatterySettings()
                    result.success(null)
                }
                "applyPointerPrefs" -> {
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.applyPointerPrefs(config)
                    result.success(null)
                }
                "terminalConfig" -> {
                    engine.terminalConfig(call.argument<String>("distroId")!!,
                        call.argument<Boolean>("root") == true) { outcome ->
                        mainHandler.post {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = { result.error("TERMINAL_ERROR", it.message, null) },
                            )
                        }
                    }
                }
                "runShellCommand" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val command = call.argument<String>("command")!!
                    val asRoot = call.argument<Boolean>("asRoot") == true
                    engine.runShellCommand(distroId, command, asRoot)
                    result.success(null)
                }
                "cancelShellCommand" -> {
                    val distroId = call.argument<String>("distroId")!!
                    engine.cancelShellCommand(distroId)
                    result.success(null)
                }
                "setSudoPassword" -> {
                    val password = call.argument<String>("password")
                    val currentPassword = call.argument<String>("currentPassword")
                    val id = requireNotNull(call.argument<String>("distroId"))
                    background(result) {
                        engine.setSudoPassword(id, password, currentPassword)
                        null
                    }
                }
                "setLinuxAccount" -> {
                    val username = call.argument<String>("username") ?: "mobile"
                    val password = call.argument<String>("password")
                    val id = requireNotNull(call.argument<String>("distroId"))
                    background(result) {
                        engine.setLinuxAccount(id, username, password)
                        null
                    }
                }
                "searchPackages" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val query = call.argument<String>("query")!!
                    engine.searchPackagesAsync(distroId, query) { outcome ->
                        mainHandler.post {
                            runCatching {
                                outcome.fold(
                                    onSuccess = { result.success(it) },
                                    onFailure = { result.error("SEARCH_ERROR", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "removeDistro" -> {
                    val distroId = call.argument<String>("distroId")!!
                    engine.removeDistro(distroId) { outcome ->
                        mainHandler.post {
                            outcome.fold(
                                onSuccess = { result.success(null) },
                                onFailure = { result.error("SESSION_ERROR", it.message, null) },
                            )
                        }
                    }
                }
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            result.error("ENGINE_ERROR", t.message, null)
        }
    }
}
