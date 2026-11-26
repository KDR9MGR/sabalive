package com.sabalive.`in`.beauty

import android.graphics.Matrix
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import org.webrtc.GlShader
import org.webrtc.GlTextureFrameBuffer
import org.webrtc.TextureBufferImpl
import org.webrtc.VideoFrame
import org.webrtc.YuvConverter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The beauty filter for a live on MS cloud (LiveKit), where Agora's own filter does not exist.
 *
 * flutter_webrtc lets app code see every camera frame of a local video track on the capture thread ([LocalVideoTrack.ExternalVideoFrameProcessing]).
 * A camera frame arrives as an OES texture that lives in the capture thread's OpenGL context. This class draws that texture through a fragment shader
 * (edge-preserving skin smoothing, whitening, a rosy tone, sharpening) into one of three RGBA textures and hands the next stage a new frame that points at it.
 *
 * Why the picture can never come out turned or flipped: the shader reads the raw texture with plain 0..1 coordinates and writes the same layout, and the new frame keeps the
 * ORIGINAL transform matrix and rotation. A consumer that samples the new texture through that matrix therefore sees exactly what it would have seen in the camera texture.
 *
 * It FAILS OPEN, always: switched off, nothing to change, a frame that is not an OES texture, no free texture, a GL problem or an exception all pass the camera frame through
 * untouched, and three failures in a row switch the filter off for good (the broadcast carries on without beauty). It never throws into the camera pipeline.
 *
 * Off costs nothing (a flag check per frame). All GL objects are made and used on the capture thread only.
 */
class BeautyVideoProcessor : LocalVideoTrack.ExternalVideoFrameProcessing {

    @Volatile private var enabled = false
    @Volatile private var smooth = 0f
    @Volatile private var whiten = 0f
    @Volatile private var redness = 0f
    @Volatile private var sharpness = 0f
    @Volatile private var broken = false
    @Volatile private var released = false
    private var failures = 0

    // GL objects, created lazily on the capture thread by [ensureGl]
    private var handler: Handler? = null
    private var shader: GlShader? = null
    private var yuv: YuvConverter? = null
    private var uTex = -1
    private var uTexel = -1
    private var uScale = -1
    private var uSmooth = -1
    private var uWhiten = -1
    private var uRed = -1
    private var uSharp = -1
    private val slots = arrayOfNulls<Slot>(SLOT_COUNT)

    private class Slot {
        val fbo = GlTextureFrameBuffer(GLES20.GL_RGBA)
        val busy = AtomicBoolean(false)   // true from the moment a frame uses it until the pipeline releases that frame
        var width = 0
        var height = 0
    }

    /** True once the filter has switched itself off after repeated failures (the screen may tell the host). */
    val isBroken: Boolean get() = broken

    /** Called from the UI thread. Every level is 0..1 (the same sliders as Agora's beauty). */
    fun setParams(on: Boolean, smoothLevel: Double, whitenLevel: Double, rednessLevel: Double, sharpnessLevel: Double) {
        smooth = clamp01(smoothLevel)
        whiten = clamp01(whitenLevel)
        redness = clamp01(rednessLevel)
        sharpness = clamp01(sharpnessLevel)
        enabled = on
    }

    override fun onFrame(frame: VideoFrame): VideoFrame {
        if (!enabled || broken || released) return frame
        if (smooth < MIN && whiten < MIN && redness < MIN && sharpness < MIN) return frame   // nothing to change
        val source = frame.buffer as? VideoFrame.TextureBuffer ?: return frame
        if (source.type != VideoFrame.TextureBuffer.Type.OES) return frame
        return try {
            val out = filter(frame, source)
            failures = 0
            out
        } catch (t: Throwable) {
            failures++
            Log.w(TAG, "beauty frame failed ($failures): $t")
            if (failures >= 3) {
                broken = true
                Log.w(TAG, "beauty switched off after repeated failures")
            }
            frame
        }
    }

