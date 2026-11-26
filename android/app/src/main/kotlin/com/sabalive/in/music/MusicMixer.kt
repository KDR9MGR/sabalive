package com.sabalive.`in`.music

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.util.Log
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Plays a song from the phone into a live on MS cloud (owner, 2026-11-09).
 *
 * THE IDEA. Agora mixes a song into the microphone for us; the MS cloud server does not. flutter_webrtc lets app code see the microphone audio after WebRTC has cleaned it
 * ([AudioProcessingAdapter.ExternalAudioFrameProcessing.process], 10 ms at a time, on the audio thread). This class adds the song to that audio, so everybody in the room hears it
 * with the host's voice. A decoder thread turns the song (MediaExtractor + MediaCodec: mp3, aac, m4a, ogg, flac, wav ...) into mono samples at the microphone's rate and fills a
 * lock-free ring ([PcmRing]); the audio thread takes 10 ms from the ring, adds it ([Mixer]) and never waits.
 *
 * THE BUFFER (read from the library's source, webrtc-sdk `external_audio_processor.cc` + `audio_processing_impl.cc`, 2026-11-18; the first version of this class guessed it wrong, took
 * `numBands` for the channel count and so refused every 48 kHz phone as an "unsupported microphone buffer": nothing was ever mixed): the hook runs after echo cancellation and noise
 * suppression have finished and the frequency bands were merged back, and hands over ONE channel (the first) of the full-band 10 ms as `numFrames` floats in the range of a 16-bit
 * integer (about -32768..32767). `numBands` is the number of frequency bands WebRTC used inside (1, 2 or 3 at 16 / 32 / 48 kHz), NOT a channel count. The rate is `numFrames * 100`.
 * The facts found are reported to the app ([diag]) and shown in the music sheet.
 *
 * "Only I can hear it" plays the song on this phone's speaker (AudioTrack) and sends nothing into the live. Muting the microphone mutes the song (it rides the same audio), as on Agora.
 *
 * Nothing here can crash the live: every failure becomes a state sent to the app, and the audio thread code only does array work.
 */
