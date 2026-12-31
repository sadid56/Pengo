package dev.linuxmobile.app.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import dev.linuxmobile.app.MainActivity
import dev.linuxmobile.app.engine.LinuxEngine

class LinuxSessionService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                releaseWakeLock()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                val status = intent?.getStringExtra(EXTRA_STATUS)
                    ?: "Linux workspace running"
                ensureChannel(this)
                val notification = buildNotification(this, status)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE or
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                    )
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }
                acquireWakeLock()
            }
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        runCatching {
            LinuxEngine.getInstance(applicationContext).shutdown()
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld != true) {
            val powerManager = getSystemService(PowerManager::class.java)
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "Pengo:background",
            ).apply {
                setReferenceCounted(false)
                acquire(60 * 60 * 1000L)
            }
        }
        if (wifiLock?.isHeld != true) {
            runCatching {
                val wifiManager = applicationContext.getSystemService(WifiManager::class.java)
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    @Suppress("DEPRECATION")
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                wifiLock = wifiManager?.createWifiLock(mode, "Pengo:wifi")?.apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
        }
    }

    private fun releaseWakeLock() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        wifiLock?.let { if (it.isHeld) it.release() }
        wifiLock = null
    }

    companion object {
        const val ACTION_START = "dev.linuxmobile.app.START"
        const val ACTION_STOP = "dev.linuxmobile.app.STOP"
        const val EXTRA_STATUS = "status"
        private const val CHANNEL_ID = "linux_mobile_session"
        private const val ALERTS_CHANNEL_ID = "pengo_desktop_alerts"
        private const val NOTIFICATION_ID = 4096
        @Volatile
        private var lastNotifyMs: Long = 0L

        fun updateStatus(context: Context, status: String, progress: Double? = null) {
            val now = SystemClock.elapsedRealtime()
            val isTerminal = progress == null || progress <= 0.0 || progress >= 1.0
            if (!isTerminal && now - lastNotifyMs < 1000L) return
            lastNotifyMs = now
            val manager = context.getSystemService(NotificationManager::class.java)
            ensureChannel(context)
            manager.notify(NOTIFICATION_ID, buildNotification(context, status, progress))
        }

        fun notifyDesktopReady(context: Context, title: String, body: String) {
            runCatching {
                val manager = context.getSystemService(NotificationManager::class.java)
                if (manager.getNotificationChannel(ALERTS_CHANNEL_ID) == null) {
                    val channel = NotificationChannel(
                        ALERTS_CHANNEL_ID,
                        "Desktop Ready Alerts",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    ).apply {
                        description = "Notifies when a Linux desktop finishes installing"
                    }
                    manager.createNotificationChannel(channel)
                }
                val openIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    title.hashCode(),
                    openIntent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
                val notification = Notification.Builder(context, ALERTS_CHANNEL_ID)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setContentIntent(pendingIntent)
                    .setAutoCancel(true)
                    .build()
                val id = 4100 + (title.hashCode() and 0xFF)
                manager.notify(id, notification)
            }
        }

        private fun ensureChannel(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Linux Workspace",
                NotificationManager.IMPORTANCE_LOW,
            )
            manager.createNotificationChannel(channel)
        }

        private fun buildNotification(
            context: Context,
            status: String,
            progress: Double? = null,
        ): Notification {
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                openIntent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val builder = Notification.Builder(context, CHANNEL_ID)
                .setContentTitle("Pengo")
                .setContentText(status)
                .setSmallIcon(android.R.drawable.ic_menu_manage)
                .setContentIntent(pendingIntent)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
            if (progress != null) {
                val percent = (progress.coerceIn(0.0, 1.0) * 100.0).toInt()
                builder.setProgress(100, percent, false)
            }
            return builder.build()
        }
    }
}
