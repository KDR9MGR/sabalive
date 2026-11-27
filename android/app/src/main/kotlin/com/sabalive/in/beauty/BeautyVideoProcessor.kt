package com.sabalive.`in`.beauty

import android.content.Context
import android.graphics.Matrix
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import com.sabalive.`in`.ar.ArEngine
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
class BeautyVideoProcessor(private val appContext: Context) : LocalVideoTrack.ExternalVideoFrameProcessing {

    @Volatile private var enabled = false
    @Volatile private var smooth = 0f
    @Volatile private var whiten = 0f
    @Volatile private var redness = 0f
    @Volatile private var sharpness = 0f
    @Volatile private var grade = BeautyGrade.NONE   // the colour stage of a look; replaced as a whole, so a frame never sees half of one
    @Volatile private var broken = false
    @Volatile private var released = false
    private var failures = 0

    // The AR face filters (android/.../ar). The engine is made on the first request and only ever DRAWS on the capture thread; its own failures switch the AR filters off
    // for this live but never the beauty filter.
    @Volatile private var arEngine: ArEngine? = null
    private var arFailures = 0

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
    private var uGrade = -1
    private var uExposure = -1
    private var uLift = -1
    private var uContrast = -1
    private var uSat = -1
    private var uTemp = -1
    private var uTint = -1
    private var uGlow = -1
    private var uFade = -1
    private var uGlowTint = -1
    private var uOverlay = -1
    private var uRawToDisp = -1
    private var uOverlayOn = -1
    private var uMask = -1
    private var uFaceW = -1
    private var uMaskTexel = -1
    private val slots = arrayOfNulls<Slot>(SLOT_COUNT)

    private class Slot {
        val fbo = GlTextureFrameBuffer(GLES20.GL_RGBA)
        val busy = AtomicBoolean(false)   // true from the moment a frame uses it until the pipeline releases that frame
        var width = 0
        var height = 0
    }

    /** True once the filter has switched itself off after repeated failures (the screen may tell the host). */
    val isBroken: Boolean get() = broken

    /**
     * Called from the UI thread. Every level is 0..1 (the same sliders as Agora's beauty); [look] is the colour stage of the chosen look at its strength
     * ([BeautyGrade.NONE] for no look).
     */
    fun setParams(
        on: Boolean,
        smoothLevel: Double,
        whitenLevel: Double,
        rednessLevel: Double,
        sharpnessLevel: Double,
        look: BeautyGrade = BeautyGrade.NONE,
        arFilter: String? = null,
        light: Boolean = false,
    ) {
        smooth = clamp01(smoothLevel)
        whiten = clamp01(whitenLevel)
        redness = clamp01(rednessLevel)
        sharpness = clamp01(sharpnessLevel)
        grade = look
        enabled = on
        // Face-aware beauty (owner, 2026-11-27): while the beauty filter has something to do, the face finder also gives it a face mask, so it smooths and tones only inside the
        // face. A budget phone (light mode) keeps the plain colour test: the finder costs battery.
        val faceMask = on && !light && (smoothLevel >= MIN || whitenLevel >= MIN || rednessLevel >= MIN || look.active)
        if (arFilter != null || faceMask) {
            val engine = arEngine ?: ArEngine(appContext).also { arEngine = it }
            engine.setRequest(arFilter, faceMask, light)
        } else {
            arEngine?.setRequest(null, false, light)
        }
    }

    /** "off", "loading", "searching", "tracking" or "failed: ..." for the AR filters (any thread). */
    val arStatus: String get() = arEngine?.status() ?: "off"

    /** True when the beauty stages would change the picture. */
    private fun beautyActive(): Boolean = enabled && (smooth >= MIN || whiten >= MIN || redness >= MIN || sharpness >= MIN || grade.active)

