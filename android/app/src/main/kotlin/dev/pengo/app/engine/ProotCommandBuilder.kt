package dev.pengo.app.engine

import android.content.Context
import java.io.File

class ProotCommandBuilder(private val context: Context) {

    private val nativeLibDir: File
        get() = File(context.applicationInfo.nativeLibraryDir)

    val prootBinary: File
        get() = File(nativeLibDir, "libproot.so")

    val busyboxBinary: File
        get() = File(nativeLibDir, "libbusybox.so")

    val loaderBinary: File
        get() = File(nativeLibDir, "libproot_loader.so")

    fun tmpDir(id: String) = RuntimePaths.directory(context, id, "tmp")

    fun missingBinaries(): List<String> {
        val required = listOf(
            "libproot.so",
            "libbusybox.so",
            "libtalloc.so",
            "libproot_loader.so",
            "libandroid-shmem.so",
            "libandroid-selinux.so",
            "libpcre2-8.so",
        )
        return required.filterNot { File(nativeLibDir, it).exists() }
    }

    fun buildProcess(
        rootfsDir: File,
        command: List<String>,
        asRoot: Boolean = false,
        killOnExit: Boolean = false,
        displayConfig: Map<String, Any?> = emptyMap(),
    ): ProcessBuilder {
        val sharedTmpDir = tmpDir(rootfsDir.name)
        val sharedShmDir = RuntimePaths.directory(context, rootfsDir.name, "shm")
        val fakeProcDir = File(context.filesDir, "fake_proc").apply { mkdirs() }
        val fakeStat = File(fakeProcDir, "stat")
        if (!fakeStat.exists()) {
            fakeStat.writeText(
                "cpu  0 0 0 0 0 0 0 0 0 0\n" +
                    "cpu0 0 0 0 0 0 0 0 0 0 0\n" +
                    "intr 0\n" +
                    "ctxt 0\n" +
                    "btime 0\n" +
                    "processes 1\n" +
                    "procs_running 1\n" +
                    "procs_blocked 0\n",
            )
        }

        val guestUser = DesktopAccounts.username(context, rootfsDir.name)
        val guestHome = "/home/$guestUser"
        val args = mutableListOf(
            prootBinary.absolutePath,
            "--link2symlink",
            "-r", rootfsDir.absolutePath,
            "-b", "/dev",
            "-b", "${sharedShmDir.absolutePath}:/dev/shm",
            "-b", "/proc",
            "-b", "/sys",
            "-b", "${fakeStat.absolutePath}:/proc/stat",
            "-b", "${sharedTmpDir.absolutePath}:/tmp",
            "-w", if (asRoot) "/root" else guestHome,
        )

        // PRoot cannot create Linux namespaces/seccomp sandboxes; run glycin image
        // loaders directly so GTK3/XFCE/libwnck do not abort on SVG icons.
        if (File(rootfsDir, "usr/bin/bwrap").exists()) {
            val bwrapShim = ensureBwrapShim()
            args.addAll(listOf("-b", "${bwrapShim.absolutePath}:/usr/bin/bwrap"))
        }

        // PRoot (-i 1050:1050) cannot honor setuid on /usr/bin/sudo; route `sudo`
        // through the host-side SudoBridge so desktop terminals can run root commands.
        val sudoShim = ensureSudoShim()
        if (File(rootfsDir, "usr/bin/sudo").exists()) {
            args.addAll(listOf("-b", "${sudoShim.absolutePath}:/usr/bin/sudo"))
        }
        if (File(rootfsDir, "usr/sbin/sudo").exists() &&
            !File(rootfsDir, "usr/sbin").canonicalPath.equals(File(rootfsDir, "usr/bin").canonicalPath)
        ) {
            args.addAll(listOf("-b", "${sudoShim.absolutePath}:/usr/sbin/sudo"))
        }

        // Opt-in Android ↔ Linux shared folder (scoped-storage safe, no extra permissions).
        val shareStorage = (displayConfig["shareStorage"] as? Boolean) ?: true
        if (shareStorage) {
            val sharedDir = ensureSharedStorageDir()
            if (sharedDir != null) {
                File(rootfsDir, "home/$guestUser/Android").mkdirs()
                args.addAll(listOf("-b", "${sharedDir.absolutePath}:$guestHome/Android"))
            }
        }

        val gpuAcceleration = (displayConfig["gpuAcceleration"] as? Boolean) ?: true
        GpuDetector.applyBinds(args, gpuAcceleration)

        if (asRoot) {
            args.add("-0")
        } else {
            args.addAll(listOf("-i", "1050:1050"))
        }

        if (killOnExit) args.add("--kill-on-exit")
        args.addAll(command)

        val pb = ProcessBuilder(args)
        pb.redirectErrorStream(true)

        val env = pb.environment()
        env["LD_LIBRARY_PATH"] = nativeLibDir.absolutePath
        env["PROOT_TMP_DIR"] = File(context.cacheDir, "proot_tmp").apply { mkdirs() }.absolutePath
        if (loaderBinary.exists()) {
            env["PROOT_LOADER"] = loaderBinary.absolutePath
        }
        val distroHost = dev.pengo.app.distros.DistroSpec.fromId(rootfsDir.name).id
        env["HOME"] = if (asRoot) "/root" else guestHome
        env["USER"] = if (asRoot) "root" else guestUser
        env["HOSTNAME"] = distroHost
        env["LM_HOST"] = distroHost
        env["SHELL"] = if (File(rootfsDir, "bin/bash").exists()) "/bin/bash" else "/bin/sh"
        env["TERM"] = "xterm-256color"
        env["LANG"] = "C.UTF-8"
        env["PATH"] = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
        val runtimeDir = RootfsArchive.member(sharedTmpDir, "runtime-mobile").apply {
            mkdirs()
            setReadable(true, true)
            setWritable(true, true)
            setExecutable(true, true)
        }
        try {
            android.system.Os.chmod(runtimeDir.absolutePath, 448) // 0700
        } catch (_: Throwable) {
        }
        env["TMPDIR"] = "/tmp"
        env["TEMP"] = "/tmp"
        env["TMP"] = "/tmp"
        env["XDG_RUNTIME_DIR"] = "/tmp/runtime-mobile"
        env["DBUS_SESSION_BUS_ADDRESS"] = DBUS_SESSION_ADDRESS
        env["NO_AT_BRIDGE"] = "1"
        env["ADW_DISABLE_PORTAL"] = "1"
        env["GTK_CSD"] = "1"
        val useHardwareUi = gpuAcceleration &&
            GpuDetector.hasAdrenoDevice() &&
            displayConfig["performanceProfile"] != "lite"
        if (!useHardwareUi) {
            env["GSK_RENDERER"] = "cairo"
            env["QT_QUICK_BACKEND"] = "software"
            env["QSG_RENDER_LOOP"] = "basic"
        }
        env["XDG_SESSION_TYPE"] = "x11"
        env["GDK_BACKEND"] = "x11"
        env["MOZ_USE_XINPUT2"] = "1"

        val displayTarget = (displayConfig["displayTarget"] as? String)
            ?.takeIf { it.isNotBlank() }
            ?: ":0"
        val gdkScale = (displayConfig["gdkScale"] as? Number)?.toInt() ?: 2
        val audioEnabled = (displayConfig["audioEnabled"] as? Boolean) ?: true

        env["DISPLAY"] = displayTarget
        env["GDK_SCALE"] = gdkScale.toString()
        env["QT_SCALE_FACTOR"] = gdkScale.toString()

        if (audioEnabled) {
            env["PULSE_SERVER"] = "unix:/tmp/pulse/native"
        }

        GpuDetector.applyEnv(env, gpuAcceleration)

        return pb
    }

