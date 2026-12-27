package dev.linuxmobile.app.engine

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.SystemClock
import android.system.Os
import android.system.OsConstants
import android.system.StructPollfd
import java.io.File

/** Drain the session's PulseAudio pipe without blocking teardown on an idle sink. */
internal object PhoshAudio {
    fun play(pipe: File, active: () -> Boolean) {
        try {
            val deadline = SystemClock.elapsedRealtime() + 30000
            while (active() && !pipe.exists() && SystemClock.elapsedRealtime() < deadline) {
                Thread.sleep(100)
            }
            if (!active()) return
            check(pipe.exists()) { "PulseAudio did not create the audio pipe" }
            val fd = Os.open(pipe.path, OsConstants.O_RDONLY or OsConstants.O_NONBLOCK or
                OsConstants.O_NOFOLLOW or OsConstants.O_CLOEXEC, 0)
            try {
                check(OsConstants.S_ISFIFO(Os.fstat(fd).st_mode))
                val poll = arrayOf(StructPollfd().also {
                    it.fd = fd
                    it.events = OsConstants.POLLIN.toShort()
                })
                val player = AudioTrack.Builder()
                    .setAudioAttributes(AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA).build())
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(48000)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO).build())
                    .setBufferSizeInBytes(maxOf(16384, AudioTrack.getMinBufferSize(
                        48000, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT)))
                    .build()
                try {
                    val pcm = ByteArray(3840)
                    LogBus.log("[audio] Phosh output connected to Android")
                    while (active()) {
                        if (Os.poll(poll, 300) == 0) {
                            if (player.playState == AudioTrack.PLAYSTATE_PLAYING) player.pause()
                            continue
                        }
                        if (poll[0].revents.toInt() and OsConstants.POLLIN == 0) break
                        val size = Os.read(fd, pcm, 0, pcm.size)
                        if (size <= 0) break
                        if (player.playState != AudioTrack.PLAYSTATE_PLAYING) player.play()
                        var offset = 0
                        while (offset < size && active()) {
                            val n = player.write(pcm, offset, size - offset)
                            check(n > 0) { "AudioTrack write failed ($n)" }
                            offset += n
                        }
                    }
                } finally {
                    player.release()
                }
            } finally {
                Os.close(fd)
            }
        } catch (e: Exception) {
            if (active()) LogBus.log("[audio] ${e.message}")
        } finally {
            pipe.delete()
        }
    }
}
