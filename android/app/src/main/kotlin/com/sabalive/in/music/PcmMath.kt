package com.sabalive.`in`.music

import java.nio.FloatBuffer
import java.nio.ShortBuffer

/**
 * The pure sound maths of the MS cloud music mixer (no Android classes, so a plain JVM unit test can check it: android/app/src/test).
 *
 * Why this exists: Agora mixes a song into the microphone for us; the MS cloud server does not. The phone decodes the song itself ([MusicMixer]) and adds it to the
 * outgoing microphone audio, 10 ms at a time, on the audio thread. Everything on that thread must be fast and must never wait, so the song travels through a
 * lock-free ring ([PcmRing]) filled by a decoder thread.
 */

/** A single-producer / single-consumer ring of mono float samples. The decoder thread writes, the audio thread reads; neither ever blocks. */
class PcmRing(val capacity: Int) {
    private val data = FloatArray(capacity)
    @Volatile private var head = 0L   // samples ever written
    @Volatile private var tail = 0L   // samples ever read

    fun available(): Int = (head - tail).toInt()
    fun free(): Int = capacity - available()

    /** Writes as many of the [len] samples as fit; returns how many were written. */
    fun write(src: FloatArray, off: Int, len: Int): Int {
        val n = minOf(len, free())
        var h = head
        for (i in 0 until n) {
            data[(h % capacity).toInt()] = src[off + i]
            h++
        }
        head = h
        return n
    }

    /** Reads up to [len] samples; returns how many were read. */
    fun read(dst: FloatArray, off: Int, len: Int): Int {
        val n = minOf(len, available())
        var t = tail
        for (i in 0 until n) {
            dst[off + i] = data[(t % capacity).toInt()]
            t++
        }
        tail = t
        return n
    }

    /** Drops everything that is waiting. Call it only while the writer is stopped. */
    fun clear() {
        tail = head
    }
}

/** Linear-interpolation resampler for one mono stream, chunk after chunk (the last sample of a chunk is carried into the next, so there is no click between chunks). */
class LinearResampler(private val srcRate: Int, private val dstRate: Int) {
    private val step = srcRate.toDouble() / dstRate.toDouble()
    private var pos = 1.0       // where the next output sample falls, counted in the virtual array [previous chunk's last sample, this chunk...]
    private var prev = 0f

    /** The most output samples [process] can make from [n] input samples. */
    fun maxOutput(n: Int): Int = Math.ceil(n / step).toInt() + 2

    /**
     * Resamples the first [n] samples of [src] into [dst] (at least [maxOutput] long); returns how many samples were made. The stream runs ONE input sample behind (the
     * newest sample waits for its neighbour in the next chunk), so the first call makes one sample fewer than a straight copy would.
     */
    fun process(src: FloatArray, n: Int, dst: FloatArray): Int {
        if (n <= 0) return 0
        var out = 0
        while (true) {
            val i = pos.toInt()
            if (i + 1 > n) break
            val frac = (pos - i).toFloat()
            val a = if (i == 0) prev else src[i - 1]
            val b = src[i]
            dst[out++] = a + (b - a) * frac
            pos += step
        }
        pos -= n
        prev = src[n - 1]
        return out
    }
}

/**
 * What the microphone hook hands over (the library's own source, webrtc-sdk `ExternalAudioProcessor::Process`): ONE channel (the first) of the full-band 10 ms as [numFrames]
 * floats in the range of a 16-bit integer, in a direct buffer that is `160 * numBands` floats long (which equals [numFrames] at the rates WebRTC processes at: 16, 32, 48 kHz).
 * `numBands` is the count of frequency bands used inside WebRTC, never a channel count.
 */
object MicLayout {
    /** The largest absolute value of a sample: WebRTC's float audio uses the 16-bit integer range, not -1..1. */
    const val RANGE = 32768f

    /** How many samples of the first channel the buffer holds for this 10 ms, or -1 when it is too small to hold [numFrames] floats (a layout this code does not know). */
    fun usableFrames(numFrames: Int, capacityBytes: Int): Int = if (numFrames > 0 && capacityBytes >= numFrames * 4) numFrames else -1
}

object Mixer {
    /**
     * Adds [music] (mono, -1..1) to every channel of a planar float buffer ([channels] blocks of [frames] samples), times [gain] and [scale], never beyond +-[scale].
     * [scale] 0 does nothing. Returns false when nothing was mixed.
     */
    fun mixFloat(buf: FloatBuffer, frames: Int, channels: Int, music: FloatArray, gain: Float, scale: Float): Boolean {
        if (scale <= 0f || gain <= 0f) return false
        for (c in 0 until channels) {
            val base = c * frames
            for (i in 0 until frames) {
                val v = buf.get(base + i) + music[i] * gain * scale
                buf.put(base + i, if (v > scale) scale else if (v < -scale) -scale else v)
            }
        }
        return true
    }

    /** One interleaved block of 16-bit PCM from the decoder -> mono floats in -1..1 (the channels averaged). Returns the number of mono samples. */
    fun toMonoFloat(pcm: ShortBuffer, channels: Int, out: FloatArray): Int {
        val frames = minOf(pcm.remaining() / channels, out.size)
        var p = pcm.position()
        for (i in 0 until frames) {
            var sum = 0
            for (c in 0 until channels) sum += pcm.get(p + c).toInt()
            out[i] = sum / (channels * 32768f)
            p += channels
        }
        pcm.position(p)
        return frames
    }
}