class MusicMixer(
    /** Tells the app how the song is doing: state = playing / paused / stopped / completed / failed, reason = cannotOpen / noMic / null. Called from any thread. */
    private val emit: (state: String, reason: String?) -> Unit,
    /** A line of facts about the sound, for the music sheet and the crash log. Called from any thread. */
    private val diag: (String) -> Unit,
) : AudioProcessingAdapter.ExternalAudioFrameProcessing {

    @Volatile private var generation = 0          // which song: events and writes of an older decoder are ignored
    @Volatile private var stopRequested = false
    @Volatile private var mixing = false          // a song is on its way INTO the live (not only-me)
    @Volatile private var paused = false
    @Volatile private var decoderDone = false
    @Volatile private var completedSent = false
    @Volatile private var targetGain = 0f
    @Volatile private var captureRate = 0
    @Volatile private var ring = PcmRing(RING_CAPACITY)
    private var curGain = 0f                       // audio thread only
    private var block = FloatArray(1024)           // audio thread only: the next 10 ms of the song
    private var lastDiag = ""
    private var unsupportedReported = false
    private var thread: Thread? = null
    @Volatile private var track: AudioTrack? = null

    // --- control, called from the app's main thread -------------------------------------------------------------------------------------------------

    @Synchronized
    fun start(path: String, onlyMe: Boolean, volumePct: Int) {
        stopInternal()
        generation++
        val gen = generation
        stopRequested = false
        paused = false
        decoderDone = false
        completedSent = false
        unsupportedReported = false
        lastDiag = ""
        curGain = 0f
        setVolume(volumePct)
        ring = PcmRing(RING_CAPACITY)
        mixing = !onlyMe
        thread = Thread({ runDecoder(path, onlyMe, gen) }, "saba-music").also {
            it.isDaemon = true
            it.start()
        }
    }

    fun pause() {
        paused = true
        try { track?.pause() } catch (_: Throwable) {}
        emit("paused", null)
    }

    fun resume() {
        paused = false
        try { track?.play() } catch (_: Throwable) {}
        emit("playing", null)
    }

    @Synchronized
    fun stop() {
        stopInternal()
        emit("stopped", null)
    }

    fun setVolume(pct: Int) {
        val v = pct.coerceIn(0, 100) / 100f
        targetGain = v * BASE_GAIN
        try { track?.setVolume(v) } catch (_: Throwable) {}
    }

    private fun stopInternal() {
        generation++            // the old decoder's events are over from here on
        stopRequested = true
        mixing = false
        val t = thread
        thread = null
        t?.interrupt()
        try { t?.join(400) } catch (_: InterruptedException) {}
        releaseTrack()
        ring.clear()
    }

    private fun releaseTrack() {
        val t = track ?: return
        track = null
        try { t.pause(); t.flush() } catch (_: Throwable) {}
        try { t.release() } catch (_: Throwable) {}
    }

    // --- the audio thread -----------------------------------------------------------------------------------------------------------------------------

    override fun initialize(sampleRateHz: Int, numChannels: Int) {
        captureRate = sampleRateHz
    }

    override fun reset(newRate: Int) {
        captureRate = newRate
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        if (numFrames <= 0) return
        captureRate = numFrames * 100                       // WebRTC hands over 10 ms at a time
        if (!mixing || paused) return
        try {
            val bb = buffer.duplicate().order(ByteOrder.nativeOrder())
            bb.clear()
            if (MicLayout.usableFrames(numFrames, bb.capacity()) < 0) {
                if (!unsupportedReported) {
                    unsupportedReported = true
                    diag("unsupported microphone buffer: $numBands bands x $numFrames frames, ${bb.capacity()} bytes")
                    emit("failed", "noMic")
                }
                return
            }
            report("${numFrames * 100} Hz, mono float, 16-bit range, $numBands bands")
            if (block.size < numFrames) block = FloatArray(numFrames)
            val r = ring
            val got = r.read(block, 0, numFrames)
            if (got < numFrames) java.util.Arrays.fill(block, got, numFrames, 0f)
            if (got == 0 && decoderDone) {
                if (!completedSent) {
                    completedSent = true
                    emit("completed", null)
                }
                return
            }
            // the volume, with a short slide so that a change or a start never clicks
            val target = targetGain
            var g = curGain
            for (i in 0 until numFrames) {
                g += (target - g) * 0.002f
                block[i] *= g
            }
            curGain = g
            Mixer.mixFloat(bb.asFloatBuffer(), numFrames, 1, block, 1f, MicLayout.RANGE)
        } catch (t: Throwable) {
            Log.w(TAG, "mix failed: $t")
        }
    }

    /** Sends the line of facts when it changes (a rate change, rarely). */
    private fun report(text: String) {
        if (text == lastDiag) return
        lastDiag = text
        diag(text)
    }

    // --- the decoder thread -----------------------------------------------------------------------------------------------------------------------------

    private fun alive(gen: Int) = !stopRequested && gen == generation

    private fun runDecoder(path: String, onlyMe: Boolean, gen: Int) {
        var extractor: MediaExtractor? = null
        var codec: MediaCodec? = null
        try {
            extractor = MediaExtractor().apply { setDataSource(path) }
            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if ((f.getString(MediaFormat.KEY_MIME) ?: "").startsWith("audio/")) {
                    trackIndex = i
                    format = f
                    break
                }
            }
            val mime = format?.getString(MediaFormat.KEY_MIME)
            if (trackIndex < 0 || format == null || mime == null) {
                fail(gen, "cannotOpen", "no audio track in the file")
                return
            }
            extractor.selectTrack(trackIndex)
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            var srcRate = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) format.getInteger(MediaFormat.KEY_SAMPLE_RATE) else 44100
            var srcChannels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 2
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var announced = false
            val mono = FloatArray(MAX_BLOCK)
            var resampler: LinearResampler? = null
            var resamplerKey = 0L
            var resOut = FloatArray(0)

            while (alive(gen)) {
                if (!inputDone) {
                    val inIdx = codec.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        val inBuf = codec.getInputBuffer(inIdx)
                        val n = if (inBuf == null) -1 else extractor.readSampleData(inBuf, 0)
                        if (n < 0) {
                            codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIdx, 0, n, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val outIdx = codec.dequeueOutputBuffer(info, 10_000)
                if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val of = codec.outputFormat
                    if (of.containsKey(MediaFormat.KEY_SAMPLE_RATE)) srcRate = of.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    if (of.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) srcChannels = of.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    if (of.containsKey(MediaFormat.KEY_PCM_ENCODING) && of.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT) {
                        fail(gen, "cannotOpen", "this file decodes to float PCM, which is not supported")
                        return
                    }
                    continue
                }
                if (outIdx < 0) continue
                val out = codec.getOutputBuffer(outIdx)
                val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                if (out != null && info.size > 0) {
                    out.position(info.offset)
                    out.limit(info.offset + info.size)
                    out.order(ByteOrder.nativeOrder())
                    if (srcChannels < 1 || srcChannels > 2) {
                        codec.releaseOutputBuffer(outIdx, false)
                        fail(gen, "cannotOpen", "$srcChannels channels are not supported")
                        return
                    }
                    if (onlyMe) {
                        if (!playLocally(out, info.size, srcRate, srcChannels, gen)) {
                            codec.releaseOutputBuffer(outIdx, false)
                            return
                        }
                    } else {
                        // wait until the microphone path has told its rate (it only does so while the microphone is live)
                        var waited = 0
                        while (captureRate == 0 && alive(gen)) {
                            Thread.sleep(20)
                            waited += 20
                            if (waited > NO_MIC_AFTER_MS) {
                                codec.releaseOutputBuffer(outIdx, false)
                                fail(gen, "noMic", "no microphone audio: is the microphone on?")
                                return
                            }
                        }
                        val dstRate = captureRate
                        val key = srcRate.toLong() * 1_000_000L + dstRate
                        if (resampler == null || key != resamplerKey) {
                            resampler = LinearResampler(srcRate, dstRate)
                            resamplerKey = key
                            resOut = FloatArray(resampler.maxOutput(MAX_BLOCK))
                        }
                        val pcm = out.asShortBuffer()
                        while (pcm.hasRemaining() && alive(gen)) {
                            val n = Mixer.toMonoFloat(pcm, srcChannels, mono)
                            if (n <= 0) break
                            val m = resampler.process(mono, n, resOut)
                            var written = 0
                            while (written < m && alive(gen)) {
                                val w = ring.write(resOut, written, m - written)
                                if (w == 0) Thread.sleep(5) else written += w
                            }
                        }
                    }
                    if (!announced && alive(gen)) {
                        announced = true
                        emitFor(gen, "playing", null)
                    }
                }
                codec.releaseOutputBuffer(outIdx, false)
                if (eos) break
            }
            if (!alive(gen)) return
            decoderDone = true
            if (onlyMe) {
                try {
                    track?.stop()   // in stream mode the rest of what was written still plays
                } catch (_: Throwable) {}
                // the song is over when the track has played what it was given
                var waited = 0
                while (alive(gen) && track?.playState == AudioTrack.PLAYSTATE_PLAYING && waited < 3000) {
                    Thread.sleep(50)
                    waited += 50
                }
                if (alive(gen)) emitFor(gen, "completed", null)
            }
            // in the mixed case the audio thread says "completed" once the ring has run dry
        } catch (e: InterruptedException) {
            // stopped on purpose
        } catch (t: Throwable) {
            Log.w(TAG, "decoder failed: $t")
            fail(gen, "cannotOpen", t.toString())
        } finally {
            try { codec?.stop() } catch (_: Throwable) {}
            try { codec?.release() } catch (_: Throwable) {}
            try { extractor?.release() } catch (_: Throwable) {}
        }
    }

    /** "Only I can hear it": writes the decoded 16-bit sound straight to this phone's speaker. Returns false when it could not. */
    private fun playLocally(out: ByteBuffer, size: Int, rate: Int, channels: Int, gen: Int): Boolean {
        var t = track
        if (t == null) {
            val mask = if (channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO
            val min = AudioTrack.getMinBufferSize(rate, mask, AudioFormat.ENCODING_PCM_16BIT)
            t = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setChannelMask(mask).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                .setBufferSizeInBytes(maxOf(min, rate * channels))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
            t.setVolume((targetGain / BASE_GAIN).coerceIn(0f, 1f))
            if (!paused) t.play()
            track = t
        }
        var left = size
        while (left > 0 && alive(gen)) {
            val n = t.write(out, left, AudioTrack.WRITE_BLOCKING)
            if (n < 0) {
                fail(gen, "cannotOpen", "speaker write failed ($n)")
                return false
            }
            left -= n
        }
        return true
    }

    private fun emitFor(gen: Int, state: String, reason: String?) {
        if (gen == generation) emit(state, reason)
    }

    private fun fail(gen: Int, reason: String, why: String) {
        if (gen != generation) return
        Log.w(TAG, "music: $why")
        diag(why)
        mixing = false
        emit("failed", reason)
    }

    companion object {
        private const val TAG = "SabaMusic"
        /** Three seconds of mono sound at 48 kHz: enough that the decoder never starves the audio thread, small enough to start fast. */
        private const val RING_CAPACITY = 48000 * 3
        /** The largest block of mono samples taken from the decoder at once. */
        private const val MAX_BLOCK = 32768
        /** How long a song waits for the microphone path to start before it says so. */
        private const val NO_MIC_AFTER_MS = 4000
        /** The loudest the song is made at "100 percent" (the slider's default is 60), against the full range of the microphone audio. */
        private const val BASE_GAIN = 0.6f
    }
}
