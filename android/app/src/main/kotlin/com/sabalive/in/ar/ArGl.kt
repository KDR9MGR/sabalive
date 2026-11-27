package com.sabalive.`in`.ar

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.opengl.GLES20
import android.opengl.GLUtils
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.ShortBuffer

/** The OpenGL ES 2.0 shaders of the AR filters. The lighting in [MESH_FRAGMENT] is the same maths as [ArShading] (the JVM tests' software renderer calls that one). */
internal object ArShaders {
    const val SPRITE_VERTEX = """
attribute vec2 aPos;
uniform mat4 uProj;
uniform vec4 uRect;
uniform vec2 uRot;
uniform float uDepth;
varying vec2 vUv;
void main() {
  vec2 local = aPos * uRect.zw;
  vec2 p = vec2(uRot.x * local.x - uRot.y * local.y, uRot.y * local.x + uRot.x * local.y) + uRect.xy;
  gl_Position = uProj * vec4(p, uDepth, 1.0);
  vUv = aPos + 0.5;
}
"""

    // the textures are premultiplied (Android decodes bitmaps that way), so the tint and the opacity scale every channel
    const val SPRITE_FRAGMENT = """
precision mediump float;
varying vec2 vUv;
uniform sampler2D uTex;
uniform vec4 uColor;
void main() {
  vec4 t = texture2D(uTex, vUv);
  gl_FragColor = vec4(t.rgb * uColor.rgb, t.a) * uColor.a;
}
"""

    const val MESH_VERTEX = """
attribute vec3 aPos;
attribute vec3 aNormal;
attribute vec2 aUv;
attribute vec3 aMorph;
uniform mat4 uProj;
uniform mat4 uModel;
uniform float uMorph;
varying vec3 vN;
varying vec2 vUv;
void main() {
  vec3 p = mix(aPos, aMorph, uMorph);
  gl_Position = uProj * (uModel * vec4(p, 1.0));
  vN = mat3(uModel) * aNormal;
  vUv = aUv;
}
"""

    const val MESH_FRAGMENT = """
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
varying vec3 vN;
varying vec2 vUv;
uniform sampler2D uTex;
uniform float uHasTex;
uniform vec4 uColor;
uniform vec3 uMat;
void main() {
  vec3 base = uColor.rgb;
  if (uHasTex > 0.5) {
    vec4 t = texture2D(uTex, vec2(vUv.x, 1.0 - vUv.y));
    vec3 tc = t.rgb / max(t.a, 0.001);
    base = mix(tc * uColor.rgb, uColor.rgb, uMat.z);
  }
  vec3 n = normalize(vN);
  vec3 view = vec3(0.0, 0.0, -1.0);
  if (dot(n, view) < 0.0) n = -n;
  vec3 light = normalize(vec3(-0.45, -0.60, -0.65));
  float nl = max(dot(n, light), 0.0);
  vec3 h = normalize(light + view);
  float sp = pow(max(dot(n, h), 0.0), uMat.y) * uMat.x;
  float rim = pow(1.0 - max(dot(n, view), 0.0), 3.0) * 0.18;
  vec3 col = base * (0.38 + 0.62 * nl + rim) + vec3(sp);
  gl_FragColor = vec4(col * uColor.a, uColor.a);
}
"""

    /** Reads the camera's texture as the upright picture the viewers see (uToRaw = [ArOrientation.displayToRaw]), for the face finder's small picture. */
    const val THUMB_VERTEX = """
attribute vec2 aPos;
varying vec2 vUp;
void main() {
  gl_Position = vec4(aPos, 0.0, 1.0);
  vUp = aPos * 0.5 + 0.5;
}
"""

    const val THUMB_FRAGMENT = """
#extension GL_OES_EGL_image_external : require
precision mediump float;
varying vec2 vUp;
uniform samplerExternalOES uTex;
uniform mat3 uToRaw;
void main() {
  vec3 r = uToRaw * vec3(vUp, 1.0);
  gl_FragColor = vec4(texture2D(uTex, r.xy / r.z).rgb, 1.0);
}
"""
}

internal object ArGl {
    fun compile(type: Int, src: String): Int {
        val s = GLES20.glCreateShader(type)
        GLES20.glShaderSource(s, src)
        GLES20.glCompileShader(s)
        val ok = IntArray(1)
        GLES20.glGetShaderiv(s, GLES20.GL_COMPILE_STATUS, ok, 0)
        if (ok[0] == 0) {
            val log = GLES20.glGetShaderInfoLog(s)
            GLES20.glDeleteShader(s)
            throw IllegalStateException("shader: $log")
        }
        return s
    }

    /** [attributes] are bound to the given locations before the link. */
    fun program(vertex: String, fragment: String, attributes: Map<String, Int>): Int {
        val vs = compile(GLES20.GL_VERTEX_SHADER, vertex)
        val fs = compile(GLES20.GL_FRAGMENT_SHADER, fragment)
        val p = GLES20.glCreateProgram()
        GLES20.glAttachShader(p, vs)
        GLES20.glAttachShader(p, fs)
        for ((name, loc) in attributes) GLES20.glBindAttribLocation(p, loc, name)
        GLES20.glLinkProgram(p)
        GLES20.glDeleteShader(vs)
        GLES20.glDeleteShader(fs)
        val ok = IntArray(1)
        GLES20.glGetProgramiv(p, GLES20.GL_LINK_STATUS, ok, 0)
        if (ok[0] == 0) {
            val log = GLES20.glGetProgramInfoLog(p)
            GLES20.glDeleteProgram(p)
            throw IllegalStateException("program: $log")
        }
        return p
    }

    fun floats(v: FloatArray): FloatBuffer =
        ByteBuffer.allocateDirect(v.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(v); position(0) }

    fun shorts(v: ShortArray): ShortBuffer =
        ByteBuffer.allocateDirect(v.size * 2).order(ByteOrder.nativeOrder()).asShortBuffer().apply { put(v); position(0) }

    private fun nextPowerOfTwo(v: Int): Int {
        var p = 1
        while (p < v) p = p shl 1
        return p
    }

    /**
     * Loads a picture from the app's assets as a texture with mip maps (a sprite drawn small must not shimmer). OpenGL ES 2.0 only makes mip maps for power-of-two sizes,
     * so other sizes are resampled up to one: the picture is stretched back by the quad it is drawn on, so nothing is distorted.
     */
    fun texture(assets: AssetManager, path: String): Int {
        val opts = BitmapFactory.Options().apply { inPremultiplied = true }
        var bmp = assets.open(path).use { BitmapFactory.decodeStream(it, null, opts) } ?: throw IllegalStateException("cannot read $path")
        val pw = nextPowerOfTwo(bmp.width)
        val ph = nextPowerOfTwo(bmp.height)
        if (pw != bmp.width || ph != bmp.height) {
            val scaled = Bitmap.createScaledBitmap(bmp, pw, ph, true)
            if (scaled !== bmp) bmp.recycle()
            bmp = scaled
        }
        val id = IntArray(1)
        GLES20.glGenTextures(1, id, 0)
        GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, id[0])
        GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bmp, 0)
        GLES20.glGenerateMipmap(GLES20.GL_TEXTURE_2D)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR_MIPMAP_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        bmp.recycle()
        return id[0]
    }
}