    override fun onFrame(frame: VideoFrame): VideoFrame {
        if (broken || released) return frame
        val ar = arEngine
        val arWanted = ar != null && ar.isWanted
        if (!beautyActive() && !arWanted) {   // nothing to change
            ar?.idleTick()
            return frame
        }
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
            // the AR overlay first (it uses the same GL context and leaves its state tidy); a failure there costs the overlay only
            val overlay = prepareOverlay(frame, source)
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
            val on = enabled   // beauty switched off with an AR filter on: the picture only gets the overlay
            GLES20.glUniform1f(uSmooth, if (on) smooth else 0f)
            GLES20.glUniform1f(uWhiten, if (on) whiten else 0f)
            GLES20.glUniform1f(uRed, if (on) redness else 0f)
            GLES20.glUniform1f(uSharp, if (on) sharpness else 0f)
            val g = if (on) grade else BeautyGrade.NONE   // read once: the whole stage of this frame comes from one look
            // 0 = no colour stage; otherwise how far the highlight shoulder is in (full from half strength up: below that the slider fades it in, so white never jumps to grey)
            GLES20.glUniform1f(uGrade, if (g.active) Math.max(0.05f, Math.min(1f, g.amount * 2f)) else 0f)
            GLES20.glUniform1f(uExposure, g.exposure)
            GLES20.glUniform1f(uLift, g.lift)
            GLES20.glUniform1f(uContrast, g.contrast)
            GLES20.glUniform1f(uSat, g.saturation)
            GLES20.glUniform1f(uTemp, g.warmth)
            GLES20.glUniform1f(uTint, g.tint)
            GLES20.glUniform1f(uGlow, g.glow)
            GLES20.glUniform1f(uFade, g.fade)
            GLES20.glUniform3f(uGlowTint, g.glowR, g.glowG, g.glowB)
            val showOverlay = overlay != null && overlay.overlayTexture != 0
            val useMask = overlay != null && overlay.maskTexture != 0 && overlay.maskWeight > 0.001f && on
            if (overlay != null) GLES20.glUniformMatrix3fv(uRawToDisp, 1, false, overlay.rawToDisplay, 0)
            if (showOverlay) {
                GLES20.glActiveTexture(GLES20.GL_TEXTURE1)
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlay!!.overlayTexture)
            }
            GLES20.glUniform1f(uOverlayOn, if (showOverlay) 1f else 0f)
            if (useMask) {
                GLES20.glActiveTexture(GLES20.GL_TEXTURE2)
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlay!!.maskTexture)
                GLES20.glUniform2f(uMaskTexel, overlay.maskTexelW, overlay.maskTexelH)
                GLES20.glUniform1f(uFaceW, overlay.maskWeight)
            } else {
                GLES20.glUniform1f(uFaceW, 0f)
            }
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            prog.setVertexAttribArray("aPos", 2, QUAD_POS)
            prog.setVertexAttribArray("aTex", 2, QUAD_TEX)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            if (showOverlay) {
                GLES20.glActiveTexture(GLES20.GL_TEXTURE1)
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
            }
            if (useMask) {
                GLES20.glActiveTexture(GLES20.GL_TEXTURE2)
                GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
            }
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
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

    /** The AR overlay of this frame, or null (no AR filter, no face yet, or the AR part failed: the camera picture goes on without it). */
    private fun prepareOverlay(frame: VideoFrame, source: VideoFrame.TextureBuffer): ArEngine.Frame? {
        val ar = arEngine ?: return null
        if (!ar.isWanted) {
            ar.idleTick()
            return null
        }
        return try {
            val o = ar.prepare(source, frame.rotation, frame.timestampNs)
            arFailures = 0
            o
        } catch (t: Throwable) {
            arFailures++
            Log.w(TAG, "AR frame failed ($arFailures): $t")
            if (arFailures >= 3) ar.disable("the filter stopped after repeated errors")
            // whatever state the AR passes left, the beauty pass starts from a clean one
            GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
            GLES20.glDisable(GLES20.GL_BLEND)
            GLES20.glDisable(GLES20.GL_DEPTH_TEST)
            GLES20.glDepthMask(true)
            GLES20.glColorMask(true, true, true, true)
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            while (GLES20.glGetError() != GLES20.GL_NO_ERROR) { /* the failed AR pass's own errors must not count against the beauty pass */ }
            null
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
        uGrade = prog.getUniformLocation("uGrade")
        uExposure = prog.getUniformLocation("uExposure")
        uLift = prog.getUniformLocation("uLift")
        uContrast = prog.getUniformLocation("uContrast")
        uSat = prog.getUniformLocation("uSat")
        uTemp = prog.getUniformLocation("uTemp")
        uTint = prog.getUniformLocation("uTint")
        uGlow = prog.getUniformLocation("uGlow")
        uFade = prog.getUniformLocation("uFade")
        uGlowTint = prog.getUniformLocation("uGlowTint")
        uOverlay = prog.getUniformLocation("uOverlay")
        uRawToDisp = prog.getUniformLocation("uRawToDisp")
        uOverlayOn = prog.getUniformLocation("uOverlayOn")
        uMask = prog.getUniformLocation("uMask")
        uFaceW = prog.getUniformLocation("uFaceW")
        uMaskTexel = prog.getUniformLocation("uMaskTexel")
        // the overlay is on texture unit 1 and the face mask on unit 2 (the camera is OES on unit 0): two sampler types must never share a unit
        GLES20.glUniform1i(uOverlay, 1)
        GLES20.glUniform1i(uMask, 2)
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
        arEngine?.setRequest(null, false, false)
        val h = handler ?: return
        h.postDelayed({
            try {
                for (i in slots.indices) {
                    slots[i]?.fbo?.release()
                    slots[i] = null
                }
                arEngine?.release()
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
        // A look (lib/services/beauty_looks.dart) adds a colour stage after those: exposure with a soft shoulder (a bright wall rolls off instead of burning to white),
        // shadow lift, contrast, saturation, warmth, a skin-weighted pink tint, a soft bloom of the highlights and a milky fade. uGrade is 0 when none of it is wanted.
        // The skin test also needs some colour (the chroma gate): white clothes and walls are not skin.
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
uniform float uGrade;   // 0 = no colour stage, otherwise how far the highlight shoulder is faded in (0..1)
uniform float uExposure;
uniform float uLift;
uniform float uContrast;
uniform float uSat;
uniform float uTemp;
uniform float uTint;
uniform float uGlow;
uniform float uFade;
uniform vec3 uGlowTint;
uniform sampler2D uOverlay;    // the AR filters' picture, premultiplied, in the upright picture the viewers see
uniform mat3 uRawToDisp;       // from this raw texture's coordinates to that upright picture's
uniform float uOverlayOn;
uniform sampler2D uMask;       // the face mask, upright like the overlay: red = where smoothing may act (the face minus eyes, brows, lips), green = where tone may change (face and neck)
uniform float uFaceW;          // how much the mask counts: 0 = no face is tracked (the colour test alone, as before) .. 1 = a face is tracked
uniform vec2 uMaskTexel;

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
  float chroma = max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b);
  return mb * mr * smoothstep(0.10, 0.22, y) * smoothstep(0.07, 0.16, chroma);
}

// the bright parts of the picture, as a bloom source
vec3 highlight(vec2 o) {
  vec3 s = texture2D(uTex, vTex + o * uTexel).rgb;
  return s * smoothstep(0.25, 0.85, dot(s, vec3(0.299, 0.587, 0.114)));
}

// a wide soft blur of the highlights in one pass: the centre and two rings of 8 taps (the outer ring turned 22.5 degrees so no 8-way ghosts show)
vec3 bloom() {
  float r1 = 14.0 * uScale;
  float r2 = 32.0 * uScale;
  float a = r1 * 0.7071;
  float c2 = r2 * 0.9239;
  float s2 = r2 * 0.3827;
  vec3 sum = highlight(vec2(0.0)) * 2.0;
  sum += highlight(vec2(r1, 0.0)) + highlight(vec2(-r1, 0.0)) + highlight(vec2(0.0, r1)) + highlight(vec2(0.0, -r1));
  sum += highlight(vec2(a, a)) + highlight(vec2(-a, a)) + highlight(vec2(a, -a)) + highlight(vec2(-a, -a));
  sum += highlight(vec2(c2, s2)) + highlight(vec2(s2, c2)) + highlight(vec2(-s2, c2)) + highlight(vec2(-c2, s2));
  sum += highlight(vec2(-c2, -s2)) + highlight(vec2(-s2, -c2)) + highlight(vec2(s2, -c2)) + highlight(vec2(c2, -s2));
  return sum / 18.0;
}

// above 0.72 a value is rolled off (a tanh curve, written with exp: GLSL ES 1.00 has no tanh) instead of clipped
vec3 shoulder(vec3 x) {
  vec3 e = max(x - 0.72, vec3(0.0)) / 0.28;
  vec3 ex = exp(2.0 * e);
  return x - 0.28 * e + 0.28 * (ex - 1.0) / (ex + 1.0);
}

vec3 gradeLook(vec3 c, float skin) {
  vec3 gained = max(c, vec3(0.0)) * (1.0 + uExposure);
  c = mix(gained, shoulder(gained), uGrade);
  c += uLift * (vec3(1.0) - c) * (vec3(1.0) - c);
  c = (c - 0.5) * (1.0 + uContrast) + 0.5;
  float lum = dot(c, vec3(0.299, 0.587, 0.114));
  c = lum + (c - lum) * (1.0 + uSat);
  c *= vec3(1.0 + uTemp, 1.0 + 0.2 * uTemp, 1.0 - uTemp);
  float m = uTint * (0.30 + 0.70 * skin);
  c *= vec3(1.0 + 0.5 * m, 1.0 - m, 1.0 + 0.5 * m);
  if (uGlow > 0.001) {
    float gl = uGlow * (0.6 + 0.4 * skin);
    c = vec3(1.0) - (vec3(1.0) - clamp(c, 0.0, 1.0)) * (vec3(1.0) - bloom() * gl * uGlowTint);
  }
  return uFade + c * (1.0 - uFade);
}

void main() {
  centre = texture2D(uTex, vTex).rgb;
  float skin = skinMask(centre);
  vec3 outc = centre;

  // Face-aware: where the face is, smoothing is limited to it and tone changes to the face and neck. The mask is read through a small blur (its edges are soft); with no face
  // tracked uFaceW is 0 and every weight below is exactly what it was.
  float smoothW = 0.3 + 0.7 * skin;
  float toneK = 1.0;
  if (uFaceW > 0.001) {
    vec3 dm = uRawToDisp * vec3(vTex, 1.0);
    vec2 mp = dm.xy / dm.z;
    vec2 o = uMaskTexel * 1.5;
    vec4 ms = texture2D(uMask, mp) * 0.4
            + (texture2D(uMask, mp + vec2(o.x, 0.0)) + texture2D(uMask, mp - vec2(o.x, 0.0))
             + texture2D(uMask, mp + vec2(0.0, o.y)) + texture2D(uMask, mp - vec2(0.0, o.y))) * 0.15;
    smoothW = mix(smoothW, ms.r * (0.35 + 0.65 * skin), uFaceW);
    toneK = mix(1.0, ms.g, uFaceW);
  }
  float skinT = skin * toneK;

  if (uSmooth > 0.01) {
    float r = (1.5 + 4.0 * uSmooth) * uScale;
    float d = r * 0.7071;
    float h = r * 0.5;
    acc = centre;
    wacc = 1.0;
    tap(vec2(r, 0.0)); tap(vec2(-r, 0.0)); tap(vec2(0.0, r)); tap(vec2(0.0, -r));
    tap(vec2(d, d)); tap(vec2(-d, d)); tap(vec2(d, -d)); tap(vec2(-d, -d));
    tap(vec2(h, 0.0)); tap(vec2(-h, 0.0)); tap(vec2(0.0, h)); tap(vec2(0.0, -h));
    outc = mix(centre, acc / wacc, uSmooth * smoothW);
  }

  if (uWhiten > 0.01) {
    vec3 lifted = vec3(1.0) - pow(max(vec3(1.0) - outc, vec3(0.0)), vec3(1.0 + 1.1 * uWhiten));
    outc = mix(outc, lifted, uWhiten * (0.35 + 0.65 * skinT));
  }

  if (uRed > 0.01) {
    vec3 rosy = outc * vec3(1.0 + 0.10 * uRed, 1.0 - 0.04 * uRed, 1.0 - 0.02 * uRed) + vec3(0.04 * uRed, 0.0, 0.0);
    outc = mix(outc, rosy, uRed * skinT);
  }

  if (uSharp > 0.01) {
    vec2 o = uTexel * uScale;
    vec3 n = (texture2D(uTex, vTex + vec2(o.x, 0.0)).rgb + texture2D(uTex, vTex - vec2(o.x, 0.0)).rgb
            + texture2D(uTex, vTex + vec2(0.0, o.y)).rgb + texture2D(uTex, vTex - vec2(0.0, o.y)).rgb) * 0.25;
    outc += (centre - n) * uSharp * 0.9;
  }

  if (uGrade > 0.001) {
    outc = gradeLook(outc, skinMask(clamp(outc, 0.0, 1.0)) * toneK);
  }

  outc = clamp(outc, 0.0, 1.0);
  if (uOverlayOn > 0.5) {
    vec3 d = uRawToDisp * vec3(vTex, 1.0);
    vec4 ov = texture2D(uOverlay, d.xy / d.z);
    outc = outc * (1.0 - ov.a) + ov.rgb;
  }
  gl_FragColor = vec4(outc, 1.0);
}
"""
    }
}