    fun ensureSharedStorageDir(): File? = runCatching {
        val base = context.getExternalFilesDir(null) ?: return null
        File(base, "Shared").apply { mkdirs() }
    }.getOrNull()

    private fun ensureSudoShim(): File {
        val shim = File(context.filesDir, "lm-sudo-shim")
        val content = """
            #!/bin/sh
            # Host-bridged sudo for PRoot sessions (setuid is unavailable under non-root PRoot).
            set -eu
            if [ "${'$'}(id -u)" = 0 ]; then
                while [ "${'$'}#" -gt 0 ]; do
                    case "${'$'}1" in
                        -u|-g|-C|-p|-r|-t|-T|-U) shift 2 ;;
                        --) shift; break ;;
                        -*) shift ;;
                        *) break ;;
                    esac
                done
                if [ "${'$'}#" -eq 0 ]; then
                    exec "${'$'}{SHELL:-/bin/sh}" -l
                fi
                exec "${'$'}@"
            fi
            if [ -z "${'$'}{LM_SUDO_PORT:-}" ] || [ -z "${'$'}{LM_SUDO_TOKEN:-}" ]; then
                echo "sudo: open Root shell in Console (or run inside an active desktop session)." >&2
                exit 1
            fi
            if ! command -v python3 >/dev/null 2>&1; then
                echo "sudo: python3 is required for the desktop sudo bridge; use Console -> Root shell." >&2
                exit 1
            fi
            exec python3 - "${'$'}@" <<'PYEOF'
            import getpass, json, os, socket, sys

            args = sys.argv[1:]
            i = 0
            while i < len(args):
                a = args[i]
                if a == "--":
                    i += 1
                    break
                if a in ("-u", "-g", "-C", "-p", "-r", "-t", "-T", "-U"):
                    i += 2
                    continue
                if a.startswith("-") and len(a) > 1:
                    i += 1
                    continue
                break
            cmd = args[i:]
            if not cmd:
                cmd = [os.environ.get("SHELL", "/bin/sh"), "-l"]

            port = int(os.environ["LM_SUDO_PORT"])
            token = os.environ["LM_SUDO_TOKEN"]
            need_pw = os.environ.get("LM_SUDO_AUTH") == "1"

            def attempt(password):
                s = socket.create_connection(("127.0.0.1", port), timeout=10)
                s.settimeout(None)
                f = s.makefile("rwb", buffering=0)
                payload = json.dumps({
                    "token": token,
                    "password": password,
                    "cwd": os.getcwd(),
                    "argv": cmd,
                }).encode("utf-8") + b"\n"
                f.write(payload)
                status = f.readline().decode("utf-8", "replace").strip()
                if status != "OK":
                    s.close()
                    return status, 1
                out = sys.stdout.buffer
                code = 0
                while True:
                    hdr = f.readline()
                    if not hdr:
                        break
                    line = hdr.decode("utf-8", "replace").strip()
                    if line.startswith("O:"):
                        n = int(line[2:])
                        rem = n
                        while rem > 0:
                            chunk = f.read(rem)
                            if not chunk:
                                break
                            out.write(chunk)
                            rem -= len(chunk)
                        out.flush()
                    elif line.startswith("X:"):
                        code = int(line[2:])
                        break
                s.close()
                return "OK", code

            prompt = f"[sudo] password for {os.environ.get('USER', 'mobile')}: "
            pw = ""
            if need_pw:
                for tries in range(3):
                    try:
                        pw = getpass.getpass(prompt)
                    except (EOFError, KeyboardInterrupt):
                        sys.exit(1)
                    st, code = attempt(pw)
                    if st == "OK":
                        sys.exit(code)
                    if st == "AUTH_FAILED":
                        sys.stderr.write("Sorry, try again.\n")
                        continue
                    sys.stderr.write(f"sudo: {st}\n")
                    sys.exit(1)
                sys.stderr.write("sudo: 3 incorrect password attempts\n")
                sys.exit(1)
            else:
                st, code = attempt("")
                if st == "OK":
                    sys.exit(code)
                if st == "AUTH_REQUIRED":
                    try:
                        pw = getpass.getpass(prompt)
                    except (EOFError, KeyboardInterrupt):
                        sys.exit(1)
                    st, code = attempt(pw)
                    if st == "OK":
                        sys.exit(code)
                sys.stderr.write(f"sudo: {st}\n")
                sys.exit(1)
            PYEOF
        """.trimIndent() + "\n"
        if (!shim.exists() || shim.readText() != content) {
            shim.writeText(content)
            shim.setReadable(true, true)
            shim.setExecutable(true, true)
        }
        return shim
    }

