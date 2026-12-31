package dev.pengo.app.engine

import android.content.Context
import android.content.SharedPreferences
import java.io.File
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

internal object PasswordRecord {
    private const val ITERATIONS = 600_000
    private const val PREFIX = "pbkdf2-sha256:$ITERATIONS"
    const val NONE = "disabled"
    private val legacySalt = Regex("[a-f0-9]{32}")
    private val legacyDigest = Regex("[a-f0-9]{64}")
    private val encoder = Base64.getEncoder()

    private fun derive(password: String, salt: ByteArray): ByteArray {
        val chars = password.toCharArray()
        val spec = PBEKeySpec(chars, salt, ITERATIONS, 256)
        chars.fill('\u0000')
        return try {
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
        } finally {
            spec.clearPassword()
        }
    }

    fun create(password: String?): String {
        if (password.isNullOrEmpty()) return NONE
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        return "$PREFIX:${encoder.encodeToString(salt)}:${encoder.encodeToString(derive(password, salt))}"
    }

    fun legacy(salt: String?, hash: String?): String = when {
        salt == null && hash == null -> NONE
        salt == null || hash == null || !legacySalt.matches(salt) || !legacyDigest.matches(hash) -> "invalid"
        else -> "legacy:$salt:$hash"
    }

    fun matches(record: String, password: String): Boolean {
        if (password.isEmpty()) return false
        val fields = record.split(':')
        if (fields.size == 3 && fields[0] == "legacy") {
            if (legacy(fields[1], fields[2]) != record) return false
            val digest = MessageDigest.getInstance("SHA-256")
                .digest("${fields[1]}:$password".toByteArray())
            val expected = ByteArray(32) { fields[2].substring(2 * it, 2 * it + 2).toInt(16).toByte() }
            return MessageDigest.isEqual(digest, expected)
        }
        if (fields.size != 4 || !record.startsWith("$PREFIX:")) return false
        return try {
            val salt = Base64.getDecoder().decode(fields[2])
            val expected = Base64.getDecoder().decode(fields[3])
            salt.size == 16 && expected.size == 32 && MessageDigest.isEqual(derive(password, salt), expected)
        } catch (_: IllegalArgumentException) {
            false
        }
    }
}

internal object DesktopAccounts {
    private val validName = Regex("[a-z_][a-z0-9_-]{0,31}")

    // KTX edit(commit = true) drops the Boolean result. Authentication writes must report I/O errors.
    @android.annotation.SuppressLint("UseKtx")
    private fun SharedPreferences.persist(update: SharedPreferences.Editor.() -> Unit): Boolean {
        val transaction = edit()
        transaction.update()
        return transaction.commit()
    }

    // Migrate the shared legacy account atomically to the desktops present at upgrade.
    // A newly configured desktop never writes to the legacy keys.
    private fun preferences(context: Context, id: String): SharedPreferences {
        RootfsCatalog.validate(id)
        val prefs = context.getSharedPreferences("sudo_auth", Context.MODE_PRIVATE)
        if (!prefs.contains("username") && !prefs.contains("salt") && !prefs.contains("hash")) return prefs
        val name = prefs.getString("username", null) ?: "mobile"
        val record = PasswordRecord.legacy(prefs.getString("salt", null), prefs.getString("hash", null))
        val root = File(context.filesDir, "distros")
        val existing = if (root.exists()) checkNotNull(root.listFiles()) else emptyArray()
        check(prefs.persist {
            for (dir in existing) {
                if (!dir.isDirectory || prefs.contains("${dir.name}.auth")) continue
                putString("${dir.name}.user", name).putString("${dir.name}.auth", record)
            }
            remove("username").remove("salt").remove("hash")
        }) { "Could not migrate desktop accounts" }
        return prefs
    }

    private fun record(prefs: SharedPreferences, id: String): String =
        prefs.getString("$id.auth", null) ?: if (prefs.contains("$id.user")) "invalid" else PasswordRecord.NONE

    @Synchronized fun username(context: Context, id: String): String =
        preferences(context, id).getString("$id.user", null)
            ?.takeIf { validName.matches(it) && it != "root" } ?: "mobile"

    @Synchronized fun hasPassword(context: Context, id: String): Boolean =
        record(preferences(context, id), id) != PasswordRecord.NONE

    @Synchronized fun configure(context: Context, id: String, username: String, password: String?) {
        require(validName.matches(username) && username != "root") { "Invalid desktop username" }
        val prefs = preferences(context, id)
        val old = record(prefs, id)
        require(old == PasswordRecord.NONE || password.isNullOrEmpty()) {
            "Change the existing password in Settings after installation."
        }
        val next = if (old == PasswordRecord.NONE) PasswordRecord.create(password) else old
        check(prefs.persist { putString("$id.user", username).putString("$id.auth", next) }) {
            "Could not save desktop account"
        }
    }

    @Synchronized fun change(context: Context, id: String, password: String?, current: String?) {
        val prefs = preferences(context, id)
        val old = record(prefs, id)
        check(old != "invalid") { "Incomplete sudo credentials. Back up your files, then remove and reinstall this desktop to reset its account." }
        require(old == PasswordRecord.NONE || PasswordRecord.matches(old, current.orEmpty())) {
            "Current password is incorrect"
        }
        check(prefs.persist { putString("$id.auth", PasswordRecord.create(password)) }) {
            "Could not save sudo password"
        }
    }

    // Only called after an explicitly confirmed, successful removal. Cancellation
    // and failed installation must preserve an existing account.
    @Synchronized fun removed(context: Context, id: String) {
        val prefs = preferences(context, id)
        check(prefs.persist { remove("$id.user").remove("$id.auth") }) {
            "Could not remove desktop account"
        }
    }

    @Synchronized fun verify(context: Context, id: String, password: String): Boolean {
        val prefs = preferences(context, id)
        val old = record(prefs, id)
        if (!PasswordRecord.matches(old, password)) return false
        if (old.startsWith("legacy:")) {
            return prefs.persist { putString("$id.auth", PasswordRecord.create(password)) }
        }
        return true
    }
}
