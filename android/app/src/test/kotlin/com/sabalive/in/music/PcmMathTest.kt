package com.sabalive.`in`.music

import java.nio.FloatBuffer
import java.nio.ShortBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The sound maths behind the MS cloud music mixer (owner, 2026-11-09). Runs on the JVM: `./gradlew :app:testDebugUnitTest`. */
class PcmMathTest {

    @Test fun ringKeepsOrderAcrossTheWrapAndRefusesWhatDoesNotFit() {
        val ring = PcmRing(8)
        assertEquals(8, ring.free())
        assertEquals(6, ring.write(floatArrayOf(1f, 2f, 3f, 4f, 5f, 6f), 0, 6))
        val out = FloatArray(4)
        assertEquals(4, ring.read(out, 0, 4))
        assertArrayEquals(floatArrayOf(1f, 2f, 3f, 4f), out, 0f)
        // 2 left, 6 free: this write wraps around the end of the ring
        assertEquals(6, ring.write(floatArrayOf(7f, 8f, 9f, 10f, 11f, 12f, 13f), 0, 7), )
        assertEquals(0, ring.free())
        assertEquals(0, ring.write(floatArrayOf(99f), 0, 1))
        val rest = FloatArray(8)
        assertEquals(8, ring.read(rest, 0, 8))
        assertArrayEquals(floatArrayOf(5f, 6f, 7f, 8f, 9f, 10f, 11f, 12f), rest, 0f)
        assertEquals(0, ring.read(rest, 0, 8))
    }

    @Test fun ringClearDropsWhatWaits() {
        val ring = PcmRing(4)
        ring.write(floatArrayOf(1f, 2f, 3f), 0, 3)
        ring.clear()
        assertEquals(0, ring.available())
        assertEquals(4, ring.free())
    }

    @Test fun sameRateGivesBackTheSameSamples() {
        val r = LinearResampler(48000, 48000)
        val src = FloatArray(100) { it / 100f }
        val dst = FloatArray(r.maxOutput(100))
        val n = r.process(src, 100, dst)
        assertEquals("one sample is held back for its neighbour in the next chunk", 99, n)
        assertArrayEquals(src.copyOf(99), dst.copyOf(99), 1e-6f)
        // ... and it comes out first thing in the next chunk, so nothing is lost
        val next = FloatArray(10) { 100f + it }
        val out = FloatArray(r.maxOutput(10))
        assertEquals(10, r.process(next, 10, out))
        assertEquals(0.99f, out[0], 1e-6f)    // the last sample of the first chunk (src[99] = 0.99)
        assertEquals(100f, out[1], 1e-6f)     // then the new chunk's own first sample
    }

    @Test fun halvingTheRateHalvesTheCountAndKeepsARampStraight() {
        val r = LinearResampler(48000, 24000)
        val src = FloatArray(200) { it.toFloat() }     // a ramp: value = index
        val dst = FloatArray(r.maxOutput(200))
        val n = r.process(src, 200, dst)
        assertTrue("about 100 samples, got $n", n in 99..101)
        for (i in 1 until n) assertEquals(2f, dst[i] - dst[i - 1], 1e-4f)
    }

    @Test fun doublingTheRateDoublesTheCountAndInterpolates() {
        val r = LinearResampler(24000, 48000)
        val src = FloatArray(100) { it.toFloat() }
        val dst = FloatArray(r.maxOutput(100))
        val n = r.process(src, 100, dst)
        assertTrue("about 200 samples, got $n", n in 198..202)
        for (i in 1 until n) assertEquals(0.5f, dst[i] - dst[i - 1], 1e-4f)
    }

    @Test fun chunksJoinWithoutAJump() {
        // resampling a ramp in odd-sized chunks must give the same stream as in one go (no click at the seams)
        val src = FloatArray(1000) { it.toFloat() }
        val whole = LinearResampler(44100, 48000)
        val wholeOut = FloatArray(whole.maxOutput(1000))
        val wn = whole.process(src, 1000, wholeOut)

        val parts = LinearResampler(44100, 48000)
        val joined = ArrayList<Float>()
        var off = 0
        for (size in listOf(137, 300, 41, 522)) {
            val chunk = src.copyOfRange(off, off + size)
            val o = FloatArray(parts.maxOutput(size))
            val n = parts.process(chunk, size, o)
            for (i in 0 until n) joined.add(o[i])
            off += size
        }
        assertEquals(wn, joined.size)
        for (i in 0 until wn) assertEquals("sample $i", wholeOut[i], joined[i], 1e-3f)
    }

