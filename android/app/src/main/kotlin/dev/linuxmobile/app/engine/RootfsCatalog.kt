package dev.linuxmobile.app.engine

import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

internal object RootfsCatalog {
    private const val BASE = "https://github.com/sadid56/linux-mobile/releases/download/rootfs-latest"
    private val desktops = mapOf(
        "debian" to setOf("openbox", "xfce4", "lxqt", "plasma", "phosh"),
        "kali" to setOf("openbox", "xfce4"),
        "fedora" to setOf("openbox", "xfce4", "lxqt"),
        "arch" to setOf("openbox", "xfce4", "lxqt"),
    )

    fun validate(id: String, mode: String? = null) {
        val desktop = id.substringAfter('-')
        require(desktops[id.substringBefore('-')]?.contains(desktop) == true) {
            "Unsupported container: $id"
        }
        require(mode == null || mode == (if (desktop == "plasma") "plasma-mobile" else desktop)) {
            "Desktop does not match $id"
        }
    }

    data class Image(val bytes: Long, val digest: String, val installedBytes: Long = 0, val version: Int = 1) {
        fun matches(file: File, checkCancelled: () -> Unit): Boolean {
            if (file.length() != bytes) return false
            val hash = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { stream ->
                val buffer = ByteArray(256 * 1024)
                while (true) {
                    checkCancelled()
                    val n = stream.read(buffer)
                    if (n < 0) break
                    hash.update(buffer, 0, n)
                }
            }
            return hash.digest().joinToString("") { "%02x".format(it) } == digest
        }
    }

    fun lookup(id: String, url: String, publicKey: String, pins: String): Image {
        validate(id)
        val archive = "$id-arm64.tar.gz"
        require(url == "$BASE/$archive") { "Unexpected rootfs URL" }
        val raw = fetch("manifest.json")
        if (publicKey.isNotEmpty()) {
            val key = java.security.KeyFactory.getInstance("RSA").generatePublic(
                java.security.spec.X509EncodedKeySpec(java.util.Base64.getDecoder().decode(publicKey)))
            val verifier = java.security.Signature.getInstance("SHA256withRSA")
            verifier.initVerify(key)
            verifier.update(raw)
            check(verifier.verify(fetch("manifest.json.sig"))) { "Rootfs manifest signature mismatch" }
        }
        val images = JSONObject(String(raw, Charsets.UTF_8)).getJSONArray("images")
        val item = (0 until images.length()).map { images.getJSONObject(it) }
            .singleOrNull { it.optString("id") == id } ?: error("Missing or duplicate image for $id")
        val digest = item.getString("sha256")
        // Old unsigned releases are usable only with a digest pinned inside the APK.
        if (publicKey.isEmpty()) {
            check(JSONObject(pins).optString(id) == digest) { "Update Linux Mobile to verify this image" }
        }
        val image = Image(item.getLong("sizeBytes"), digest,
            item.optLong("installedSizeBytes"), item.optInt("schemaVersion", 1))
        check(item.getString("archive") == archive && item.getString("url") == url &&
            image.bytes in 1..2147483647L && digest.matches(Regex("[0-9a-f]{64}")) &&
            image.version in 1..2 && (image.version == 1 ||
                (item.optString("architecture") == "arm64" && item.optInt("runtimeVersion") == 2 &&
                 image.installedBytes in 1..MAX_BYTES))) { "Invalid manifest entry for $id" }
        return image
    }

    const val MAX_BYTES = 12L * 1024 * 1024 * 1024

    private fun fetch(name: String): ByteArray {
        val connection = URL("$BASE/$name").openConnection() as HttpURLConnection
        connection.connectTimeout = 15000
        connection.readTimeout = 15000
        connection.useCaches = false
        try {
            check(connection.responseCode == 200 && connection.url.protocol == "https") {
                "Unable to load $name"
            }
            val buffer = ByteArray(8192)
            val result = java.io.ByteArrayOutputStream()
            connection.inputStream.use { input ->
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    check(result.size() + n <= 262144) { "Invalid manifest size" }
                    result.write(buffer, 0, n)
                }
            }
            return result.toByteArray()
        } finally {
            connection.disconnect()
        }
    }
}
