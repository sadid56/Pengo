package dev.linuxmobile.app.engine

import android.content.Context
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.File
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.ExecutorService

/**
 * Host-side sudo bridge for PRoot desktop sessions.
 *
 * Non-root PRoot (-i 1050:1050) cannot perform kernel setuid escalation for /usr/bin/sudo.
 * Instead, a bind-mounted shim forwards `sudo <cmd>` over loopback with a per-session
 * random token (and optional user password) to this bridge, which runs the command in a
 * sibling `proot -0` process and streams framed output + exit code back to the terminal.
 */
internal class SudoBridge(
    private val context: Context,
    private val builder: ProotCommandBuilder,
    private val executor: ExecutorService,
) {
    data class SessionInfo(
        val port: Int,
        val token: String,
        val passwordRequired: Boolean,
    )

    @Volatile
    private var server: ServerSocket? = null

    @Volatile
    private var activeToken: String = ""

    @Volatile
    private var activeRootfs: File? = null

    @Volatile
    private var activeDistroId: String? = null

    fun start(distroId: String, rootfsDir: File): SessionInfo? = runCatching {
        stop()
        val srv = ServerSocket(0, 8, InetAddress.getLoopbackAddress())
        val tokenBytes = ByteArray(32).also { SecureRandom().nextBytes(it) }
        val token = tokenBytes.joinToString("") { "%02x".format(it) }
        server = srv
        activeToken = token
        activeRootfs = rootfsDir
        activeDistroId = distroId

        executor.execute { acceptLoop(srv) }
        SessionInfo(srv.localPort, token, hasPassword(context))
    }.getOrNull()

    fun stop() {
        val srv = server
        server = null
        activeToken = ""
        activeRootfs = null
        activeDistroId = null
        runCatching { srv?.close() }
    }

    private fun acceptLoop(srv: ServerSocket) {
        while (!srv.isClosed && server === srv) {
            val client = runCatching { srv.accept() }.getOrNull() ?: break
            executor.execute { handleClient(client) }
        }
    }

    private fun handleClient(socket: Socket) {
        socket.use { sock ->
            runCatching {
                sock.soTimeout = 10_000
                val input = BufferedInputStream(sock.getInputStream())
                val out = sock.getOutputStream()
                val headerLine = readLine(input) ?: return
                val req = JSONObject(headerLine)

                val token = req.optString("token", "")
                if (!constantTimeEquals(token, activeToken)) {
                    writeLine(out, "ERR:Invalid sudo session token")
                    return
                }

                if (hasPassword(context)) {
                    val password = req.optString("password", "")
                    if (password.isEmpty()) {
                        writeLine(out, "AUTH_REQUIRED")
                        return
                    }
                    if (!verifyPassword(context, password)) {
                        writeLine(out, "AUTH_FAILED")
                        return
                    }
                }

                val rootfs = activeRootfs ?: run {
                    writeLine(out, "ERR:No active container")
                    return
                }
                val argvJson = req.optJSONArray("argv")
                val argv = buildList {
                    if (argvJson != null) {
                        for (i in 0 until argvJson.length()) {
                            add(argvJson.getString(i))
                        }
                    }
                }
                if (argv.isEmpty()) {
                    writeLine(out, "ERR:No command specified")
                    return
                }

                val user = username(context)
                val cwd = req.optString("cwd", "/home/$user").ifBlank { "/home/$user" }
                val shellCmd = buildString {
                    append("cd ").append(shellQuote(cwd)).append(" 2>/dev/null || cd /root; exec")
                    for (arg in argv) {
                        append(' ').append(shellQuote(arg))
                    }
                }

                val pb = builder.buildProcess(
                    rootfsDir = rootfs,
                    command = listOf("/bin/sh", "-c", shellCmd),
                    asRoot = true,
                    killOnExit = true,
                )
                pb.environment()["SUDO_USER"] = user
                pb.environment()["SUDO_UID"] = "1050"
                pb.environment()["SUDO_GID"] = "1050"
                val proc = pb.start()
                writeLine(out, "OK")
                sock.soTimeout = 0

                val buf = ByteArray(8192)
                val procIn = proc.inputStream
                while (true) {
                    val n = procIn.read(buf)
                    if (n <= 0) break
                    writeLine(out, "O:$n")
                    out.write(buf, 0, n)
                    out.flush()
                }
                val code = proc.waitFor()
                writeLine(out, "X:$code")
            }
        }
    }

    private fun readLine(input: BufferedInputStream): String? {
        val out = java.io.ByteArrayOutputStream()
        while (out.size() < 65_536) {
            val b = input.read()
            if (b == -1) return if (out.size() == 0) null else out.toString("UTF-8")
            if (b == '\n'.code) break
            if (b != '\r'.code) out.write(b)
        }
        return out.toString("UTF-8")
    }

    private fun writeLine(out: OutputStream, line: String) {
        out.write((line + "\n").toByteArray(Charsets.UTF_8))
        out.flush()
    }

    private fun shellQuote(s: String): String = "'" + s.replace("'", "'\\''") + "'"

    companion object {
        private const val PREFS = "sudo_auth"
        private const val KEY_USER = "username"
        private const val KEY_SALT = "salt"
        private const val KEY_HASH = "hash"
        private val USER_REGEX = Regex("^[a-z_][a-z0-9_-]{0,31}$")

        fun username(context: Context): String {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val saved = prefs.getString(KEY_USER, null)?.trim().orEmpty()
            return if (saved.matches(USER_REGEX) && saved != "root") saved else "mobile"
        }

        fun setAccount(context: Context, rawUsername: String, password: String?) {
            val clean = rawUsername.trim().lowercase()
            require(clean.matches(USER_REGEX) && clean != "root") {
                "Username must start with a letter and use lowercase letters, digits, _ or -"
            }
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            prefs.edit().putString(KEY_USER, clean).apply()
            setPassword(context, password)
        }

        /**
         * Maps UID 1050 in the rootfs to the chosen username while keeping /home/mobile
         * as a symlink to /home/<username> so pre-built configs remain intact.
         */
        fun applyUserToRootfs(rootfsDir: File, user: String) {
            if (user == "mobile" || !user.matches(USER_REGEX) || user == "root") return
            runCatching {
                val homeRoot = File(rootfsDir, "home").apply { mkdirs() }
                val targetHome = File(homeRoot, user)
                val mobileHome = File(homeRoot, "mobile")
                if (!targetHome.exists()) {
                    if (mobileHome.isDirectory && !java.nio.file.Files.isSymbolicLink(mobileHome.toPath())) {
                        if (!mobileHome.renameTo(targetHome)) targetHome.mkdirs()
                    } else {
                        targetHome.mkdirs()
                    }
                }
                if (!mobileHome.exists() && !java.nio.file.Files.isSymbolicLink(mobileHome.toPath())) {
                    runCatching { android.system.Os.symlink(user, mobileHome.path) }
                }
                val passwd = File(rootfsDir, "etc/passwd")
                if (passwd.isFile) {
                    val updated = passwd.readLines().map { line ->
                        val parts = line.split(":")
                        if (parts.size >= 7 && parts[2] == "1050" && parts[3] == "1050") {
                            "$user:${parts[1]}:1050:1050:${parts[4]}:/home/$user:${parts[6]}"
                        } else {
                            line
                        }
                    }
                    passwd.writeText(updated.joinToString("\n") + "\n")
                }
                val group = File(rootfsDir, "etc/group")
                if (group.isFile) {
                    val updated = group.readLines().map { line ->
                        val parts = line.split(":")
                        if (parts.size >= 4 && parts[2] == "1050") {
                            "$user:${parts[1]}:1050:${parts[3]}"
                        } else {
                            line
                        }
                    }
                    group.writeText(updated.joinToString("\n") + "\n")
                }
            }
        }

        /** Sets a clean distro-named Bash prompt (`user@arch:~$`) instead of Android's `localhost`. */
        fun applyShellPrompt(rootfsDir: File, user: String, distroHost: String) {
            runCatching {
                File(rootfsDir, "etc/hostname").apply { parentFile?.mkdirs() }.writeText("$distroHost\n")
                val profileScript = File(rootfsDir, "etc/profile.d/99-linux-mobile-prompt.sh")
                profileScript.parentFile?.mkdirs()
                val scriptBody = """
                    if [ -n "${'$'}{LM_HOST:-}" ] && [ -n "${'$'}{BASH_VERSION:-}" ]; then
                      if [ "${'$'}(id -u)" -eq 0 ]; then
                        PS1='\[\033[1;31m\]\u@'"${'$'}LM_HOST"'\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]# '
                      else
                        PS1='\[\033[1;32m\]\u@'"${'$'}LM_HOST"'\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]\${'$'} '
                      fi
                    fi
                """.trimIndent() + "\n"
                if (!profileScript.isFile || profileScript.readText() != scriptBody) {
                    profileScript.writeText(scriptBody)
                }
                val hook = "[ -r /etc/profile.d/99-linux-mobile-prompt.sh ] && . /etc/profile.d/99-linux-mobile-prompt.sh"
                for (rc in listOf(File(rootfsDir, "home/$user/.bashrc"), File(rootfsDir, "root/.bashrc"))) {
                    rc.parentFile?.mkdirs()
                    val existing = if (rc.isFile) rc.readText() else ""
                    if (!existing.contains("99-linux-mobile-prompt.sh")) {
                        val prefix = if (existing.isEmpty() || existing.endsWith("\n")) existing else "$existing\n"
                        rc.writeText("$prefix$hook\n")
                    }
                }
            }
        }

        fun hasPassword(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return !prefs.getString(KEY_HASH, null).isNullOrEmpty()
        }

        fun setPassword(context: Context, password: String?) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (password.isNullOrEmpty()) {
                prefs.edit().remove(KEY_SALT).remove(KEY_HASH).apply()
                return
            }
            val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
                .joinToString("") { "%02x".format(it) }
            val hash = sha256("$salt:$password")
            prefs.edit().putString(KEY_SALT, salt).putString(KEY_HASH, hash).apply()
        }

        fun verifyPassword(context: Context, password: String): Boolean {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val salt = prefs.getString(KEY_SALT, null) ?: return true
            val expected = prefs.getString(KEY_HASH, null) ?: return true
            return constantTimeEquals(sha256("$salt:$password"), expected)
        }

        private fun sha256(value: String): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))
            return digest.joinToString("") { "%02x".format(it) }
        }

        private fun constantTimeEquals(a: String, b: String): Boolean =
            MessageDigest.isEqual(a.toByteArray(Charsets.UTF_8), b.toByteArray(Charsets.UTF_8))
    }
}