    @Test fun theMicrophoneBufferIsOneChannelOfNumFramesFloatsWhateverTheBandCount() {
        // 48 kHz: 3 bands, 480 frames, the library's buffer is 160 * 3 floats = 1920 bytes (the first version read "3 channels" and refused this)
        assertEquals(480, MicLayout.usableFrames(480, 160 * 3 * 4))
        // 32 kHz: 2 bands, 320 frames; 16 kHz: 1 band, 160 frames
        assertEquals(320, MicLayout.usableFrames(320, 160 * 2 * 4))
        assertEquals(160, MicLayout.usableFrames(160, 160 * 1 * 4))
        // a bigger buffer is fine (only the first numFrames floats are used); a smaller one, or no frames, is a layout we do not know
        assertEquals(480, MicLayout.usableFrames(480, 4096))
        assertEquals(-1, MicLayout.usableFrames(480, 480 * 2))
        assertEquals(-1, MicLayout.usableFrames(0, 1920))
    }

    @Test fun theRangeIsTheSixteenBitRangeNotMinusOneToOne() {
        assertEquals(32768f, MicLayout.RANGE, 0f)
    }

    @Test fun theSongIsMixedIntoTheExactBufferTheLibraryHandsOverAt48kHz() {
        // what ExternalAudioProcessingJni makes: a direct buffer of 160 * numBands floats (3 bands at 48 kHz = 1920 bytes) for 480 frames of ONE channel
        val bytes = java.nio.ByteBuffer.allocateDirect(160 * 3 * 4).order(java.nio.ByteOrder.nativeOrder())
        val floats = bytes.asFloatBuffer()
        for (i in 0 until 480) floats.put(i, 1000f)
        val frames = MicLayout.usableFrames(480, bytes.capacity())
        assertEquals(480, frames)
        val music = FloatArray(480) { 0.5f }
        assertTrue(Mixer.mixFloat(bytes.asFloatBuffer(), frames, 1, music, gain = 1f, scale = MicLayout.RANGE))
        val after = bytes.asFloatBuffer()
        for (i in 0 until 480) assertEquals(1000f + 0.5f * 32768f, after.get(i), 0.01f)
        assertEquals(480, after.capacity())                  // nothing beyond the 480 samples exists to be written
    }

    @Test fun mixAddsTheSongScaledAndNeverClipsPastTheRange() {
        val buf = FloatBuffer.allocate(8)                    // 2 channels x 4 frames, planar
        for (i in 0 until 8) buf.put(i, 1000f)
        val music = floatArrayOf(0.5f, -0.5f, 1.0f, 1.0f)
        assertTrue(Mixer.mixFloat(buf, 4, 2, music, gain = 0.5f, scale = 32768f))
        // 1000 + 0.5 * 0.5 * 32768 = 9192 ; 1000 - 8192 = -7192 ; 1000 + 16384 = 17384
        for (c in 0 until 2) {
            assertEquals(9192f, buf.get(c * 4), 0.01f)
            assertEquals(-7192f, buf.get(c * 4 + 1), 0.01f)
            assertEquals(17384f, buf.get(c * 4 + 2), 0.01f)
        }
        // a full-scale song on a loud microphone is held at the range, not wrapped
        for (i in 0 until 8) buf.put(i, 30000f)
        Mixer.mixFloat(buf, 4, 2, floatArrayOf(1f, 1f, 1f, 1f), gain = 1f, scale = 32768f)
        for (i in 0 until 8) assertEquals(32768f, buf.get(i), 0f)
    }

    @Test fun mixDoesNothingWhileTheScaleIsUnknownOrTheGainIsZero() {
        val buf = FloatBuffer.allocate(4)
        buf.put(0, 5f)
        assertFalse(Mixer.mixFloat(buf, 4, 1, floatArrayOf(1f, 1f, 1f, 1f), gain = 1f, scale = 0f))
        assertFalse(Mixer.mixFloat(buf, 4, 1, floatArrayOf(1f, 1f, 1f, 1f), gain = 0f, scale = 32768f))
        assertEquals(5f, buf.get(0), 0f)
    }

    @Test fun stereoFromTheDecoderBecomesOneAveragedChannel() {
        val pcm = ShortBuffer.wrap(shortArrayOf(1000, 3000, -2000, 2000, 32767, 32767))
        val out = FloatArray(8)
        val n = Mixer.toMonoFloat(pcm, 2, out)
        assertEquals(3, n)
        assertEquals(2000f / 32768f, out[0], 1e-6f)
        assertEquals(0f, out[1], 1e-6f)
        assertEquals(32767f / 32768f, out[2], 1e-6f)
        assertEquals(0, pcm.remaining())
    }
}