    private fun ensureBwrapShim(): File {
        val shim = File(context.filesDir, "lm-bwrap-shim")
        val content = """
            #!/bin/sh
            # PRoot lacks Linux namespaces/seccomp, so run glycin loaders directly.
            is_glycin=0
            for a in "${'$'}@"; do
                case "${'$'}a" in
                    *glycin-loaders*) is_glycin=1 ;;
                esac
            done
            if [ "${'$'}is_glycin" = 1 ]; then
                while [ "${'$'}#" -gt 0 ]; do
                    case "${'$'}1" in
                        *glycin-loaders*) exec "${'$'}@" ;;
                        --setenv) export "${'$'}2=${'$'}3"; shift 3 ;;
                        --ro-bind|--ro-bind-try|--bind|--bind-try|--dev-bind|--dev-bind-try|--symlink|--chmod) shift 3 ;;
                        --chdir|--dev|--proc|--tmpfs|--dir|--unsetenv|--seccomp|--info-fd|--sync-fd|--block-fd|--userns-block-fd|--uid|--gid|--hostname|--cap-add|--cap-drop|--perms|--size|--file|--bind-data|--ro-bind-data|--json-status-fd) shift 2 ;;
                        --) shift; exec "${'$'}@" ;;
                        --*) shift ;;
                        *) exec "${'$'}@" ;;
                    esac
                done
            fi
            exit 1
        """.trimIndent() + "\n"
        if (!shim.exists() || shim.readText() != content) {
            shim.writeText(content)
            shim.setReadable(true, true)
            shim.setExecutable(true, true)
        }
        return shim
    }

    companion object {
        const val DBUS_SESSION_SOCKET = "/tmp/dbus-session"
        const val DBUS_SESSION_ADDRESS = "unix:path=$DBUS_SESSION_SOCKET"
    }
}
