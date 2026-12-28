package dev.linuxmobile.app.engine

import java.nio.file.Files

fun main() {
    val expected = mapOf(
        "debian" to setOf("openbox", "xfce4", "lxqt", "plasma", "phosh"),
        "kali" to setOf("openbox", "xfce4"),
        "fedora" to setOf("openbox", "xfce4", "lxqt"),
        "arch" to setOf("openbox", "xfce4", "lxqt"),
    )
    for ((name, supported) in expected) {
        for (desktop in expected.getValue("debian")) {
            val mode = if (desktop == "plasma") "plasma-mobile" else desktop
            val result = runCatching { RootfsCatalog.validate("$name-$desktop", mode) }
            check(result.isSuccess == (desktop in supported))
        }
    }
    check(runCatching { RootfsCatalog.validate("kali-openbox", "phosh") }.isFailure)
    val sample = Files.createTempFile("rootfs", ".sample").toFile()
    try {
        val entry = RootfsCatalog.Image(3, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        sample.writeText("abc")
        check(entry.matches(sample) {})
        check(runCatching { entry.matches(sample) { error("cancel") } }.isFailure)
        sample.writeText("abd")
        check(!entry.matches(sample) {})
        sample.writeText("ab")
        check(!entry.matches(sample) {})
    } finally {
        sample.delete()
    }
    println("Container matrix, wrong mode, digest, cancellation and truncation passed")
}
