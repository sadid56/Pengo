package dev.linuxmobile.app

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import dev.linuxmobile.app.engine.LinuxEngine
import dev.linuxmobile.app.engine.LogBus
import dev.linuxmobile.app.service.LinuxSessionService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var engine: LinuxEngine
    private val mainHandler = Handler(Looper.getMainLooper())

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
            "dev.linuxmobile.app/logs",
        ).setStreamHandler(LogBus)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.linuxmobile.app/engine",
        ).setMethodCallHandler(::onMethodCall)
    }

    private var pendingInstall: Pair<java.io.File, MethodChannel.Result>? = null

    private fun downloadTermux(result: MethodChannel.Result) {
        kotlin.concurrent.thread(name = "termux-download") {
            val download = runCatching { TermuxDownload.fetch(applicationContext) }
            mainHandler.post {
                if (isFinishing || isDestroyed) return@post
                download.fold(
                    onSuccess = { apk ->
                        pendingInstall = apk to result
                        continueInstall()
                    },
                    onFailure = { result.error("DOWNLOAD", it.message, null) },
                )
            }
        }
    }

    override fun onPostResume() {
        super.onPostResume()
        if (pendingInstall != null) continueInstall()
    }

    private var waitingForSettings = false

    private fun continueInstall() {
        val (apk, result) = pendingInstall ?: return
        if (!hasWindowFocus() && !waitingForSettings && !isFinishing &&
            lifecycle.currentState != androidx.lifecycle.Lifecycle.State.RESUMED
        ) return
        try {
            if (!packageManager.canRequestPackageInstalls()) {
                if (waitingForSettings) {
                    result.success("Installation permission was not granted.")
                } else {
                    waitingForSettings = true
                    startActivity(Intent(
                        android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        android.net.Uri.parse("package:$packageName"),
                    ))
                    return
                }
            } else {
                val uri = androidx.core.content.FileProvider.getUriForFile(
                    this, "$packageName.termuxfiles", apk,
                )
                startActivity(Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                })
                result.success("After installation, open Termux once to initialize it, then retry Start.")
            }
        } catch (e: Exception) {
            result.error("INSTALL", e.message, null)
        }
        pendingInstall = null
        waitingForSettings = false
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "startNativeWorkspace" -> {
                    check(Build.VERSION.SDK_INT >= 29) { "Native Wayland requires Android 10." }
                    startActivity(Intent(this, dev.linuxmobile.app.nativeui.NativeDesktopActivity::class.java))
                    result.success(null)
                }
                "openTermux" -> {
                    val launch = packageManager.getLaunchIntentForPackage("com.termux")
                    if (launch != null) startActivity(launch)
                    result.success(launch != null)
                }
                "nativeSession" -> {
                    val mode = call.argument<String>("mode")
                    require(mode == "xfce" || mode == "weston")
                    val permission = "com.termux.permission.RUN_COMMAND"
                    val setup = getSharedPreferences("termux_setup", MODE_PRIVATE)
                    if (packageManager.getLaunchIntentForPackage("com.termux") == null) {
                        setup.edit().clear().apply()
                        if (call.argument<Boolean>("confirmDownload") == true) {
                            downloadTermux(result)
                        } else {
                            result.success("termux_missing")
                        }
                    } else if (!setup.getBoolean("confirmed", false) &&
                        call.argument<Boolean>("setupConfirmed") != true
                    ) {
                        result.success("termux_setup")
                    } else if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
                        setup.edit().putBoolean("confirmed", true).apply()
                        requestPermissions(arrayOf(permission), 1102)
                        result.success("Grant Termux command permission and tap Start again.")
                    } else {
                        setup.edit().putBoolean("confirmed", true).apply()
                        val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                        engine.applyPointerPrefs(config)
                        val script = assets.open("native_session.sh").bufferedReader().use { it.readText() }
                        val cmd = Intent("com.termux.RUN_COMMAND").apply {
                            setClassName("com.termux", "com.termux.app.RunCommandService")
                            putExtra("com.termux.RUN_COMMAND_PATH", "/data/data/com.termux/files/usr/bin/bash")
                            putExtra("com.termux.RUN_COMMAND_ARGUMENTS", arrayOf(
                                "-c", script, "linux-mobile", mode, applicationInfo.sourceDir,
                                applicationInfo.nativeLibraryDir + "/libXlorie.so",
                                if (config["gpuMode"] == "software") "software" else "auto",
                            ))
                            putExtra("com.termux.RUN_COMMAND_BACKGROUND", false)
                            putExtra("com.termux.RUN_COMMAND_SESSION_ACTION", "0")
                        }
                        checkNotNull(startService(cmd)) { "Termux command service unavailable" }
                        result.success("Request sent. Check Termux for progress or errors.")
                    }
                }
                "getRuntimeSnapshot" -> {
                    val distroId = call.argument<String>("distroId") ?: "debian-openbox"
                    result.success(engine.snapshot(distroId))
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
                "setSudoPassword" -> {
                    val password = call.argument<String>("password")
                    engine.setSudoPassword(password)
                    result.success(null)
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
