package com.sabalive.`in`.ar

import android.content.Context
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.util.Log
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.webrtc.VideoFrame

/**
 * The AR face filters of a live on MS cloud (owner, 2026-11-27: 12 filters, three each of Face Effects, Face Accessories, 3D Face Filters and Head Tracking).
 *
 * Per camera frame, on the capture thread (the OpenGL context of the camera pipeline; nothing here is used from another thread except the status calls):
 *  1. every ~66 ms a SMALL upright picture of the frame is read back and handed to [ArFaceTracker] (MediaPipe, its own thread);
 *  2. the newest face is smoothed ([FaceSmoother]) into one face per drawn frame;
 *  3. the chosen [ArEffect] draws that face into an overlay texture the size of the upright picture ([ArRenderer]);
 *  4. the beauty shader lays the overlay over the camera frame (see [Frame]).
 * The overlay is made in the picture the VIEWERS see (upright), and mapped back to the camera's raw texture with the exact inverse of the mapping the small picture was read
 * with ([ArOrientation]). So the filter lands on the face the tracker found whatever the camera's rotation or mirroring is. If no face is found for a while the tracker's
 * picture is turned a quarter ([extraTurns]) and tried again: a safety net for a camera whose orientation differs from the usual.
 *
 * The same face finder also feeds the FACE MASK of the beauty filter (owner, 2026-11-27: face-aware smoothing): when Beauty is on (and the phone is not a budget phone) the
 * finder runs even with no AR filter chosen, a [FaceMaskShape] is drawn into a small texture ([ArMaskRenderer]) and the beauty shader smooths and tones only inside the face.
 * While no face is tracked the mask counts for nothing and the beauty filter works from its colour test alone, as it did before.
 *
 * Fails open: any trouble leaves the camera picture as it is (the caller counts failures and switches the filters off after repeated ones).
 */
internal class ArEngine(private val context: Context) {
    /**
     * What the beauty shader needs for one camera frame: the AR overlay texture (0 = none), the face mask texture (0 = none) with how much it counts (0..1) and its texel size,
     * and the 3x3 matrix (GLSL layout) from the raw camera texture's coordinates to those pictures'.
     */
    class Frame(
        val overlayTexture: Int,
        val maskTexture: Int,
        val maskWeight: Float,
        val maskTexelW: Float,
        val maskTexelH: Float,
        val rawToDisplay: FloatArray,
    )

    @Volatile private var wanted: String? = null
    @Volatile private var faceAware = false
    @Volatile private var lowEnd = false

    /** Set when the filters cannot work (the model did not load, repeated GL errors): the host is told. */
    @Volatile var failure: String? = null
        private set

    @Volatile private var trackingState = "off"

    /** True when there is work for the face finder: an AR filter is chosen, or the beauty filter wants the face mask. */
    val isWanted: Boolean get() = (wanted != null || faceAware) && failure == null

    /**
     * From the UI thread: which AR filter to draw (null = none) and whether the beauty filter wants the face mask. [light] is true on a budget phone (smaller overlay, fewer face
     * looks a second).
     */
    fun setRequest(filter: String?, faceMask: Boolean, light: Boolean) {
        lowEnd = light
        faceAware = faceMask
        wanted = filter
        if (filter == null) trackingState = "off"
    }

    /** The AR filters' state: "off", "loading", "searching", "tracking" or "failed: ..." (the face mask alone never shows here). */
    fun status(): String = if (wanted == null) "off" else failure?.let { "failed: $it" } ?: trackingState

    fun disable(reason: String) {
        failure = reason
        trackingState = "failed"
    }

    // ---- capture-thread state
    private var renderer: ArRenderer? = null
    private var maskRenderer: ArMaskRenderer? = null
    private val maskSmoother = FaceMaskSmoother()
    private var tracker: ArFaceTracker? = null
    private var effect: ArEffect? = null
    private var effectId: String? = null
    private var effectStartNs = 0L
    private var lastNs = 0L
    private var nextThumbNs = 0L
    private var idleSinceNs = 0L
    private val smoother = FaceSmoother()

