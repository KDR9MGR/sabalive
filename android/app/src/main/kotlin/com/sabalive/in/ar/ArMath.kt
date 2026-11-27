package com.sabalive.`in`.ar

/**
 * Small plain-Kotlin maths for the AR face filters (no Android types, so a JVM test covers it).
 *
 * World of the overlay: pixels, x to the right, y DOWN, z away from the camera (the same as MediaPipe's landmarks once x and y are scaled to pixels and z to the
 * picture's width). It is right-handed: x cross y = z.
 */
class Vec3(val x: Float, val y: Float, val z: Float) {
    operator fun plus(o: Vec3) = Vec3(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Vec3) = Vec3(x - o.x, y - o.y, z - o.z)
    operator fun times(k: Float) = Vec3(x * k, y * k, z * k)
    operator fun unaryMinus() = Vec3(-x, -y, -z)
    fun dot(o: Vec3): Float = x * o.x + y * o.y + z * o.z
    fun cross(o: Vec3) = Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    fun length(): Float = Math.sqrt((x * x + y * y + z * z).toDouble()).toFloat()
    fun normalized(): Vec3 {
        val l = length()
        return if (l < 1e-9f) Vec3(0f, 0f, 0f) else Vec3(x / l, y / l, z / l)
    }

    companion object {
        val ZERO = Vec3(0f, 0f, 0f)
        fun mix(a: Vec3, b: Vec3, t: Float) = Vec3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
    }
}

/** 3x3 matrices, row-major in a FloatArray(9), acting on the column vector (x, y, 1). android.graphics.Matrix.getValues() has exactly this layout. */
object Mat3 {
    fun identity() = floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)

    /** a * b: b is applied first. */
    fun mul(a: FloatArray, b: FloatArray): FloatArray {
        val r = FloatArray(9)
        for (i in 0..2) for (j in 0..2) {
            var s = 0f
            for (k in 0..2) s += a[i * 3 + k] * b[k * 3 + j]
            r[i * 3 + j] = s
        }
        return r
    }

    /** The inverse, or null when the matrix cannot be inverted. */
    fun invert(m: FloatArray): FloatArray? {
        val a = m[0]; val b = m[1]; val c = m[2]
        val d = m[3]; val e = m[4]; val f = m[5]
        val g = m[6]; val h = m[7]; val i = m[8]
        val co00 = e * i - f * h
        val co01 = f * g - d * i
        val co02 = d * h - e * g
        val det = a * co00 + b * co01 + c * co02
        if (Math.abs(det) < 1e-12f || det.isNaN()) return null
        val inv = 1f / det
        return floatArrayOf(
            co00 * inv, (c * h - b * i) * inv, (b * f - c * e) * inv,
            co01 * inv, (a * i - c * g) * inv, (c * d - a * f) * inv,
            co02 * inv, (b * g - a * h) * inv, (a * e - b * d) * inv,
        )
    }

    /** Applies the matrix to a point (x, y) (with the perspective divide, for completeness). Returns [x', y']. */
    fun apply(m: FloatArray, x: Float, y: Float): FloatArray {
        val w = m[6] * x + m[7] * y + m[8]
        val iw = if (Math.abs(w) < 1e-12f) 1f else 1f / w
        return floatArrayOf((m[0] * x + m[1] * y + m[2]) * iw, (m[3] * x + m[4] * y + m[5]) * iw)
    }

    /** The same matrix as a GLSL mat3 uniform (column-major). */
    fun toGl(m: FloatArray): FloatArray = floatArrayOf(m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8])
}

/**
 * Where the picture the viewers see lives inside the camera's raw texture.
 *
 * A camera frame carries a TEXTURE MATRIX T and a ROTATION. A viewer's picture is: for a position (u, v) of the frame (origin bottom-left, 0..1) read the texture at T(u, v),
 * then turn the result clockwise by `rotation` to stand it upright. This object builds that mapping both ways: [displayToRaw] says where to READ the raw texture for an
 * upright position (the face finder's thumbnail uses it), [rawToDisplay] is its exact inverse (the compositing uses it to find the overlay pixel that belongs to a raw
 * pixel). Because the two are exact inverses, the overlay lands on the face the finder saw whatever T and the rotation are.
 *
 * `extraQuarterTurns` is the auto-calibration's guess when the first one finds no face (see [ArFaceTracker]): it only ever changes both directions together.
 */
object ArOrientation {
    /** Upright coordinates (bottom-left origin, 0..1) from frame coordinates after turning the frame clockwise by [quarterTurns] quarter turns. */
    fun frameToUpright(quarterTurns: Int): FloatArray = when (Math.floorMod(quarterTurns, 4)) {
        1 -> floatArrayOf(0f, 1f, 0f, -1f, 0f, 1f, 0f, 0f, 1f)
        2 -> floatArrayOf(-1f, 0f, 1f, 0f, -1f, 1f, 0f, 0f, 1f)
        3 -> floatArrayOf(0f, -1f, 1f, 1f, 0f, 0f, 0f, 0f, 1f)
        else -> Mat3.identity()
    }

    fun uprightToFrame(quarterTurns: Int): FloatArray = Mat3.invert(frameToUpright(quarterTurns))!!

