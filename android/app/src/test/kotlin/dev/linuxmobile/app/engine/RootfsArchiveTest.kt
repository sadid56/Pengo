package dev.linuxmobile.app.engine

import org.apache.commons.compress.archivers.tar.TarArchiveEntry
import org.apache.commons.compress.archivers.tar.TarArchiveOutputStream
import org.apache.commons.compress.archivers.tar.TarConstants
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.util.zip.GZIPOutputStream

class RootfsArchiveTest {
    @get:Rule val temp = TemporaryFolder()

    private fun extract(vararg members: TarArchiveEntry) {
        val bytes = ByteArrayOutputStream()
        TarArchiveOutputStream(GZIPOutputStream(bytes)).use { stream ->
            stream.setLongFileMode(TarArchiveOutputStream.LONGFILE_POSIX)
            for (entry in members) {
                stream.putArchiveEntry(entry)
                stream.write(ByteArray(entry.size.toInt()))
                stream.closeArchiveEntry()
            }
        }
        RootfsArchive.unpack(bytes.toByteArray().inputStream(), temp.newFolder("image"), 8) {}
    }

    @Test fun preservesExecutablesAndLinks() {
        val name = "usr/bin/" + "x".repeat(120)
        extract(TarArchiveEntry(name).apply { size = 8; mode = 493 },
            TarArchiveEntry("alias", TarConstants.LF_LINK).apply { linkName = name },
            TarArchiveEntry("bin", TarConstants.LF_SYMLINK).apply { linkName = "usr/bin" })
        val image = temp.root.resolve("image")
        assertTrue(image.resolve("alias").canExecute())
        assertEquals(8L, image.resolve(name.removePrefix("usr/")).length())
    }

    @Test fun neverTraversesGuestLinks() {
        val outside = temp.newFile("keep")
        assertThrows(IllegalStateException::class.java) {
            extract(TarArchiveEntry("link", TarConstants.LF_SYMLINK).apply { linkName = ".." },
                TarArchiveEntry("link/escaped"))
        }
        RootfsArchive.delete(temp.root.resolve("image"))
        assertTrue(outside.exists())
        assertFalse(temp.root.resolve("escaped").exists())
    }

    @Test fun rejectsParentTraversal() {
        assertThrows(IllegalArgumentException::class.java) { extract(TarArchiveEntry("../escaped")) }
    }

    @Test fun enforcesCumulativeSize() {
        assertThrows(IllegalArgumentException::class.java) {
            extract(TarArchiveEntry("a").apply { size = 6 }, TarArchiveEntry("b").apply { size = 3 })
        }
    }
}
