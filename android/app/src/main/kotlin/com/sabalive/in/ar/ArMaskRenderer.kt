package com.sabalive.`in`.ar

import android.opengl.GLES20
import android.util.Log
import java.nio.FloatBuffer

/**
 * Draws a [FaceMaskShape] into a small texture the beauty shader reads (owner, 2026-11-27: face-aware smoothing). The texture is the UPRIGHT picture the viewers see, a short side
 * of [SHORT_SIDE] pixels (the shader softens the edges when it reads it, so the shapes need no more), with two channels:
 *   red   = where smoothing may act (the face outline, eyes / eyebrows / lips cut out),
 *   green = where tone may change (the face and part of the neck).
 * Same OpenGL context and the same lazy, fail-quietly rules as [ArRenderer].
 */
internal class ArMaskRenderer {
    private var program = 0
    private var uColor = 0
    private var fbo = 0
    private var tex = 0
    private var fw = 0
    private var fh = 0
    private var buffer: FloatBuffer = ArGl.floats(FloatArray(2 * 80))

    /** The mask texture (premultiplied does not matter: only red and green are read). */
    val textureId: Int get() = tex
    val width: Int get() = fw
    val height: Int get() = fh

    /** The mask picture size for an upright picture of [uw] x [uh]. */
    fun sizeFor(uw: Int, uh: Int): Pair<Int, Int> {
        val s = SHORT_SIDE.toFloat() / Math.min(uw, uh)
        return Pair(Math.max(16, Math.round(uw * s)), Math.max(16, Math.round(uh * s)))
    }

    /** Draws [shape] (null = an empty mask) at [w] x [h]. Leaves the GL state tidy. */
    fun draw(w: Int, h: Int, shape: FaceMaskShape?) {
        ensure()
        if (w != fw || h != fh) resize(w, h)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, fbo)
        GLES20.glViewport(0, 0, fw, fh)
        GLES20.glDisable(GLES20.GL_BLEND)
        GLES20.glDisable(GLES20.GL_DEPTH_TEST)
        GLES20.glDisable(GLES20.GL_SCISSOR_TEST)
        GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, 0)
        GLES20.glColorMask(true, true, true, true)
        GLES20.glClearColor(0f, 0f, 0f, 0f)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        if (shape != null) {
            GLES20.glUseProgram(program)
            GLES20.glEnableVertexAttribArray(0)
            // red: the face outline white, then each hole black
            GLES20.glColorMask(true, false, false, false)
            fan(shape.oval, 1f)
            for (hole in shape.holes) fan(hole, 0f)
            // green: the tone region
            GLES20.glColorMask(false, true, false, false)
            fan(shape.ext, 1f)
            GLES20.glDisableVertexAttribArray(0)
        }
        GLES20.glColorMask(true, true, true, true)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        val e = GLES20.glGetError()
        if (e != GLES20.GL_NO_ERROR) throw IllegalStateException("OpenGL error $e in the face mask")
    }

    /** Fills a star-shaped polygon (x, y pairs, 0..1 with y down) as a fan around its middle. */
    private fun fan(poly: FloatArray, value: Float) {
        val n = poly.size / 2
        if (n < 3) return
        var mx = 0f; var my = 0f
        for (i in 0 until n) { mx += poly[i * 2]; my += poly[i * 2 + 1] }
        mx /= n; my /= n
        val need = (n + 2) * 2
        if (buffer.capacity() < need) buffer = ArGl.floats(FloatArray(need))
        buffer.position(0)
        buffer.put(mx * 2f - 1f); buffer.put(1f - my * 2f)
        for (i in 0..n) {
            val k = i % n
            buffer.put(poly[k * 2] * 2f - 1f); buffer.put(1f - poly[k * 2 + 1] * 2f)
        }
        buffer.position(0)
        GLES20.glUniform4f(uColor, value, value, value, value)
        GLES20.glVertexAttribPointer(0, 2, GLES20.GL_FLOAT, false, 0, buffer)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_FAN, 0, n + 2)
    }

    private fun ensure() {
        if (program != 0) return
        program = ArGl.program(
            "attribute vec2 aPos;\nvoid main() { gl_Position = vec4(aPos, 0.0, 1.0); }\n",
            "precision mediump float;\nuniform vec4 uColor;\nvoid main() { gl_FragColor = uColor; }\n",
            mapOf("aPos" to 0),
        )
        uColor = GLES20.glGetUniformLocation(program, "uColor")
    }

    private fun resize(w: Int, h: Int) {
        if (fbo != 0) {
            GLES20.glDeleteFramebuffers(1, intArrayOf(fbo), 0)
            GLES20.glDeleteTextures(1, intArrayOf(tex), 0)
        }
        val t = IntArray(1)
        GLES20.glGenTextures(1, t, 0)
        tex = t[0]
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, tex)
        GLES20.glTexImage2D(GLES20.GL_TEXTURE_2D, 0, GLES20.GL_RGBA, w, h, 0, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, null)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        val f = IntArray(1)
        GLES20.glGenFramebuffers(1, f, 0)
        fbo = f[0]
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, fbo)
        GLES20.glFramebufferTexture2D(GLES20.GL_FRAMEBUFFER, GLES20.GL_COLOR_ATTACHMENT0, GLES20.GL_TEXTURE_2D, tex, 0)
        val status = GLES20.glCheckFramebufferStatus(GLES20.GL_FRAMEBUFFER)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
        if (status != GLES20.GL_FRAMEBUFFER_COMPLETE) throw IllegalStateException("face mask framebuffer incomplete: $status")
        fw = w
        fh = h
    }

    fun release() {
        try {
            if (fbo != 0) {
                GLES20.glDeleteFramebuffers(1, intArrayOf(fbo), 0)
                GLES20.glDeleteTextures(1, intArrayOf(tex), 0)
            }
            if (program != 0) GLES20.glDeleteProgram(program)
        } catch (t: Throwable) {
            Log.w("SabaAr", "face mask cleanup failed: $t")
        }
        fbo = 0; tex = 0; program = 0; fw = 0; fh = 0
    }

    companion object {
        const val SHORT_SIDE = 144
    }
}
