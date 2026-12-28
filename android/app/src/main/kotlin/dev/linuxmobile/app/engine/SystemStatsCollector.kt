package dev.linuxmobile.app.engine

import android.app.usage.StorageStatsManager
import android.content.Context
import android.os.Process
import android.os.StatFs
import android.os.SystemClock
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Future
import java.util.concurrent.TimeUnit

class SystemStatsCollector(private val context: Context, private val executor: ExecutorService) {
    private var previousCpu: CpuSample? = null
    private data class CpuSample(val source: String, val total: Long, val busy: Long)
    private val possibleCores by lazy {
        runCatching {
            File("/sys/devices/system/cpu/possible").readText().trim().split(",").sumOf {
                val range = it.split("-")
                range.last().toInt() - range.first().toInt() + 1
            }
        }.getOrNull()?.takeIf { it > 0 }
    }
    private companion object {
        val WHITESPACE = Regex("\\s+")
        const val MB = 1024.0 * 1024
    }

    // Storage queries may take seconds on flash. Never wait for them in the
    // live sample, and retain the previous reading while refreshing.
    private class Measurement {
        var value: Double? = null
        var pending: Future<Double?>? = null
        var updated = 0L
    }
    private var appSpace = Measurement()
    private val containers = mutableMapOf<String, Measurement>()

    @Synchronized
    fun invalidateStorage() {
        appSpace = Measurement()
        containers.values.forEach { it.pending?.cancel(true) }
        containers.clear()
    }

    private fun sampleSpace(sample: Measurement, ttl: Long, read: () -> Double?) {
        val now = SystemClock.elapsedRealtime()
        val job = sample.pending
        if (job != null) {
            if (!job.isDone) return
            sample.value = runCatching { job.get() }.getOrNull()
            sample.pending = null
            sample.updated = now
        }
        if (sample.updated == 0L || now - sample.updated >= ttl) {
            sample.pending = executor.submit<Double?> { runCatching { read() }.getOrNull() }
        }
    }

    private fun appStorageMb(): Double {
        val manager = context.getSystemService(StorageStatsManager::class.java)
        val stats = manager.queryStatsForUid(context.applicationInfo.storageUuid, Process.myUid())
        // Android includes cache in dataBytes.
        return (stats.appBytes + stats.dataBytes) / MB
    }

    private fun containerStorageMb(root: File): Double? {
        // Count allocated blocks in this rootfs only. du does not follow symlinks.
        val process = ProcessBuilder("/system/bin/du", "-sk", root.absolutePath)
            .redirectError(ProcessBuilder.Redirect.to(File("/dev/null"))).start()
        return try {
            if (!process.waitFor(60, TimeUnit.SECONDS) || process.exitValue() != 0) return null
            val line = process.inputStream.bufferedReader().use { it.readLine() } ?: return null
            line.trim().split(WHITESPACE, limit = 2).first().toDoubleOrNull()?.div(1024)
        } finally {
            if (process.isAlive) process.destroyForcibly()
        }
    }

    @Synchronized
    fun collect(runningId: String?, ram: Double?): Map<String, Any?> {
        val distros = File(context.filesDir, "distros")
        val installed = distros.listFiles().orEmpty()
            .filter { File(it, ".installed").isFile }.map { it.name }.sorted()
        sampleSpace(appSpace, 30_000, ::appStorageMb)
        val root = runningId?.let { File(distros, it) }
        val space = if (root != null) {
            containers.getOrPut(root.name) { Measurement() }.also { sample ->
                sampleSpace(sample, 120_000) { containerStorageMb(root) }
            }
        } else null
        val cores = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
        val mem = readMemInfo()
        val cpu = readCpuSample(cores)
        val last = previousCpu
        val cpuPercent = if (last != null && last.source == cpu.source && cpu.total > last.total) {
            (100.0 * (cpu.busy - last.busy) / (cpu.total - last.total)).coerceIn(0.0, 100.0)
        } else null
        previousCpu = cpu
        val ramTotal = mem.first / 1024.0
        val ramUsed = (ramTotal - mem.second / 1024.0).coerceAtLeast(0.0)
        val storage = readStorage()
        return mapOf(
            "device" to mapOf(
                "cpuPercent" to cpuPercent,
                "cpuSource" to cpu.source,
                "ramUsedMb" to ramUsed,
                "ramTotalMb" to ramTotal,
                "ramPercent" to if (ramTotal > 0) ramUsed * 100 / ramTotal else 0.0,
                "cores" to cores,
                "storageFreeGb" to storage.first,
                "storageTotalGb" to storage.second,
            ),
            "linux" to mapOf(
                "running" to (root != null),
                "containerId" to runningId,
                "ramMb" to ram,
                "storageMb" to space?.value,
                "measuring" to (space?.pending != null),
            ),
            "storage" to mapOf(
                "installed" to installed,
                "appMb" to appSpace.value,
                "measuring" to (appSpace.pending != null),
            ),
        )
    }

    private fun readMemInfo(): Pair<Long, Long> {
        return try {
            var totalKb = 0L
            var availableKb = 0L
            var freeKb = 0L
            File("/proc/meminfo").forEachLine { line ->
                when {
                    line.startsWith("MemTotal:") -> {
                        totalKb = line.substringAfter("MemTotal:").trim()
                            .split(WHITESPACE).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                    line.startsWith("MemAvailable:") -> {
                        availableKb = line.substringAfter("MemAvailable:").trim()
                            .split(WHITESPACE).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                    line.startsWith("MemFree:") -> {
                        freeKb = line.substringAfter("MemFree:").trim()
                            .split(WHITESPACE).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                }
            }
            if (availableKb == 0L) availableKb = freeKb
            totalKb to availableKb
        } catch (_: Throwable) {
            0L to 0L
        }
    }

    private fun readCpuSample(cores: Int): CpuSample {
        runCatching {
            val fields = File("/proc/stat").bufferedReader().use { it.readLine() }.trim().split(WHITESPACE)
            val ticks = fields.drop(1).take(8).map { it.toLong() }
            val total = ticks.sum()
            if (fields.first() == "cpu" && total > 0) {
                return CpuSample("device", total, total - ticks[3] - ticks[4])
            }
        }
        // Android may restrict /proc/stat. Uptime reports cumulative idle across CPUs.
        runCatching {
            val idle = File("/proc/uptime").readText().trim().split(WHITESPACE)[1].toDouble()
            val total = SystemClock.uptimeMillis() * (possibleCores ?: cores)
            if (idle > 0) return CpuSample("estimate", total, total - (idle * 1000).toLong())
        }
        // Never present process time as system-wide usage.
        val total = SystemClock.uptimeMillis() * cores
        return CpuSample("app", total, Process.getElapsedCpuTime())
    }

    private fun readStorage(): Pair<Double, Double> {
        return try {
            val stats = StatFs(context.filesDir.path)
            val gb = 1024.0 * 1024.0 * 1024.0
            (stats.availableBytes / gb) to (stats.totalBytes / gb)
        } catch (_: Throwable) {
            0.0 to 0.0
        }
    }
}
