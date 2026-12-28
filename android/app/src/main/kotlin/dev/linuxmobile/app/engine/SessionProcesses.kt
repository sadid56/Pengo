package dev.linuxmobile.app.engine

import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/** Only PRoot children launched for the desktop, apps or console belong here.
 * X11, Flutter, installers and storage workers are never registered. */
internal class SessionProcesses(
    private val hostPid: Int,
    private val uid: Int,
    private val signal: (pid: Int, force: Boolean) -> Unit,
    private val shell: String = "/system/bin/sh",
    private val proc: File = File("/proc"),
) {
    private data class Child(val process: Process, val pid: Int, val container: String)
    private val children = ConcurrentHashMap<Process, Child>()

    fun start(builder: ProcessBuilder, container: String): Process {
        // Android's public java.lang.Process has no pid(). exec preserves the
        // shell's PID. Pass the original argv unchanged, never as shell source.
        val command = listOf(shell, "-c", "echo LM_PID=\$\$; exec \"\$@\"", "lm-session")
        val process = builder.command(command + builder.command()).redirectErrorStream(true).start()
        try {
            // Read only the handshake, leaving all guest output for the log worker.
            val line = StringBuilder()
            while (line.length < 32) {
                val byte = process.inputStream.read()
                if (byte < 0 || byte == 10) break
                line.append(byte.toChar())
            }
            val pid = line.toString().takeIf { it.startsWith("LM_PID=") }
                ?.removePrefix("LM_PID=")?.toIntOrNull()
            check(pid != null && pid > 1 && pid != hostPid) { "Missing session PID: $line" }
            children[process] = Child(process, pid, container)
            return process
        } catch (failure: Throwable) {
            process.destroy()
            throw failure
        }
    }

    fun finished(process: Process) {
        children.remove(process)
    }

    fun hasChildren() = children.isNotEmpty()

    private data class Task(val parent: Int, val tracer: Int, val rss: Long)

    private fun status(pid: Int): Task? = runCatching {
        val lines = File(proc, "$pid/status").readLines()
        fun number(key: String) = lines.firstOrNull { it.startsWith(key) }
            ?.substringAfter(':')?.trim()?.takeWhile { it.isDigit() }?.toLongOrNull()
        if (number("Uid:") != uid.toLong()) return@runCatching null
        Task(number("PPid:")?.toInt() ?: -1, number("TracerPid:")?.toInt() ?: -1,
            number("VmRSS:") ?: 0L)
    }.getOrNull()

    // PRoot traces daemonized processes even after their parent changes.
    private fun Task.belongsTo(roots: Set<Int>) = tracer in roots || parent in roots

    private fun livePids(batch: List<Child>) =
        batch.filter { it.process.isAlive }.mapTo(mutableSetOf()) { it.pid }

    private fun guestTasks(roots: Set<Int>, visit: (Int, Task) -> Unit) {
        if (roots.isEmpty()) return
        for (entry in proc.list().orEmpty()) {
            val pid = entry.toIntOrNull() ?: continue
            if (pid <= 1 || pid == hostPid || pid in roots) continue
            val task = status(pid) ?: continue
            if (task.belongsTo(roots)) visit(pid, task)
        }
    }

    fun ramMb(container: String): Double? {
        val roots = livePids(children.values.filter { it.container == container })
        if (roots.isEmpty()) return null
        var rss = roots.sumOf { status(it)?.rss ?: 0L }
        guestTasks(roots) { _, task -> rss += task.rss }
        return if (rss > 0) rss / 1024.0 else null
    }

    private fun signalGuests(batch: List<Child>, force: Boolean): Set<Int> {
        val reached = mutableSetOf<Int>()
        val roots = livePids(batch)
        guestTasks(roots) { pid, task ->
            val owner = batch.firstOrNull { it.pid == task.parent || it.pid == task.tracer }
            if (owner != null && owner.process.isAlive) {
                signal(pid, force)
                reached.add(owner.pid)
            }
        }
        return reached
    }

    private fun signalRoot(child: Child, force: Boolean) {
        val parent = status(child.pid)?.parent
        if ((parent == null || parent == hostPid) && child.process.isAlive) {
            signal(child.pid, force)
        }
    }

    private fun awaitExit(batch: List<Child>, timeoutMs: Long): Boolean {
        val deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeoutMs)
        for (child in batch) {
            val remaining = (deadline - System.nanoTime()).coerceAtLeast(0L)
            if (child.process.isAlive) child.process.waitFor(remaining, TimeUnit.NANOSECONDS)
        }
        return batch.none { it.process.isAlive }
    }

    // Called on the same serial executor as start(). Keep stdout draining
    // until exit: Process.destroy() can close pipes without stopping PRoot.
    fun stop() {
        val batch = children.values.toList()
        val reached = signalGuests(batch, false)
        for (child in batch) {
            if (child.pid !in reached) signalRoot(child, false)
        }
        if (!awaitExit(batch, 1200)) {
            signalGuests(batch, true)
            // Give PRoot a chance to reap its tracees before forcing the supervisor.
            if (!awaitExit(batch, 350)) {
                for (child in batch) {
                    signalRoot(child, true)
                }
                check(awaitExit(batch, 2000)) { "Desktop process did not exit" }
            }
        }
        batch.forEach { finished(it.process) }
    }
}
