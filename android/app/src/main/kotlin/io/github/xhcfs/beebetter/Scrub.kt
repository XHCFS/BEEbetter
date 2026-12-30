package io.github.xhcfs.beebetter

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Process
import java.io.RandomAccessFile
import java.nio.ByteOrder
import java.nio.ShortBuffer
import java.nio.channels.FileChannel
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Plays a joined draft the way a hand turns it, slower, faster or backwards, like a finger on a record. */
class Scrub(val path: String, start: Double) : Thread("scrub") {
    /** The second under the needle. */
    @Volatile var at = start

    @Volatile var held = true

    // where the sound is, in samples, and how many of them pass in a second
    private var needle = start * RATE
    private var speed = 0.0

    override fun run() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        // without sound the disc still turns
        try {
            val sound = RandomAccessFile(path, "r").use {
                it.channel.map(FileChannel.MapMode.READ_ONLY, HEADER, it.length() - HEADER)
            }.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            // the phone's own rate is the only one it plays without a delay
            val rate = AudioTrack.getNativeOutputSampleRate(AudioManager.STREAM_MUSIC)
            val mono = AudioFormat.CHANNEL_OUT_MONO
            val pcm = AudioFormat.ENCODING_PCM_16BIT
            val track = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setChannelMask(mono).setEncoding(pcm).build())
                .setBufferSizeInBytes(AudioTrack.getMinBufferSize(rate, mono, pcm))
                .apply { if (Build.VERSION.SDK_INT >= 26) setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY) }
                .build()
            try {
                track.play()
                val out = ShortArray(rate / 200)
                do turn(sound, out, rate) while (held && track.write(out, 0, out.size) == out.size)
            } finally {
                track.release()
            }
        } catch (_: Exception) {
        }
    }

    /** Fills [out] with what passes the needle while it catches up with the hand. */
    fun turn(sound: ShortBuffer, out: ShortArray, rate: Int) {
        val from = speed
        // a spring without a bounce, so uneven touches still sound even
        speed += ((at * RATE - needle) * PULL * PULL - 2 * PULL * speed) * out.size / rate
        for (i in out.indices) {
            val now = from + (speed - from) * i / out.size
            needle += now / rate
            val k = needle.toInt()
            if (needle < 0 || k + 1 >= sound.limit()) {
                out[i] = 0
                continue
            }
            val value = sound[k] + (sound[k + 1] - sound[k]) * (needle - k)
            // silent at rest, and quieter the faster it flies by
            val pace = abs(now) / RATE
            out[i] = (value * min(1.0, 2 * pace) * min(1.0, 3 / max(pace, 1e-3))).toInt().toShort()
        }
    }

    private companion object {
        const val RATE = 16000
        const val HEADER = 44L
        const val PULL = 60.0
    }
}
