package com.sabalive.`in`.ar

import android.content.res.AssetManager
import android.opengl.GLES20
import android.util.Log
import java.nio.FloatBuffer
import java.nio.ShortBuffer

/**
 * Draws an AR filter's pictures and models into an overlay texture (premultiplied RGBA) the size of the UPRIGHT camera picture, on the capture thread's OpenGL context.
 * The beauty shader then lays that texture over the camera frame. Everything here is created lazily and freed by [release]; any failure to load an asset leaves that one
 * picture / model out (logged once) and never throws into the camera pipeline.
 */
internal class ArRenderer(private val assets: AssetManager) : ArCanvas {
    override var width = 0f
        private set
    override var height = 0f
        private set

    private var fbo = 0
    private var colour = 0
    private var depthRb = 0
    private var fw = 0
    private var fh = 0

    /** The overlay (premultiplied RGBA, upright, bottom-left origin). */
    val textureId: Int get() = colour

    private var spriteProgram = 0
    private var meshProgram = 0
    private val quad: FloatBuffer = ArGl.floats(floatArrayOf(-0.5f, -0.5f, 0.5f, -0.5f, -0.5f, 0.5f, 0.5f, 0.5f))

    private var projection = FloatArray(16)

    // uniform locations
    private var sProj = 0; private var sRect = 0; private var sRot = 0; private var sDepth = 0; private var sTex = 0; private var sColor = 0
    private var mProj = 0; private var mModel = 0; private var mMorph = 0; private var mTex = 0; private var mHasTex = 0; private var mColor = 0; private var mMat = 0

    private class Gpu(val positions: FloatBuffer, val normals: FloatBuffer, val uvs: FloatBuffer?, val morph: FloatBuffer?, val indices: ShortBuffer, val count: Int, val texture: Int)

    private val spriteTextures = HashMap<ArSprite, Int>()
    private val models = HashMap<ArModel, Gpu?>()
    private val missing = HashSet<String>()
    private var sphere: Gpu? = null

