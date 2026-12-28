package dev.linuxmobile.app

import android.content.Context
import dev.linuxmobile.app.engine.LogBus
import java.io.File
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject

object TermuxDownload {
    private const val API = "https://api.github.com/repos/termux/termux-app/releases/latest"
    private const val RELEASE = "https://github.com/termux/termux-app/releases/download/"
    private const val LEGACY_HASH = "72fdb596045116bf5ba1b5bdf5b26fddb9acc0bd074ad9f2da9eb0ae85e83a4e"

    private fun connection(url: String) = (URL(url).openConnection() as HttpsURLConnection).apply {
        connectTimeout = 15000
        readTimeout = 45000
        setRequestProperty("User-Agent", "Linux-Mobile-Android")
        setRequestProperty("Accept-Encoding", "identity")
    }

    @Synchronized
    fun fetch(context: Context): File {
        val api = connection(API)
        val release = try {
            when (val status = api.responseCode) {
                200 -> JSONObject(api.inputStream.bufferedReader().use { it.readText() })
                403, 429, in 500..599 -> {
                    // GitHub API quota is separate from public release downloads.
                    LogBus.progress("system", "termux", 0.0, "Using verified Termux v0.118.3")
                    val name = "termux-app_v0.118.3%2Bgithub-debug_arm64-v8a.apk"
                    val pinned = JSONObject()
                        .put("name", name)
                        .put("browser_download_url", "${RELEASE}v0.118.3/$name")
                        .put("size", 35_106_607)
                    JSONObject().put("tag_name", "v0.118.3")
                        .put("assets", org.json.JSONArray().put(pinned))
                }
                else -> error("Termux release lookup failed (HTTP $status). Retry later.")
            }
        } finally {
            api.disconnect()
        }
        val tag = release.getString("tag_name")
        val assets = release.getJSONArray("assets")
        val asset = (0 until assets.length()).map { assets.getJSONObject(it) }.firstOrNull {
            val name = it.getString("name")
            name.startsWith("termux-app_") && name.endsWith("_arm64-v8a.apk") && !name.contains("android-5")
        } ?: error("No compatible ARM64 Termux APK in $tag.")
        val url = asset.getString("browser_download_url")
        require(url.startsWith("$RELEASE$tag/")) { "Unexpected Termux download URL." }
        val expected = when {
            asset.optString("digest").startsWith("sha256:") -> asset.getString("digest").drop(7)
            tag == "v0.118.3" -> LEGACY_HASH
            else -> error("No verified checksum available for Termux $tag.")
        }
        val size = asset.getLong("size")
        require(size in 1..200_000_000L)
        val dir = File(context.cacheDir, "termux-installer").apply { mkdirs() }
        val temp = File.createTempFile("download", ".apk", dir)
        val apk = File(dir, "termux.apk")
        val download = connection(url)
        try {
            check(download.responseCode == 200) { "Termux download failed (HTTP ${download.responseCode})." }
            val sha = MessageDigest.getInstance("SHA-256")
            var total = 0L
            var last = -1
            download.inputStream.use { input ->
                temp.outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        check(total <= size)
                        output.write(buffer, 0, count)
                        sha.update(buffer, 0, count)
                        val percent = (100 * total / size).toInt()
                        if (percent != last) {
                            LogBus.progress("system", "termux", total.toDouble() / size, "Termux $tag • $percent%")
                            last = percent
                        }
                    }
                }
            }
            val hash = sha.digest().joinToString("") { "%02x".format(it) }
            check(total == size && hash == expected) { "Termux verification failed. Installation stopped." }
            @Suppress("DEPRECATION")
            val info = context.packageManager.getPackageArchiveInfo(temp.path, 0)
            check(info?.packageName == "com.termux") { "Unexpected Android package." }
            check(temp.renameTo(apk)) { "Could not save the verified APK." }
            return apk
        } finally {
            download.disconnect()
            temp.delete()
        }
    }
}