    /** [textureMatrix] = android.graphics.Matrix.getValues() of the frame's transform matrix; null when it cannot be used. */
    fun displayToRaw(textureMatrix: FloatArray, rotationDegrees: Int, extraQuarterTurns: Int = 0): FloatArray {
        val q = Math.floorMod(rotationDegrees / 90 + extraQuarterTurns, 4)
        return Mat3.mul(textureMatrix, uprightToFrame(q))
    }

    fun rawToDisplay(textureMatrix: FloatArray, rotationDegrees: Int, extraQuarterTurns: Int = 0): FloatArray? =
        Mat3.invert(displayToRaw(textureMatrix, rotationDegrees, extraQuarterTurns))

    /** The size of the upright picture for a frame of [width] x [height] before it is turned. */
    fun uprightSize(width: Int, height: Int, rotationDegrees: Int, extraQuarterTurns: Int = 0): Pair<Int, Int> {
        val q = Math.floorMod(rotationDegrees / 90 + extraQuarterTurns, 4)
        return if (q % 2 == 0) Pair(width, height) else Pair(height, width)
    }
}

/** 4x4 matrices in column-major FloatArray(16), the layout OpenGL wants. */
object Mat4 {
    fun identity() = floatArrayOf(1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 0f, 1f)

    fun mul(a: FloatArray, b: FloatArray): FloatArray {
        val r = FloatArray(16)
        for (col in 0..3) for (row in 0..3) {
            var s = 0f
            for (k in 0..3) s += a[k * 4 + row] * b[col * 4 + k]
            r[col * 4 + row] = s
        }
        return r
    }

    /** Projection of the overlay world to clip space: x 0..width -> -1..1, y 0..height (down) -> 1..-1, z (away) -> a depth where nearer wins. */
    fun overlayProjection(width: Float, height: Float): FloatArray {
        val m = FloatArray(16)
        m[0] = 2f / width
        m[5] = -2f / height
        m[10] = 1f / width    // depth range of about +-width: a face never spans that
        m[12] = -1f
        m[13] = 1f
        m[15] = 1f
        return m
    }

    /**
     * Model matrix that puts an object (x right, y UP, z toward the viewer, unit size) on a face: [scale] pixels per model unit, [origin] the world position of the model's
     * centre, and the face axes ex (right), ey (down), ez (back of the head) turn it with the head.
     */
    fun onFace(origin: Vec3, ex: Vec3, ey: Vec3, ez: Vec3, scale: Float): FloatArray {
        val m = identity()
        // columns: model +x -> ex, model +y (up) -> -ey, model +z (toward the viewer) -> -ez
        m[0] = ex.x * scale; m[1] = ex.y * scale; m[2] = ex.z * scale
        m[4] = -ey.x * scale; m[5] = -ey.y * scale; m[6] = -ey.z * scale
        m[8] = -ez.x * scale; m[9] = -ez.y * scale; m[10] = -ez.z * scale
        m[12] = origin.x; m[13] = origin.y; m[14] = origin.z
        return m
    }

    /** Rotates a model about its own x axis (nose up / down), y axis (turn) or z axis (tilt) BEFORE the face's own turn: multiply it on the right of [onFace]. */
    fun rotationX(a: Float): FloatArray {
        val c = Math.cos(a.toDouble()).toFloat(); val s = Math.sin(a.toDouble()).toFloat()
        val m = identity()
        m[5] = c; m[6] = s; m[9] = -s; m[10] = c
        return m
    }

    fun rotationY(a: Float): FloatArray {
        val c = Math.cos(a.toDouble()).toFloat(); val s = Math.sin(a.toDouble()).toFloat()
        val m = identity()
        m[0] = c; m[2] = -s; m[8] = s; m[10] = c
        return m
    }

    fun rotationZ(a: Float): FloatArray {
        val c = Math.cos(a.toDouble()).toFloat(); val s = Math.sin(a.toDouble()).toFloat()
        val m = identity()
        m[0] = c; m[1] = s; m[4] = -s; m[5] = c
        return m
    }

    fun scale(x: Float, y: Float, z: Float): FloatArray {
        val m = identity()
        m[0] = x; m[5] = y; m[10] = z
        return m
    }

    fun translation(x: Float, y: Float, z: Float): FloatArray {
        val m = identity()
        m[12] = x; m[13] = y; m[14] = z
        return m
    }
}

object ArMathUtil {
    fun clamp01(v: Float): Float = if (v.isNaN()) 0f else Math.max(0f, Math.min(1f, v))
    fun clamp(v: Float, lo: Float, hi: Float): Float = if (v.isNaN()) lo else Math.max(lo, Math.min(hi, v))
    fun mix(a: Float, b: Float, t: Float): Float = a + (b - a) * t
    fun smoothstep(e0: Float, e1: Float, x: Float): Float {
        val t = clamp01((x - e0) / (e1 - e0))
        return t * t * (3f - 2f * t)
    }

    /** The share of the way to the target to move in [dt] seconds so that the gap shrinks by 1/e every [tau] seconds (frame-rate independent smoothing). */
    fun follow(dt: Float, tau: Float): Float = if (tau <= 0f) 1f else 1f - Math.exp((-dt / tau).toDouble()).toFloat()
}
