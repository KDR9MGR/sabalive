package com.sabalive.`in`.ar

import android.content.Context
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import com.google.mediapipe.framework.image.ByteBufferImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarkerResult
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** What the tracker saw in one small picture: the landmarks (x, y, z each, 0..1 across the picture) or null when there was no face. */
internal class FaceTrack(val landmarks: FloatArray?, val expression: Expression, val tookMillis: Long)

/**
 * Finds the face in the small pictures the camera pass hands over (MediaPipe Face Landmarker: 478 landmarks and 52 expression scores) on a thread of its own, so the
 * camera never waits for it. It takes one picture at a time: [submit] says no while the last one is still being looked at, and the caller simply skips that frame.
 *
 * Everything fails open: a model that will not load, or any error while looking, leaves [failed] set and the filters simply draw nothing.
 */
internal class ArFaceTracker(private val context: Context) {
    private val thread = HandlerThread("SabaFace").apply { start() }
    private val handler = Handler(thread.looper)
    private val busy = AtomicBoolean(false)
    private val latest = AtomicReference<FaceTrack?>()
    private var landmarker: FaceLandmarker? = null
    private var lastTimestamp = 0L
    private var errors = 0

    /** Why the tracker cannot work (null while it can); read from any thread. */
    @Volatile var failed: String? = null
        private set

    /** True once the model has loaded and a picture has been looked at. */
    @Volatile var ready = false
        private set

    val isBusy: Boolean get() = busy.get()

    /** Takes the newest result (once), or null when there is nothing new. */
    fun take(): FaceTrack? = latest.getAndSet(null)

    /**
     * Looks at [pixels] (RGBA, top row first, [width] x [height], a DIRECT buffer that must not be touched until [isBusy] is false again). False when the tracker is busy or
     * has failed.
     */
    fun submit(pixels: ByteBuffer, width: Int, height: Int, timestampMillis: Long): Boolean {
        if (failed != null || !busy.compareAndSet(false, true)) return false
        handler.post {
            try {
                look(pixels, width, height, timestampMillis)
            } catch (t: Throwable) {
                errors++
                Log.w(TAG, "face tracking error ($errors): $t")
                if (errors >= 5) failed = "face tracking stopped: ${t.javaClass.simpleName}"
            } finally {
                busy.set(false)
            }
        }
        return true
    }

    private fun look(pixels: ByteBuffer, width: Int, height: Int, timestampMillis: Long) {
        val lm = landmarker ?: create().also { landmarker = it }
        val started = System.nanoTime()
        pixels.position(0)
        val image = ByteBufferImageBuilder(pixels, width, height, MPImage.IMAGE_FORMAT_RGBA).build()
        // the timestamps of the video mode must go up
        val ts = if (timestampMillis > lastTimestamp) timestampMillis else lastTimestamp + 1
        lastTimestamp = ts
        val result = try {
            lm.detectForVideo(image, ts)
        } finally {
            image.close()
        }
        ready = true
        latest.set(read(result, (System.nanoTime() - started) / 1_000_000))
    }

    private fun create(): FaceLandmarker {
        try {
            val base = BaseOptions.builder().setModelAssetPath("ar/face_landmarker.task").build()
            val options = FaceLandmarker.FaceLandmarkerOptions.builder()
                .setBaseOptions(base)
                .setRunningMode(RunningMode.VIDEO)
                .setNumFaces(1)
                .setMinFaceDetectionConfidence(0.4f)
                .setMinFacePresenceConfidence(0.4f)
                .setMinTrackingConfidence(0.4f)
                .setOutputFaceBlendshapes(true)
                .build()
            return FaceLandmarker.createFromOptions(context, options)
        } catch (t: Throwable) {
            failed = "the face model did not load: ${t.javaClass.simpleName}"
            Log.w(TAG, "face model failed to load: $t")
            throw t
        }
    }

    private fun read(result: FaceLandmarkerResult, tookMillis: Long): FaceTrack {
        val faces = result.faceLandmarks()
        if (faces.isEmpty()) return FaceTrack(null, Expression(), tookMillis)
        val points = faces[0]
        val lm = FloatArray(points.size * 3)
        for ((i, p) in points.withIndex()) {
            lm[i * 3] = p.x()
            lm[i * 3 + 1] = p.y()
            lm[i * 3 + 2] = p.z()
        }
        var smileL = 0f; var smileR = 0f; var pucker = 0f; var funnel = 0f; var jaw = 0f; var blinkL = 0f; var blinkR = 0f
        val shapes = result.faceBlendshapes()
        if (shapes.isPresent && shapes.get().isNotEmpty()) {
            for (c in shapes.get()[0]) {
                when (c.categoryName()) {
                    "mouthSmileLeft" -> smileL = c.score()
                    "mouthSmileRight" -> smileR = c.score()
                    "mouthPucker" -> pucker = c.score()
                    "mouthFunnel" -> funnel = c.score()
                    "jawOpen" -> jaw = c.score()
                    "eyeBlinkLeft" -> blinkL = c.score()
                    "eyeBlinkRight" -> blinkR = c.score()
                }
            }
        }
        return FaceTrack(lm, Expression((smileL + smileR) / 2f, pucker, funnel, jaw, (blinkL + blinkR) / 2f), tookMillis)
    }

    /** Frees the model and stops the thread (after the picture being looked at, if any). */
    fun release() {
        handler.post {
            try {
                landmarker?.close()
            } catch (t: Throwable) {
                Log.w(TAG, "face model cleanup failed: $t")
            }
            landmarker = null
            thread.quitSafely()
        }
    }

    private companion object {
        const val TAG = "SabaAr"
    }
}