    /** Makes the target [w] x [h] pixels (a no-op when it already is), binds it, clears it and sets the projection. */
    fun begin(w: Int, h: Int) {
        ensureGl()
        if (w != fw || h != fh) resize(w, h)
        width = w.toFloat()
        height = h.toFloat()
        projection = Mat4.overlayProjection(width, height)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, fbo)
        GLES20.glViewport(0, 0, fw, fh)
        GLES20.glDisable(GLES20.GL_SCISSOR_TEST)
        GLES20.glColorMask(true, true, true, true)
        GLES20.glDepthMask(true)
        GLES20.glClearColor(0f, 0f, 0f, 0f)
        GLES20.glClearDepthf(1f)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        GLES20.glEnable(GLES20.GL_BLEND)
        GLES20.glEnable(GLES20.GL_DEPTH_TEST)
        GLES20.glDepthFunc(GLES20.GL_LESS)
        GLES20.glDisable(GLES20.GL_CULL_FACE)
        // the vertex data below lives in client memory: no buffer may be bound
        GLES20.glBindBuffer(GLES20.GL_ARRAY_BUFFER, 0)
        GLES20.glBindBuffer(GLES20.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    /** Leaves the GL state the way the beauty pass expects it. */
    fun end() {
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
        GLES20.glDisableVertexAttribArray(1)
        GLES20.glDisableVertexAttribArray(2)
        GLES20.glDisableVertexAttribArray(3)
        GLES20.glDisable(GLES20.GL_BLEND)
        GLES20.glDisable(GLES20.GL_DEPTH_TEST)
        GLES20.glDepthMask(true)
        GLES20.glColorMask(true, true, true, true)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        val e = GLES20.glGetError()
        if (e != GLES20.GL_NO_ERROR) throw IllegalStateException("OpenGL error $e in the AR overlay")
    }

    private fun ensureGl() {
        if (spriteProgram != 0) return
        spriteProgram = ArGl.program(ArShaders.SPRITE_VERTEX, ArShaders.SPRITE_FRAGMENT, mapOf("aPos" to 0))
        sProj = GLES20.glGetUniformLocation(spriteProgram, "uProj")
        sRect = GLES20.glGetUniformLocation(spriteProgram, "uRect")
        sRot = GLES20.glGetUniformLocation(spriteProgram, "uRot")
        sDepth = GLES20.glGetUniformLocation(spriteProgram, "uDepth")
        sTex = GLES20.glGetUniformLocation(spriteProgram, "uTex")
        sColor = GLES20.glGetUniformLocation(spriteProgram, "uColor")
        meshProgram = ArGl.program(ArShaders.MESH_VERTEX, ArShaders.MESH_FRAGMENT, mapOf("aPos" to 0, "aNormal" to 1, "aUv" to 2, "aMorph" to 3))
        mProj = GLES20.glGetUniformLocation(meshProgram, "uProj")
        mModel = GLES20.glGetUniformLocation(meshProgram, "uModel")
        mMorph = GLES20.glGetUniformLocation(meshProgram, "uMorph")
        mTex = GLES20.glGetUniformLocation(meshProgram, "uTex")
        mHasTex = GLES20.glGetUniformLocation(meshProgram, "uHasTex")
        mColor = GLES20.glGetUniformLocation(meshProgram, "uColor")
        mMat = GLES20.glGetUniformLocation(meshProgram, "uMat")
    }

    private fun resize(w: Int, h: Int) {
        if (fbo != 0) {
            GLES20.glDeleteFramebuffers(1, intArrayOf(fbo), 0)
            GLES20.glDeleteTextures(1, intArrayOf(colour), 0)
            GLES20.glDeleteRenderbuffers(1, intArrayOf(depthRb), 0)
        }
        val t = IntArray(1)
        GLES20.glGenTextures(1, t, 0)
        colour = t[0]
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, colour)
        GLES20.glTexImage2D(GLES20.GL_TEXTURE_2D, 0, GLES20.GL_RGBA, w, h, 0, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, null)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        val r = IntArray(1)
        GLES20.glGenRenderbuffers(1, r, 0)
        depthRb = r[0]
        GLES20.glBindRenderbuffer(GLES20.GL_RENDERBUFFER, depthRb)
        GLES20.glRenderbufferStorage(GLES20.GL_RENDERBUFFER, GLES20.GL_DEPTH_COMPONENT16, w, h)
        val f = IntArray(1)
        GLES20.glGenFramebuffers(1, f, 0)
        fbo = f[0]
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, fbo)
        GLES20.glFramebufferTexture2D(GLES20.GL_FRAMEBUFFER, GLES20.GL_COLOR_ATTACHMENT0, GLES20.GL_TEXTURE_2D, colour, 0)
        GLES20.glFramebufferRenderbuffer(GLES20.GL_FRAMEBUFFER, GLES20.GL_DEPTH_ATTACHMENT, GLES20.GL_RENDERBUFFER, depthRb)
        val status = GLES20.glCheckFramebufferStatus(GLES20.GL_FRAMEBUFFER)
        GLES20.glBindFramebuffer(GLES20.GL_FRAMEBUFFER, 0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, 0)
        if (status != GLES20.GL_FRAMEBUFFER_COMPLETE) throw IllegalStateException("overlay framebuffer incomplete: $status")
        fw = w
        fh = h
    }

    private fun spriteTexture(s: ArSprite): Int {
        spriteTextures[s]?.let { return it }
        val id = try {
            ArGl.texture(assets, "ar/sprites/${s.asset}.png")
        } catch (t: Throwable) {
            if (missing.add(s.asset)) Log.w(TAG, "sprite ${s.asset} not loaded: $t")
            0
        }
        spriteTextures[s] = id
        return id
    }

    private fun upload(m: MeshData, texture: Int) = Gpu(
        ArGl.floats(m.positions), ArGl.floats(m.normals), m.uvs?.let { ArGl.floats(it) }, m.morph?.let { ArGl.floats(it) },
        ArGl.shorts(m.indices), m.indices.size, texture,
    )

    private fun model(m: ArModel): Gpu? {
        if (models.containsKey(m)) return models[m]
        val g = try {
            val data = MeshData.parse(assets.open("ar/meshes/${m.asset}.bin").use { it.readBytes() })
            val tex = m.texture?.let { ArGl.texture(assets, "ar/meshes/$it.png") } ?: 0
            upload(data, tex)
        } catch (t: Throwable) {
            if (missing.add(m.asset)) Log.w(TAG, "model ${m.asset} not loaded: $t")
            null
        }
        models[m] = g
        return g
    }

    override fun sprite(sprite: ArSprite, cx: Float, cy: Float, w: Float, h: Float, rotation: Float, alpha: Float, tint: Tint, additive: Boolean, depth: Float) {
        if (alpha <= 0.002f || w <= 0.5f || h <= 0.5f) return
        if (cx.isNaN() || cy.isNaN() || w.isNaN() || h.isNaN() || rotation.isNaN()) return
        val tex = spriteTexture(sprite)
        if (tex == 0) return
        GLES20.glUseProgram(spriteProgram)
        GLES20.glUniformMatrix4fv(sProj, 1, false, projection, 0)
        GLES20.glUniform4f(sRect, cx, cy, w, h)
        GLES20.glUniform2f(sRot, Math.cos(rotation.toDouble()).toFloat(), Math.sin(rotation.toDouble()).toFloat())
        GLES20.glUniform1f(sDepth, if (depth == ArCanvas.NEAR) -width * 0.9f else depth)
        GLES20.glUniform4f(sColor, tint.r, tint.g, tint.b, alpha)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, tex)
        GLES20.glUniform1i(sTex, 0)
        GLES20.glDepthMask(false)
        if (additive) {
            // light is added to the picture and the overlay's own coverage is left alone: a glow must brighten what is under it, not darken it
            GLES20.glBlendFuncSeparate(GLES20.GL_ONE, GLES20.GL_ONE, GLES20.GL_ZERO, GLES20.GL_ONE)
        } else {
            GLES20.glBlendFunc(GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
        }
        GLES20.glEnableVertexAttribArray(0)
        GLES20.glVertexAttribPointer(0, 2, GLES20.GL_FLOAT, false, 0, quad)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(0)
        GLES20.glDepthMask(true)
    }

    private fun drawGpu(g: Gpu, matrix: FloatArray, style: MeshStyle, depthOnly: Boolean) {
        GLES20.glUseProgram(meshProgram)
        GLES20.glUniformMatrix4fv(mProj, 1, false, projection, 0)
        GLES20.glUniformMatrix4fv(mModel, 1, false, matrix, 0)
        GLES20.glUniform1f(mMorph, if (g.morph != null) style.morph else 0f)
        GLES20.glUniform4f(mColor, style.r, style.g, style.b, style.alpha)
        GLES20.glUniform3f(mMat, style.specular, style.shininess, style.flatten)
        val textured = g.texture != 0 && g.uvs != null
        GLES20.glUniform1f(mHasTex, if (textured) 1f else 0f)
        if (textured) {
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, g.texture)
            GLES20.glUniform1i(mTex, 0)
        }
        GLES20.glEnableVertexAttribArray(0)
        GLES20.glVertexAttribPointer(0, 3, GLES20.GL_FLOAT, false, 0, g.positions)
        GLES20.glEnableVertexAttribArray(1)
        GLES20.glVertexAttribPointer(1, 3, GLES20.GL_FLOAT, false, 0, g.normals)
        if (g.uvs != null) {
            GLES20.glEnableVertexAttribArray(2)
            GLES20.glVertexAttribPointer(2, 2, GLES20.GL_FLOAT, false, 0, g.uvs)
        } else {
            GLES20.glDisableVertexAttribArray(2)
            GLES20.glVertexAttrib2f(2, 0f, 0f)
        }
        if (g.morph != null) {
            GLES20.glEnableVertexAttribArray(3)
            GLES20.glVertexAttribPointer(3, 3, GLES20.GL_FLOAT, false, 0, g.morph)
        } else {
            GLES20.glDisableVertexAttribArray(3)
            GLES20.glVertexAttrib3f(3, 0f, 0f, 0f)
        }
        GLES20.glBlendFunc(GLES20.GL_ONE, GLES20.GL_ONE_MINUS_SRC_ALPHA)
        GLES20.glDepthMask(true)
        if (depthOnly) GLES20.glColorMask(false, false, false, false)
        GLES20.glDrawElements(GLES20.GL_TRIANGLES, g.count, GLES20.GL_UNSIGNED_SHORT, g.indices)
        if (depthOnly) GLES20.glColorMask(true, true, true, true)
        GLES20.glDisableVertexAttribArray(1)
        GLES20.glDisableVertexAttribArray(2)
        GLES20.glDisableVertexAttribArray(3)
        GLES20.glDisableVertexAttribArray(0)
    }

    override fun mesh(model: ArModel, matrix: FloatArray, style: MeshStyle) {
        if (style.alpha <= 0.002f) return
        for (v in matrix) if (v.isNaN()) return
        val g = model(model) ?: return
        drawGpu(g, matrix, style, depthOnly = false)
    }

    override fun occluder(matrix: FloatArray) {
        for (v in matrix) if (v.isNaN()) return
        val g = sphere ?: upload(ArHead.sphere(), 0).also { sphere = it }
        drawGpu(g, matrix, MeshStyle(), depthOnly = true)
    }

    /** Frees every GL object (the capture thread's context must be current). */
    fun release() {
        try {
            if (fbo != 0) {
                GLES20.glDeleteFramebuffers(1, intArrayOf(fbo), 0)
                GLES20.glDeleteTextures(1, intArrayOf(colour), 0)
                GLES20.glDeleteRenderbuffers(1, intArrayOf(depthRb), 0)
            }
            for (t in spriteTextures.values) if (t != 0) GLES20.glDeleteTextures(1, intArrayOf(t), 0)
            for (g in models.values) if (g != null && g.texture != 0) GLES20.glDeleteTextures(1, intArrayOf(g.texture), 0)
            if (spriteProgram != 0) GLES20.glDeleteProgram(spriteProgram)
            if (meshProgram != 0) GLES20.glDeleteProgram(meshProgram)
        } catch (t: Throwable) {
            Log.w(TAG, "AR renderer cleanup failed: $t")
        }
        fbo = 0; colour = 0; depthRb = 0; spriteProgram = 0; meshProgram = 0
        spriteTextures.clear(); models.clear(); sphere = null
    }

    private companion object {
        const val TAG = "SabaAr"
    }
}