    private var overlayW = 0
    private var overlayH = 0

    // calibration of the picture's orientation
    private var extraTurns = 0
    private var lockedTurns = -1
    private var hits = 0
    private var misses = 0
    private var probe = 0
    private var lastSeenNs = 0L

    // the small picture
    private var thumbProgram = 0
    private var uThumbTex = 0
    private var uThumbToRaw = 0
    private var thumbFbo = 0
    private var thumbTex = 0
    private var thumbW = 0
    private var thumbH = 0
    private var raw: ByteBuffer? = null
    private var pixels: ByteBuffer? = null
    private val quad = ArGl.floats(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))

    /** Called every frame while no filter is wanted: frees the heavy things (the face model) a few seconds after the filter was switched off. */
    fun idleTick() {
        val now = System.nanoTime()
        if (tracker == null && renderer == null && maskRenderer == null) return
        if (idleSinceNs == 0L) idleSinceNs = now
        if (now - idleSinceNs > IDLE_RELEASE_NS) freeHeavy()
    }

    /** What the beauty shader needs for this camera frame, or null when there is nothing (the model still loading changes nothing in the picture). */
    fun prepare(source: VideoFrame.TextureBuffer, rotation: Int, timestampNs: Long): Frame? {
        val id = wanted
        val wantMask = faceAware
        if ((id == null && !wantMask) || failure != null) return null
        idleSinceNs = 0L
        val now = System.nanoTime()
        val dt = if (lastNs == 0L) 1f / 30f else ArMathUtil.clamp((now - lastNs) / 1e9f, 0.001f, 0.1f)
        lastNs = now

        val trk = tracker ?: ArFaceTracker(context).also { tracker = it }
        trk.failed?.let { disable(it); return null }
        var rnd: ArRenderer? = null
        if (id != null) {
            rnd = renderer ?: ArRenderer(context.assets).also { renderer = it }
            if (effectId != id) {
                effect = ArEffects.create(id) ?: run { disable("unknown filter $id"); return null }
                effectId = id
                effectStartNs = now
                smoother.reset()
            }
        } else if (renderer != null) {
            // the AR filter was taken off while the face mask goes on
            renderer?.release()
            renderer = null
            effect = null
            effectId = null
            smoother.reset()
        }
        val mrn = if (wantMask) (maskRenderer ?: ArMaskRenderer().also { maskRenderer = it }) else null

        val values = FloatArray(9)
        source.transformMatrix.getValues(values)
        val (uw, uh) = ArOrientation.uprightSize(source.width, source.height, rotation, extraTurns)
        if (uw <= 0 || uh <= 0) return null
        val short = if (lowEnd) 360 else 540
        val scale = short.toFloat() / Math.min(uw, uh)
        val ow = Math.max(16, Math.round(uw * scale))
        val oh = Math.max(16, Math.round(uh * scale))
        if (ow != overlayW || oh != overlayH) {
            overlayW = ow
            overlayH = oh
            smoother.reset()
            maskSmoother.reset()
        }

        // 1. a small picture for the face finder (a mask alone, with no AR filter, can take it a little less often: it only moves a soft edge)
        // and with no face in view for a few seconds it only looks now and then (nothing to follow)
        val noFace = id == null && (lastSeenNs == 0L || now - lastSeenNs > NO_FACE_BACKOFF_NS)
        val interval = when {
            lowEnd -> THUMB_INTERVAL_LOW_NS
            noFace -> THUMB_INTERVAL_IDLE_NS
            id == null -> THUMB_INTERVAL_MASK_NS
            else -> THUMB_INTERVAL_NS
        }
        if (now >= nextThumbNs && !trk.isBusy) {
            nextThumbNs = now + interval
            sendThumbnail(source, values, rotation, uw, uh, trk, timestampNs)
        }

        // 2. what the finder saw
        trk.take()?.let { handle(it, ow, oh, now, wantMask) }
        trackingState = when {
            !trk.ready -> "loading"
            now - lastSeenNs < SEEN_HOLD_NS && lastSeenNs != 0L -> "tracking"
            else -> "searching"
        }
        val face = smoother.step(dt)

        // 3. draw the AR filter
        if (rnd != null) {
            rnd.begin(ow, oh)
            try {
                if (face != null) effect?.render(rnd, face, (now - effectStartNs) / 1e9f, dt)
            } finally {
                rnd.end()
            }
        }

        // 4. the face mask for the beauty filter
        var maskTex = 0
        var maskWeight = 0f
        var texW = 0f
        var texH = 0f
        if (mrn != null) {
            val shape = maskSmoother.step(dt)
            val (mw, mh) = mrn.sizeFor(uw, uh)
            mrn.draw(mw, mh, shape)
            maskTex = mrn.textureId
            maskWeight = maskSmoother.weight
            texW = 1f / mw
            texH = 1f / mh
        }

        val toDisplay = ArOrientation.rawToDisplay(values, rotation, extraTurns) ?: return null
        return Frame(rnd?.textureId ?: 0, maskTex, maskWeight, texW, texH, Mat3.toGl(toDisplay))
    }

    private fun handle(track: FaceTrack, ow: Int, oh: Int, now: Long, wantMask: Boolean) {
        val lm = track.landmarks
        val face = if (lm != null) FaceGeometry.fromLandmarks(lm, ow.toFloat(), oh.toFloat(), track.expression) else null
        if (face != null) {
            smoother.submit(face)
            if (wantMask && lm != null) maskSmoother.submit(FaceMaskGeometry.build(lm, ow.toFloat() / oh))
            lastSeenNs = now
            misses = 0
            if (hits < 3) {
                hits++
                if (hits == 3) lockedTurns = extraTurns
            }
            return
        }
        misses++
        if (misses >= MISSES_BEFORE_TURN) {
            misses = 0
            hits = 0
            // try the next quarter turn; with a known good one, go back to it between the others
            extraTurns = if (lockedTurns >= 0 && extraTurns != lockedTurns) {
                lockedTurns
            } else {
                val others = (0..3).filter { it != lockedTurns }
                val next = others[probe % others.size]
                probe++
                if (lockedTurns < 0) (extraTurns + 1) % 4 else next
            }
            smoother.reset()
            maskSmoother.reset()
            Log.i(TAG, "no face: trying the picture turned by $extraTurns quarter turns")
        }
    }

    private fun sendThumbnail(source: VideoFrame.TextureBuffer, values: FloatArray, rotation: Int, uw: Int, uh: Int, trk: ArFaceTracker, timestampNs: Long) {
        val tw = if (lowEnd) 160 else 224
        val th = Math.max(16, Math.round(tw * uh / uw.toFloat()))
        ensureThumbnail(tw, th)
        val toRaw = ArOrientation.displayToRaw(values, rotation, extraTurns)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, thumbFbo)
        GLES20.glViewport(0, 0, tw, th)
        GLES20.glDisable(GLES20.GL_BLEND)
        GLES20.glDisable(GLES20.GL_DEPTH_TEST)
        GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, 0)
        GLES20.glUseProgram(thumbProgram)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, source.textureId)
        GLES20.glUniform1i(uThumbTex, 0)
        GLES20.glUniformMatrix3fv(uThumbToRaw, 1, false, Mat3.toGl(toRaw), 0)
        GLES20.glEnableVertexAttribArray(0)
        GLES20.glVertexAttribPointer(0, 2, GLES20.GL_FLOAT, false, 0, quad)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(0)
        val r = raw!!
        r.position(0)
        GLES20.glReadPixels(0, 0, tw, th, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, r)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, 0)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        // glReadPixels gives the bottom row first; the face finder wants the top row first
        val p = pixels!!
        val stride = tw * 4
        p.position(0)
        for (y in 0 until th) {
            r.limit((th - y) * stride)
            r.position((th - 1 - y) * stride)
            p.put(r)
            r.limit(r.capacity())
        }
        p.position(0)
        trk.submit(p, tw, th, timestampNs / 1_000_000)
    }

    private fun ensureThumbnail(tw: Int, th: Int) {
        if (thumbProgram == 0) {
            thumbProgram = ArGl.program(ArShaders.THUMB_VERTEX, ArShaders.THUMB_FRAGMENT, mapOf("aPos" to 0))
            uThumbTex = GLES20.glGetUniformLocation(thumbProgram, "uTex")
            uThumbToRaw = GLES20.glGetUniformLocation(thumbProgram, "uToRaw")
        }
        if (tw == thumbW && th == thumbH && thumbFbo != 0) return
        if (thumbFbo != 0) {
            GLES20.glDeleteFramebuffers(1, intArrayOf(thumbFbo), 0)
            GLES20.glDeleteTextures(1, intArrayOf(thumbTex), 0)
        }
        val t = IntArray(1)
        GLES20.glGenTextures(1, t, 0)
        thumbTex = t[0]
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, thumbTex)
        GLES20.glTexImage2D(GLES20.GL_TEXTURE_2D, 0, GLES20.GL_RGBA, tw, th, 0, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, null)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        val f = IntArray(1)
        GLES20.glGenFramebuffers(1, f, 0)
        thumbFbo = f[0]
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, thumbFbo)
        GLES20.glFramebufferTexture2D(GLES20.GL_FRAMEBUFFER, GLES20.GL_COLOR_ATTACHMENT0, GLES20.GL_TEXTURE_2D, thumbTex, 0)
        val status = GLES20.glCheckFramebufferStatus(GLES20.GL_FRAMEBUFFER)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
        if (status != GLES20.GL_FRAMEBUFFER_COMPLETE) throw IllegalStateException("thumbnail framebuffer incomplete: $status")
        thumbW = tw
        thumbH = th
        raw = ByteBuffer.allocateDirect(tw * th * 4).order(ByteOrder.nativeOrder())
        pixels = ByteBuffer.allocateDirect(tw * th * 4).order(ByteOrder.nativeOrder())
    }

    private fun freeHeavy() {
        tracker?.release()
        tracker = null
        try {
            renderer?.release()
            maskRenderer?.release()
            if (thumbFbo != 0) {
                GLES20.glDeleteFramebuffers(1, intArrayOf(thumbFbo), 0)
                GLES20.glDeleteTextures(1, intArrayOf(thumbTex), 0)
            }
            if (thumbProgram != 0) GLES20.glDeleteProgram(thumbProgram)
        } catch (t: Throwable) {
            Log.w(TAG, "AR cleanup failed: $t")
        }
        renderer = null
        maskRenderer = null
        thumbFbo = 0; thumbTex = 0; thumbProgram = 0; thumbW = 0; thumbH = 0
        raw = null; pixels = null
        effect = null; effectId = null
        overlayW = 0; overlayH = 0
        smoother.reset()
        maskSmoother.reset()
        hits = 0; misses = 0
        idleSinceNs = 0L
    }

    /** Frees everything (the capture thread's GL context must be current). */
    fun release() {
        wanted = null
        faceAware = false
        freeHeavy()
    }

    private companion object {
        const val TAG = "SabaAr"
        const val THUMB_INTERVAL_NS = 66_000_000L
        const val THUMB_INTERVAL_LOW_NS = 100_000_000L
        const val THUMB_INTERVAL_MASK_NS = 90_000_000L
        const val THUMB_INTERVAL_IDLE_NS = 400_000_000L
        const val NO_FACE_BACKOFF_NS = 4_000_000_000L
        const val SEEN_HOLD_NS = 700_000_000L
        const val IDLE_RELEASE_NS = 8_000_000_000L
        const val MISSES_BEFORE_TURN = 14
    }
}
