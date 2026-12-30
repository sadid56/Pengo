package dev.linuxmobile.app.engine

import org.apache.commons.compress.archivers.tar.TarArchiveInputStream
import org.apache.commons.compress.archivers.tar.TarConstants
import java.io.File
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.StandardOpenOption.CREATE_NEW
import java.nio.file.StandardOpenOption.WRITE
import java.util.zip.GZIPInputStream

internal object RootfsArchive {
    fun sizeBytes(file: File): Long {
        val path = file.toPath()
        if (!Files.exists(path, NOFOLLOW_LINKS)) return 0L
        if (Files.isSymbolicLink(path)) return 0L
        if (Files.isDirectory(path, NOFOLLOW_LINKS)) {
            var total = 0L
            runCatching {
                Files.newDirectoryStream(path).use { children ->
                    children.forEach { total += sizeBytes(it.toFile()) }
                }
            }
            return total
        }
        return runCatching { Files.size(path) }.getOrDefault(0L)
    }

    // Do not use File.deleteRecursively here: guest directories contain symlinks.
    fun delete(file: File, onBytesDeleted: ((Long) -> Unit)? = null) {
        val path = file.toPath()
        if (Files.isDirectory(path, NOFOLLOW_LINKS)) {
            Files.newDirectoryStream(path).use { children ->
                children.forEach { delete(it.toFile(), onBytesDeleted) }
            }
        }
        val bytes = if (onBytesDeleted != null &&
            Files.isRegularFile(path, NOFOLLOW_LINKS)
        ) {
            runCatching { Files.size(path) }.getOrDefault(0L)
        } else {
            0L
        }
        Files.deleteIfExists(path)
        if (bytes > 0L && onBytesDeleted != null) {
            onBytesDeleted(bytes)
        }
    }

    // Only relative member names. Absolute symlink *values* are guest paths
    // and are never traversed by the extractor.
    fun member(root: File, name: String): File {
        require(!name.startsWith('/') && name.length <= 4096)
        val parts = name.split('/').filter { it.isNotEmpty() && it != "." }
        require(parts.size <= 128 && ".." !in parts)
        var file = root
        for (part in parts) {
            file = File(file, part)
            check(!Files.isSymbolicLink(file.toPath())) { "Linked archive path: $name" }
        }
        return file
    }

    fun unpack(input: InputStream, root: File, limit: Long, tick: (Long) -> Unit) {
        require(!Files.isSymbolicLink(root.toPath()) && root.list()?.isEmpty() == true)
        val buf = ByteArray(128 * 1024)
        var total = 0L
        var count = 0
        TarArchiveInputStream(GZIPInputStream(input, buf.size)).use { tar ->
            while (true) {
                val entry = tar.nextEntry ?: break
                require(++count <= 750000 && entry.isCheckSumOK && !entry.isSparse)
                val file = member(root, entry.name)
                if (file == root) {
                    require(entry.isDirectory)
                    continue
                }
                tick(total)
                val path = file.toPath()
                Files.createDirectories(path.parent)
                when {
                    entry.isSymbolicLink -> {
                        require(entry.linkName.isNotEmpty())
                        Files.createSymbolicLink(path, File(entry.linkName).toPath())
                    }
                    entry.isLink -> {
                        val target = member(root, entry.linkName).toPath()
                        require(Files.isRegularFile(target, NOFOLLOW_LINKS))
                        try {
                            Files.createLink(path, target)
                        } catch (denied: java.nio.file.FileSystemException) {
                            // Android policies can prohibit hard links even within private storage.
                            if (Files.exists(path, NOFOLLOW_LINKS)) throw denied
                            val bytes = Files.size(target)
                            require(bytes in 0..(limit - total)) { "Image exceeds installed size limit" }
                            Files.newInputStream(target, NOFOLLOW_LINKS).use { src ->
                                Files.newOutputStream(path, CREATE_NEW, WRITE).use { dst ->
                                    check(src.copyTo(dst, buf.size) == bytes)
                                }
                            }
                            if (Files.isExecutable(target)) check(file.setExecutable(true, true))
                            total += bytes
                            tick(total)
                        }
                    }
                    entry.isDirectory -> Files.createDirectories(path)
                    entry.linkFlag == TarConstants.LF_NORMAL || entry.linkFlag == TarConstants.LF_OLDNORM -> {
                        require(entry.size in 0..(limit - total)) { "Image exceeds installed size limit" }
                        Files.newOutputStream(path, CREATE_NEW, WRITE).use { out ->
                            var remaining = entry.size
                            while (remaining > 0) {
                                val n = tar.read(buf, 0, minOf(remaining, buf.size.toLong()).toInt())
                                check(n > 0) { "Truncated image" }
                                out.write(buf, 0, n)
                                remaining -= n
                                total += n
                                tick(total)
                            }
                        }
                        // All guest processes run under the Android app UID.
                        if (entry.mode and 73 != 0) check(file.setExecutable(true, true))
                    }
                    else -> error("Unsupported archive member")
                }
            }
        }
    }
}
