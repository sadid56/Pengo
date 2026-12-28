package dev.linuxmobile.app.engine

import android.content.Context
import java.io.File

internal object RuntimePaths {
    fun directory(context: Context, id: String, leaf: String): File {
        RootfsCatalog.validate(id)
        val dir = RootfsArchive.member(context.filesDir, "runtime/$id/$leaf")
        check(dir.isDirectory || dir.mkdirs() || dir.isDirectory) { "Cannot create runtime folder" }
        return dir
    }

    fun displayTmp(context: Context): File {
        val id = context.getSharedPreferences("desktop", 0).getString("bootDistro", null)
        return if (id != null && runCatching { RootfsCatalog.validate(id) }.isSuccess) {
            directory(context, id, "tmp")
        } else context.cacheDir.resolve("display")
    }
}
