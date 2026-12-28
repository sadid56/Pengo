package dev.linuxmobile.app.engine

import java.io.File
import java.nio.file.Files

// Host JVM test. Only the sleep processes created here receive real signals.
// Synthetic proc entries model PRoot tracees, an unrelated app process and X11.
fun main() {
    val proc = Files.createTempDirectory("lm-proc").toFile()
    val host = ProcessHandle.current().pid().toInt()
    val signals = mutableListOf<Pair<Int, Boolean>>()
    val owned = mutableMapOf<Int, Process>()
    val sessions = SessionProcesses(host, 1234, { pid, force ->
        signals.add(pid to force)
        val process = owned[pid]
        if (process != null) {
            if (force) process.destroyForcibly() else process.destroy()
        }
    }, shell = "/bin/sh", proc = proc)

    fun task(pid: Int, parent: Int, tracer: Int = 0, uid: Int = 1234) {
        File(proc, "$pid").mkdirs()
        File(proc, "$pid/status").writeText(
            "Uid: $uid\nPPid: $parent\nTracerPid: $tracer\nVmRSS: 2048 kB\n"
        )
    }
    fun launch(ignoreTerm: Boolean): Process {
        val action = if (ignoreTerm) "trap '' TERM; " else ""
        val builder = ProcessBuilder("/bin/sh", "-c", action + "echo ready; exec /bin/sleep 15")
        val process = sessions.start(builder, "debian-phosh")
        owned[process.pid().toInt()] = process
        check(process.inputStream.bufferedReader().readLine() == "ready")
        return process
    }

    try {
        val ordinary = launch(false)
        sessions.stop("kali-xfce4")
        check(ordinary.isAlive && signals.isEmpty())
        sessions.stop()
        check(!ordinary.isAlive && !sessions.hasChildren())
        check(signals == listOf(ordinary.pid().toInt() to false))
        signals.clear()

        val ignoresTerm = launch(true)
        sessions.stop()
        val stubbornPid = ignoresTerm.pid().toInt()
        check(!ignoresTerm.isAlive)
        check(signals == listOf(stubbornPid to false, stubbornPid to true))
        signals.clear()

        val stuck = launch(true)
        val pid = stuck.pid().toInt()
        task(pid, host)
        task(900001, pid)
        task(900002, 1, pid)
        task(900003, host)
        task(900004, pid, uid = 42)
        task(host, 1)
        check(sessions.ramMb("debian-phosh") == 6.0)
        check(sessions.ramMb("debian-openbox") == null)
        sessions.stop()
        check(!stuck.isAlive && !sessions.hasChildren())
        check(signals.take(2).toSet() == setOf(900001 to false, 900002 to false))
        check(signals.drop(2).take(2).toSet() == setOf(900001 to true, 900002 to true))
        check(signals.last() == pid to true && signals.size == 5)
        sessions.stop()
        check(signals.size == 5)
        println("Graceful exit, stuck supervisor, guest isolation, RSS and repeat stop passed")
    } finally {
        owned.values.filter { it.isAlive }.forEach { it.destroyForcibly() }
        proc.deleteRecursively()
    }
}