    private fun filter(frame: VideoFrame, source: VideoFrame.TextureBuffer): VideoFrame {
        val w = source.width
        val h = source.height
        if (w <= 0 || h <= 0) return frame
        ensureGl()
        val slot = acquireSlot(w, h) ?: return frame   // every texture is still in the pipeline: show this one unchanged rather than wait
        var handedOver = false
        try {
            val prog = shader!!
            GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, slot.fbo.frameBufferId)
            GLES20.glViewport(0, 0, w, h)
            GLES20.glDisable(GLES20.GL_BLEND)
            GLES20.glDisable(GLES20.GL_DEPTH_TEST)
            prog.useProgram()
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, source.textureId)
            GLES20.glUniform1i(uTex, 0)
            GLES20.glUniform2f(uTexel, 1f / w, 1f / h)
            GLES20.glUniform1f(uScale, Math.min(w, h) / 720f)   // a "pixel" of blur is the same share of the face at any camera size
            GLES20.glUniform1f(uSmooth, smooth)
            GLES20.glUniform1f(uWhiten, whiten)
            GLES20.glUniform1f(uRed, redness)
            GLES20.glUniform1f(uSharp, sharpness)
            prog.setVertexAttribArray("aPos", 2, QUAD_POS)
            prog.setVertexAttribArray("aTex", 2, QUAD_TEX)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, 0)
            GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
            val error = GLES20.glGetError()
            if (error != GLES20.GL_NO_ERROR) throw IllegalStateException("OpenGL error $error")

            // the new frame keeps the camera's matrix and rotation: see the class comment
            val buffer = TextureBufferImpl(
                w, h, VideoFrame.TextureBuffer.Type.RGB, slot.fbo.textureId,
                Matrix(source.transformMatrix), handler, yuv, Runnable { slot.busy.set(false) },
            )
            handedOver = true   // from here the pipeline owns the texture and frees it by calling the Runnable above
            return VideoFrame(buffer, frame.rotation, frame.timestampNs)
        } finally {
            if (!handedOver) slot.busy.set(false)
        }
    }

    private fun ensureGl() {
        if (shader != null) return
        val looper = Looper.myLooper() ?: throw IllegalStateException("the capture thread has no looper")
        handler = Handler(looper)
        val prog = GlShader(VERTEX, FRAGMENT)
        prog.useProgram()
        uTex = prog.getUniformLocation("uTex")
        uTexel = prog.getUniformLocation("uTexel")
        uScale = prog.getUniformLocation("uScale")
        uSmooth = prog.getUniformLocation("uSmooth")
        uWhiten = prog.getUniformLocation("uWhiten")
        uRed = prog.getUniformLocation("uRed")
        uSharp = prog.getUniformLocation("uSharp")
        yuv = YuvConverter()
        shader = prog
    }

    private fun acquireSlot(w: Int, h: Int): Slot? {
        for (i in slots.indices) {
            val slot = slots[i] ?: Slot().also { slots[i] = it }
            if (!slot.busy.compareAndSet(false, true)) continue
            if (slot.width != w || slot.height != h) {
                slot.fbo.setSize(w, h)
                slot.width = w
                slot.height = h
            }
            return slot
        }
        return null
    }

    /** Stops the filter and frees its GL objects on the capture thread after the frames still in the pipeline are done. Safe to call twice. */
    fun release() {
        if (released) return
        released = true
        enabled = false
        val h = handler ?: return
        h.postDelayed({
            try {
                for (i in slots.indices) {
                    slots[i]?.fbo?.release()
                    slots[i] = null
                }
                shader?.release()
                shader = null
                yuv?.release()
                yuv = null
            } catch (t: Throwable) {
                Log.w(TAG, "beauty cleanup failed: $t")
            }
        }, RELEASE_DELAY_MS)
    }

    companion object {
        private const val TAG = "SabaBeauty"
        private const val SLOT_COUNT = 3
        private const val RELEASE_DELAY_MS = 600L
        private const val MIN = 0.01f

        private fun clamp01(v: Double): Float = if (v.isNaN()) 0f else Math.max(0.0, Math.min(1.0, v)).toFloat()

        private fun floats(vararg v: Float): FloatBuffer =
            ByteBuffer.allocateDirect(v.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(v); position(0) }

        private val QUAD_POS: FloatBuffer = floats(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)
        private val QUAD_TEX: FloatBuffer = floats(0f, 0f, 1f, 0f, 0f, 1f, 1f, 1f)

        private const val VERTEX = """
attribute vec4 aPos;
attribute vec2 aTex;
varying vec2 vTex;
void main() {
  gl_Position = aPos;
  vTex = aTex;
}
"""

        // Smoothing: a bilateral blur (12 taps; a neighbour counts less the more its colour differs, so eyes, lips, hair and edges stay sharp),
        // mostly on skin-coloured pixels (a YCbCr test) and a little elsewhere. Whitening lifts the mid-tones (a screen-style curve), the rosy
        // tone warms skin, sharpening is an unsharp mask. Every stage is skipped at level 0.
        private const val FRAGMENT = """
#extension GL_OES_EGL_image_external : require
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
varying vec2 vTex;
uniform samplerExternalOES uTex;
uniform vec2 uTexel;
uniform float uScale;
uniform float uSmooth;
uniform float uWhiten;
uniform float uRed;
uniform float uSharp;

vec3 centre;
vec3 acc;
float wacc;

void tap(vec2 o) {
  vec3 s = texture2D(uTex, vTex + o * uTexel).rgb;
  vec3 d = s - centre;
  float w = exp(-dot(d, d) * 55.0);
  acc += s * w;
  wacc += w;
}

float skinMask(vec3 c) {
  float y = dot(c, vec3(0.299, 0.587, 0.114));
  float cb = 0.5 - 0.168736 * c.r - 0.331264 * c.g + 0.5 * c.b;
  float cr = 0.5 + 0.5 * c.r - 0.418688 * c.g - 0.081312 * c.b;
  float mb = smoothstep(0.27, 0.32, cb) * (1.0 - smoothstep(0.49, 0.54, cb));
  float mr = smoothstep(0.50, 0.54, cr) * (1.0 - smoothstep(0.68, 0.73, cr));
  return mb * mr * smoothstep(0.10, 0.22, y);
}

void main() {
  centre = texture2D(uTex, vTex).rgb;
  float skin = skinMask(centre);
  vec3 outc = centre;

  if (uSmooth > 0.01) {
    float r = (1.5 + 4.0 * uSmooth) * uScale;
    float d = r * 0.7071;
    float h = r * 0.5;
    acc = centre;
    wacc = 1.0;
    tap(vec2(r, 0.0)); tap(vec2(-r, 0.0)); tap(vec2(0.0, r)); tap(vec2(0.0, -r));
    tap(vec2(d, d)); tap(vec2(-d, d)); tap(vec2(d, -d)); tap(vec2(-d, -d));
    tap(vec2(h, 0.0)); tap(vec2(-h, 0.0)); tap(vec2(0.0, h)); tap(vec2(0.0, -h));
    outc = mix(centre, acc / wacc, uSmooth * (0.3 + 0.7 * skin));
  }

  if (uWhiten > 0.01) {
    vec3 lifted = vec3(1.0) - pow(max(vec3(1.0) - outc, vec3(0.0)), vec3(1.0 + 1.1 * uWhiten));
    outc = mix(outc, lifted, uWhiten * (0.35 + 0.65 * skin));
  }

  if (uRed > 0.01) {
    vec3 rosy = outc * vec3(1.0 + 0.10 * uRed, 1.0 - 0.04 * uRed, 1.0 - 0.02 * uRed) + vec3(0.04 * uRed, 0.0, 0.0);
    outc = mix(outc, rosy, uRed * skin);
  }

  if (uSharp > 0.01) {
    vec2 o = uTexel * uScale;
    vec3 n = (texture2D(uTex, vTex + vec2(o.x, 0.0)).rgb + texture2D(uTex, vTex - vec2(o.x, 0.0)).rgb
            + texture2D(uTex, vTex + vec2(0.0, o.y)).rgb + texture2D(uTex, vTex - vec2(0.0, o.y)).rgb) * 0.25;
    outc += (centre - n) * uSharp * 0.9;
  }

  gl_FragColor = vec4(clamp(outc, 0.0, 1.0), 1.0);
}
"""
    }
}
