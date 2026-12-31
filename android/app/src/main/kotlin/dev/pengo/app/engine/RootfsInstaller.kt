package dev.pengo.app.engine

import android.content.Context
import dev.pengo.app.distros.DistroSpec
import android.net.ConnectivityManager
import android.os.StatFs
import dev.pengo.app.service.LinuxSessionService
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

class RootfsInstaller(
    private val context: Context,
    private val builder: ProotCommandBuilder,
    private val onProgress: ((String, Double, String) -> Unit)? = null,
) {

    @Volatile
    private var cancelled = false

    @Volatile
    private var activeProcess: Process? = null

    @Volatile
    private var activeConnection: HttpURLConnection? = null

    fun cancel() {
        cancelled = true
        activeProcess?.destroy()
        activeConnection?.disconnect()
    }

    private fun ensureNotCancelled() {
        if (cancelled) throw IllegalStateException("Installation cancelled")
    }

    fun distroDir(distroId: String): File {
        require(distroId.matches(Regex("[a-z0-9]+(-[a-z0-9]+)*")))
        return RootfsArchive.member(context.filesDir, "distros/$distroId")
    }

    fun markerFile(distroId: String): File = File(distroDir(distroId), ".installed")

    fun isInstalled(distroId: String): Boolean = markerFile(distroId).exists()

    fun isExtracted(distroId: String): Boolean {
        val dir = distroDir(distroId)
        return (isInstalled(distroId) || File(dir, ".extracted").exists()) &&
            File(dir, "usr").exists() &&
            File(dir, "etc").exists()
    }

    fun hasPartialInstall(distroId: String): Boolean {
        if (isInstalled(distroId)) return false
        val downloadsDir = RootfsArchive.member(context.filesDir, "downloads")
        val archiveGz = File(downloadsDir, "$distroId-rootfs.tar.gz")
        val archiveXz = File(downloadsDir, "$distroId-rootfs.tar.xz")
        val partGz = File(downloadsDir, "$distroId-rootfs.tar.gz.part")
        val partXz = File(downloadsDir, "$distroId-rootfs.tar.xz.part")
        val dir = distroDir(distroId)
        return archiveGz.exists() ||
            archiveXz.exists() ||
            partGz.exists() ||
            partXz.exists() ||
            (dir.exists() && dir.listFiles()?.isNotEmpty() == true)
    }

    private fun displayName(distroId: String): String =
        DistroSpec.fromId(distroId).displayName

    @Volatile private var installId = ""

    fun begin(distroId: String) {
        installId = distroId
        cancelled = false
    }

    fun install(distroId: String, rootfsUrl: String) {
        ensureNotCancelled()
        RootfsCatalog.validate(distroId)
        val label = displayName(distroId)
        if (isInstalled(distroId)) {
            LogBus.log(installId, "$label is already installed")
            LogBus.progress(installId, "ready", 1.0, "$label already installed")
            LogBus.stateChanged()
            return
        }
        val missing = builder.missingBinaries()
        if (missing.isNotEmpty()) {
            throw IllegalStateException("Missing ARM64 binaries: ${missing.joinToString(", ")}")
        }

        val targetDir = distroDir(distroId)
        val downloadsDir = RootfsArchive.member(context.filesDir, "downloads").apply { mkdirs() }
        val archiveFile = RootfsArchive.member(downloadsDir, "$distroId-rootfs.tar.gz")
        reportProgress("downloading", 0.01, "Checking rootfs manifest…")
        val image = RootfsCatalog.lookup(distroId, rootfsUrl,
            dev.pengo.app.BuildConfig.ROOTFS_PUBLIC_KEY,
            context.assets.open("rootfs-pins.json").bufferedReader().use { it.readText() })
        ensureNotCancelled()
        // An incomplete tree is disposable. Never reuse an unchecked extracted marker.
        RootfsArchive.delete(targetDir)
        check(targetDir.mkdirs())
        val cached = image.matches(archiveFile, ::ensureNotCancelled)
        val reserve = 300L * 1024 * 1024
        val estimated = if (image.installedBytes > 0) image.installedBytes else image.bytes * 3
        val part = RootfsArchive.member(downloadsDir, "${archiveFile.name}.part")
        val remaining = if (cached) 0L else image.bytes - part.length().coerceAtMost(image.bytes)
        val required = estimated + reserve + remaining
        val available = StatFs(targetDir.path).availableBytes
        LogBus.installSize(installId, remaining, required, available)
        check(available >= required) {
            "Not enough free space for $distroId. Allow ${required / 1048576} MB."
        }
        if (!cached) {
            if (archiveFile.exists()) archiveFile.delete()
            downloadArchive(rootfsUrl, archiveFile, label, image.bytes)
            reportProgress("downloading", DOWNLOAD_END, "Verifying $label download…")
            if (!image.matches(archiveFile, ::ensureNotCancelled)) {
                archiveFile.delete()
                error("Rootfs size or SHA-256 mismatch. Retry the download.")
            }
        }
        ensureNotCancelled()
        ensureStorageForExtraction(archiveFile)
        var last = 0L
        archiveFile.inputStream().buffered().use { stream ->
            RootfsArchive.unpack(stream, targetDir,
                if (image.installedBytes > 0) image.installedBytes else RootfsCatalog.MAX_BYTES) { bytes ->
                ensureNotCancelled()
                val now = android.os.SystemClock.elapsedRealtime()
                if (now - last >= 400) {
                    last = now
                    val ratio = (bytes.toDouble() / estimated).coerceAtMost(1.0)
                    reportProgress("extracting", EXTRACT_START + ratio * (EXTRACT_END - EXTRACT_START),
                        "Extracting ${bytes / 1048576} MB")
                }
            }
        }
        ensureNotCancelled()
        fun local(path: String) = RootfsArchive.member(targetDir, path)
        val marker = local("var/lib/linux-mobile/prebuilt.ready")
        check(marker.isFile && marker.readText().trim() == distroId.substringAfter('-')) {
            "Missing or incompatible prebuilt desktop"
        }
        if (image.version == 2) {
            val metadata = JSONObject(local("etc/linux-mobile/image.json").readText())
            check(metadata.getString("id") == distroId && metadata.getInt("runtimeVersion") == 2 &&
                metadata.getString("architecture") == "arm64" && local("usr/local/bin/lm-session").canExecute())
        }
        reportProgress("bootstrapping", 0.9, "Preparing local identity…")
        val machineId = File(local("etc"), "machine-id")
        java.nio.file.Files.deleteIfExists(machineId.toPath())
        machineId.writeText(java.util.UUID.randomUUID().toString().replace("-", "") + "\n")
        val dbusId = File(local("var/lib/dbus").apply { mkdirs() }, "machine-id")
        java.nio.file.Files.deleteIfExists(dbusId.toPath())
        java.nio.file.Files.createSymbolicLink(dbusId.toPath(), File("/etc/machine-id").toPath())
        configureBaseFiles(targetDir)
        if (distroId.startsWith("arch-")) {
            RootfsArchive.delete(local("etc/pacman.d/gnupg"))
            initializeKeys(targetDir)
        }
        ensureNotCancelled()
        val launcher = when (distroId.substringAfter('-')) {
            "openbox" -> "usr/local/bin/lm-lite"
            "phosh" -> "usr/bin/phoc"
            "plasma" -> "usr/bin/startplasma-x11"
            "lxqt" -> "usr/bin/startlxqt"
            else -> "usr/bin/startxfce4"
        }
        check(File(targetDir, launcher).exists() || android.system.OsConstants.S_ISLNK(
            runCatching { android.system.Os.lstat(File(targetDir, launcher).path).st_mode }.getOrDefault(0)
        )) { "$launcher is missing in $distroId" }
        local(".installed").writeText("ok\n")
        archiveFile.delete()
        reportProgress("ready", 1.0, "$label ready")
        LogBus.stateChanged()
    }

    fun remove(distroId: String) {
        val targets = mutableListOf(
            distroDir(distroId),
            RootfsArchive.member(context.filesDir, "runtime/$distroId"),
        )
        val downloads = RootfsArchive.member(context.filesDir, "downloads")
        for (suffix in listOf("gz", "gz.part", "xz", "xz.part")) {
            val archive = File(downloads, "$distroId-rootfs.tar.$suffix")
            if (archive.exists()) targets.add(archive)
        }

        val totalBytes = targets.sumOf { RootfsArchive.sizeBytes(it) }
        var deletedBytes = 0L
        var lastReportMs = 0L
        var lastReportedBytes = 0L
        LogBus.removeProgress(distroId, 0L, totalBytes)

        for (target in targets) {
            RootfsArchive.delete(target) { bytes ->
                deletedBytes += bytes
                val now = System.currentTimeMillis()
                if (now - lastReportMs >= 80L || deletedBytes - lastReportedBytes >= 4L * 1024 * 1024) {
                    lastReportMs = now
                    lastReportedBytes = deletedBytes
                    LogBus.removeProgress(
                        distroId,
                        minOf(deletedBytes, totalBytes),
                        totalBytes,
                    )
                }
            }
        }

        LogBus.removeProgress(distroId, totalBytes, totalBytes)
        LogBus.log(distroId, "Removed $distroId rootfs")
        LogBus.stateChanged()
    }

    private fun downloadArchive(urlString: String, destination: File, labelName: String, expected: Long) {
        val partFile = File(destination.parentFile, "${destination.name}.part")
        val maxAttempts = 12
        var lastOverall = DOWNLOAD_START

        for (attempt in 1..maxAttempts) {
            ensureNotCancelled()
            try {
                val existingBytes = if (partFile.exists()) partFile.length() else 0L
                if (attempt == 1 && existingBytes > 0L) {
                    val resumeMb = existingBytes / (1024.0 * 1024.0)
                    LogBus.log(installId,
                        String.format(
                            java.util.Locale.US,
                            "Resuming download from %.1f MB...",
                            resumeMb,
                        ),
                    )
                } else if (attempt == 1) {
                    reportProgress("downloading", 0.02, "Downloading $labelName rootfs...")
                    LogBus.log(installId, "GET $urlString")
                }

                var currentUrl = urlString
                var connection: HttpURLConnection
                var redirects = 0

                while (true) {
                    require(URL(currentUrl).protocol == "https")
                    connection = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 30_000
                        readTimeout = 60_000
                        instanceFollowRedirects = false
                        setRequestProperty("Connection", "keep-alive")
                        if (existingBytes > 0L) {
                            setRequestProperty("Range", "bytes=$existingBytes-")
                        }
                    }
                    activeConnection = connection
                    ensureNotCancelled()
                    val code = connection.responseCode
                    if (code in 300..399) {
                        val location = connection.getHeaderField("Location")
                            ?: throw IllegalStateException("Redirect missing Location header")
                        connection.disconnect()
                        currentUrl = URL(URL(currentUrl), location).toString()
                        redirects++
                        if (redirects > 5) throw IllegalStateException("Too many redirects")
                    } else {
                        break
                    }
                }

                val responseCode = connection.responseCode
                if (responseCode == 416) {
                    connection.disconnect()
                    partFile.delete()
                    throw java.io.IOException("Download range not satisfiable — restarting from zero")
                }

                if (responseCode !in 200..299) {
                    connection.disconnect()
                    throw IllegalStateException("Download failed with HTTP $responseCode")
                }

                val isResumed = responseCode == HttpURLConnection.HTTP_PARTIAL && existingBytes > 0L
                val startOffset = if (isResumed) existingBytes else 0L
                val contentLength = connection.contentLengthLong
                val totalBytes = if (contentLength > 0L) startOffset + contentLength else -1L
                var downloaded = startOffset
                val startTimeMs = System.currentTimeMillis()

                BufferedInputStream(connection.inputStream).use { input ->
                    FileOutputStream(partFile, isResumed).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var lastReport = 0L
                        while (true) {
                            ensureNotCancelled()
                            val read = input.read(buffer)
                            if (read <= 0) break
                            check(downloaded + read <= expected) { "Oversized rootfs download" }
                            output.write(buffer, 0, read)
                            downloaded += read
                            val now = System.currentTimeMillis()
                            if (now - lastReport >= 350) {
                                lastReport = now
                                val ratio = if (totalBytes > 0) {
                                    (downloaded.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                                } else {
                                    0.0
                                }
                                val overallProgress =
                                    DOWNLOAD_START + ratio * (DOWNLOAD_END - DOWNLOAD_START)
                                lastOverall = overallProgress
                                val downloadedMb = downloaded / (1024.0 * 1024.0)
                                val elapsedSec = ((now - startTimeMs) / 1000.0).coerceAtLeast(0.5)
                                val speedBytesPerSec = (downloaded - startOffset) / elapsedSec
                                val speedMb = speedBytesPerSec / (1024.0 * 1024.0)
                                val label = if (totalBytes > 0) {
                                    val totalMb = totalBytes / (1024.0 * 1024.0)
                                    val remainingBytes = (totalBytes - downloaded).coerceAtLeast(0L)
                                    val etaText = if (speedBytesPerSec > 1024.0) {
                                        val etaSec = (remainingBytes / speedBytesPerSec).toLong()
                                        "~${formatDuration(etaSec)}"
                                    } else {
                                        "..."
                                    }
                                    String.format(
                                        java.util.Locale.US,
                                        "%.1f/%.1f MB · %.1f MB/s · %s left",
                                        downloadedMb,
                                        totalMb,
                                        speedMb,
                                        etaText,
                                    )
                                } else {
                                    String.format(
                                        java.util.Locale.US,
                                        "Downloading %.1f MB · %.1f MB/s",
                                        downloadedMb,
                                        speedMb,
                                    )
                                }
                                reportProgress("downloading", overallProgress, label)
                            }
                        }
                    }
                }
                if (downloaded != expected) throw java.io.IOException("Incomplete archive")

                if (destination.exists()) destination.delete()
                if (!partFile.renameTo(destination)) {
                    partFile.copyTo(destination, overwrite = true)
                    partFile.delete()
                }
                return
            } catch (e: java.io.IOException) {
                if (cancelled) throw IllegalStateException("Installation cancelled", e)
                LogBus.log(installId, "Download interrupted (attempt $attempt/$maxAttempts): ${e.message}")
                if (attempt == maxAttempts) {
                    throw IllegalStateException(
                        "Download failed after $maxAttempts attempts. Tap Start to resume.",
                        e,
                    )
                }
                val delayMs = minOf(attempt * 2000L, 12_000L)
                reportProgress(
                    "downloading",
                    lastOverall,
                    "Connection lost — retrying ($attempt/$maxAttempts)...",
                )
                Thread.sleep(delayMs)
            } finally {
                activeConnection?.disconnect()
                activeConnection = null
            }
        }
    }

    private fun initializeKeys(root: File) {
        val task = builder.buildProcess(root, listOf("/bin/sh", "-ec",
            "pacman-key --init && pacman-key --populate archlinuxarm"), asRoot = true, killOnExit = true).start()
        activeProcess = task
        try {
            task.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { ensureNotCancelled(); LogBus.log(installId, it) }
            }
            check(task.waitFor() == 0) { "Unable to initialize the container keyring" }
        } finally {
            if (task.isAlive) task.destroy()
            activeProcess = null
        }
    }

    private fun reportProgress(stage: String, value: Double, message: String) {
        onProgress?.invoke(stage, value, message)
        LogBus.progress(installId, stage, value, message)
        LinuxSessionService.updateStatus(context, message, value)
    }

    private fun gzipUncompressedSize(file: File): Long {
        if (file.length() < 4L) return 0L
        return try {
            RandomAccessFile(file, "r").use { raf ->
                raf.seek(file.length() - 4L)
                val bytes = ByteArray(4)
                raf.readFully(bytes)
                (bytes[0].toLong() and 0xFFL) or
                    ((bytes[1].toLong() and 0xFFL) shl 8) or
                    ((bytes[2].toLong() and 0xFFL) shl 16) or
                    ((bytes[3].toLong() and 0xFFL) shl 24)
            }
        } catch (_: Throwable) {
            0L
        }
    }

    private fun ensureStorageForExtraction(archive: File) {
        try {
            val stat = StatFs(context.filesDir.path)
            val freeBytes = stat.availableBytes
            val uncompressedBytes = gzipUncompressedSize(archive).takeIf { it > 0L }
                ?: (archive.length() * 3L)
            val requiredBytes = uncompressedBytes + 200L * 1024L * 1024L
            if (freeBytes < requiredBytes) {
                val freeGb = freeBytes / (1024.0 * 1024.0 * 1024.0)
                val needGb = requiredBytes / (1024.0 * 1024.0 * 1024.0)
                throw IllegalStateException(
                    String.format(
                        java.util.Locale.US,
                        "Not enough free storage: %.1f GB free, need about %.1f GB",
                        freeGb,
                        needGb,
                    ),
                )
            }
        } catch (e: IllegalStateException) {
            throw e
        } catch (_: Throwable) {
        }
    }

    private fun formatDuration(totalSeconds: Long): String {
        val seconds = totalSeconds.coerceAtLeast(0L)
        return when {
            seconds < 60L -> "${seconds}s"
            seconds < 3600L -> {
                val minutes = seconds / 60L
                val remainder = seconds % 60L
                if (remainder == 0L) "${minutes}m" else "${minutes}m ${remainder}s"
            }
            else -> {
                val hours = seconds / 3600L
                val minutes = (seconds % 3600L) / 60L
                if (minutes == 0L) "${hours}h" else "${hours}h ${minutes}m"
            }
        }
    }

    private fun configureBaseFiles(targetDir: File) {
        val etcDir = RootfsArchive.member(targetDir, "etc").apply { mkdirs() }
        val resolvFile = File(etcDir, "resolv.conf")
        java.nio.file.Files.deleteIfExists(resolvFile.toPath())
        val dnsServers = mutableListOf<String>()
        try {
            val connectivity = context.getSystemService(ConnectivityManager::class.java)
            val activeNetwork = connectivity?.activeNetwork
            val linkProperties = if (activeNetwork != null) {
                connectivity.getLinkProperties(activeNetwork)
            } else {
                null
            }
            linkProperties?.dnsServers?.forEach { address ->
                val host = address.hostAddress
                if (!host.isNullOrBlank() && !host.contains('%')) {
                    dnsServers.add(host)
                }
            }
        } catch (_: Throwable) {
        }
        dnsServers.addAll(listOf("1.1.1.1", "8.8.8.8"))
        val nameservers = dnsServers.distinct().joinToString("\n") { "nameserver $it" }
        resolvFile.writeText("$nameservers\n")

        val hostsFile = File(etcDir, "hosts")
        java.nio.file.Files.deleteIfExists(hostsFile.toPath())
        hostsFile.writeText("127.0.0.1 localhost\n::1 localhost\n")
    }

    companion object {
        private const val DOWNLOAD_START = 0.02
        private const val DOWNLOAD_END = 0.45
        private const val EXTRACT_START = 0.50
        private const val EXTRACT_END = 0.78
    }
}
