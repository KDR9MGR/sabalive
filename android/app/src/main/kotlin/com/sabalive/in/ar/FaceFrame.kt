package com.sabalive.`in`.ar

/** The expression numbers the filters react to (MediaPipe blendshape scores, 0..1). */
class Expression(
    val smile: Float = 0f,
    val pucker: Float = 0f,
    val funnel: Float = 0f,
    val jawOpen: Float = 0f,
    val blink: Float = 0f,
)

/**
 * One face, as the overlay needs it, in overlay pixels (x right, y down, z away from the camera; see [Vec3]).
 *
 * The head axes [ex] (to the picture's right), [ey] (down the face, chin-wards) and [ez] (toward the back of the head) are unit vectors of a right-handed frame:
 * a head looking straight at the camera has ex = (1, 0, 0), ey = (0, 1, 0), ez = (0, 0, 1). [at] turns a spot given in face units into a world position.
 */
class FaceFrame(
    /** 0..1: how sure the overlay is that a face is there (it fades in and out, so a lost face never makes the effect pop). */
    val presence: Float,
    val width: Float,
    val height: Float,
    val ex: Vec3,
    val ey: Vec3,
    val ez: Vec3,
    /** The middle of the face. */
    val center: Vec3,
    /** Ear to ear and forehead to chin, in pixels. */
    val faceW: Float,
    val faceH: Float,
    /** The eyes as the picture shows them: [eyeL] is the left one in the picture. */
    val eyeL: Vec3,
    val eyeR: Vec3,
    val nose: Vec3,
    val mouth: Vec3,
    val chin: Vec3,
    val forehead: Vec3,
    val cheekL: Vec3,
    val cheekR: Vec3,
    val templeL: Vec3,
    val templeR: Vec3,
    val expression: Expression,
) {
    /** Up the face (toward the hair). */
    val up: Vec3 get() = -ey

    val eyeMid: Vec3 get() = Vec3.mix(eyeL, eyeR, 0.5f)
    val eyeDistance: Float get() = (eyeR - eyeL).length()

    /** The top of the head: a little above the hairline, along the face's own up. */
    val headTop: Vec3 get() = forehead + up * (faceH * 0.34f)

    /** A spot in face units: [a] times the face width to the right, [b] times the face height DOWN, [c] times the face width toward the back of the head, from [origin]. */
    fun at(origin: Vec3, a: Float, b: Float, c: Float = 0f): Vec3 = origin + ex * (a * faceW) + ey * (b * faceH) + ez * (c * faceW)

    /** Tilt of the head in the picture (radians, positive = clockwise on the screen). */
    val roll: Float get() = Math.atan2(ex.y.toDouble(), ex.x.toDouble()).toFloat()

    /** Turn to the picture's right is positive (the nose moves right). */
    val yaw: Float get() = Math.asin(ArMathUtil.clamp(-ez.x, -1f, 1f).toDouble()).toFloat()

    /** Looking up is positive. */
    val pitch: Float get() = Math.asin(ArMathUtil.clamp(ez.y, -1f, 1f).toDouble()).toFloat()

    /** How much a sprite stuck to the face is squeezed sideways / lengthways by the turn of the head: 1 straight on. */
    val squashX: Float get() = Math.hypot(ex.x.toDouble(), ex.y.toDouble()).toFloat()
    val squashY: Float get() = Math.hypot(ey.x.toDouble(), ey.y.toDouble()).toFloat()

    fun withPresence(p: Float) = FaceFrame(
        p, width, height, ex, ey, ez, center, faceW, faceH, eyeL, eyeR, nose, mouth, chin, forehead, cheekL, cheekR, templeL, templeR, expression,
    )

    companion object {
        /** A face straight at the camera in the middle of a [width] x [height] picture, [faceWidth] pixels wide: for tests and for the first frame. */
        fun frontal(width: Float, height: Float, faceWidth: Float, presence: Float = 1f, expression: Expression = Expression()): FaceFrame {
            val cx = width / 2f
            val cy = height * 0.42f
            val fw = faceWidth
            val fh = faceWidth * 1.25f
            fun p(a: Float, b: Float) = Vec3(cx + a * fw, cy + b * fh, 0f)
            return FaceFrame(
                presence, width, height, Vec3(1f, 0f, 0f), Vec3(0f, 1f, 0f), Vec3(0f, 0f, 1f),
                p(0f, 0f), fw, fh,
                p(-0.2f, -0.1f), p(0.2f, -0.1f), p(0f, 0.08f), p(0f, 0.26f), p(0f, 0.5f), p(0f, -0.5f),
                p(-0.36f, 0.08f), p(0.36f, 0.08f), p(-0.47f, -0.3f), p(0.47f, -0.3f), expression,
            )
        }
    }
}

/** MediaPipe's 478-landmark face mesh: the few points the filters need. */
object Lm {
    const val FOREHEAD = 10
    const val CHIN = 152
    const val NOSE = 1
    const val FACE_EDGE_A = 234
    const val FACE_EDGE_B = 454
    const val EYE_A_OUTER = 33
    const val EYE_A_INNER = 133
    const val EYE_B_INNER = 362
    const val EYE_B_OUTER = 263
    const val IRIS_A = 468
    const val IRIS_B = 473
    const val LIP_TOP = 13
    const val LIP_BOTTOM = 14
    const val CHEEK_A = 205
    const val CHEEK_B = 425
    const val TEMPLE_A = 127
    const val TEMPLE_B = 356
    const val MIN_COUNT = 468
}

object FaceGeometry {
    /**
     * Builds a [FaceFrame] from MediaPipe's landmarks: [lm] holds x, y, z per landmark (x and y 0..1 across the picture, z about the same scale as x), the picture is
     * [width] x [height] overlay pixels. Null when there are too few landmarks or the numbers are not sane.
     */
    fun fromLandmarks(lm: FloatArray, width: Float, height: Float, expression: Expression, presence: Float = 1f): FaceFrame? {
        val count = lm.size / 3
        if (count < Lm.MIN_COUNT || width <= 0f || height <= 0f) return null
        for (i in 0 until minOf(lm.size, Lm.MIN_COUNT * 3)) if (lm[i].isNaN()) return null
        fun p(i: Int) = Vec3(lm[i * 3] * width, lm[i * 3 + 1] * height, lm[i * 3 + 2] * width)

        val a = p(Lm.FACE_EDGE_A)
        val b = p(Lm.FACE_EDGE_B)
        var ex = (b - a).normalized()
        if (ex.x < 0f) ex = -ex   // the head's right is always the picture's right
        val down = (p(Lm.CHIN) - p(Lm.FOREHEAD)).normalized()
        val ey = (down - ex * down.dot(ex)).normalized()
        if (ex.length() < 0.5f || ey.length() < 0.5f) return null
        val ez = ex.cross(ey)

        fun eyeOf(outer: Int, inner: Int, iris: Int): Vec3 =
            if (count >= 478) p(iris) else Vec3.mix(p(outer), p(inner), 0.5f)
        val e1 = eyeOf(Lm.EYE_A_OUTER, Lm.EYE_A_INNER, Lm.IRIS_A)
        val e2 = eyeOf(Lm.EYE_B_OUTER, Lm.EYE_B_INNER, Lm.IRIS_B)
        val eyeL = if (e1.x <= e2.x) e1 else e2
        val eyeR = if (e1.x <= e2.x) e2 else e1

        fun leftOf(pa: Vec3, pb: Vec3) = if (pa.x <= pb.x) pa else pb
        fun rightOf(pa: Vec3, pb: Vec3) = if (pa.x <= pb.x) pb else pa
        val faceW = (b - a).length()
        val faceH = (p(Lm.CHIN) - p(Lm.FOREHEAD)).length()
        if (faceW < 4f || faceH < 4f) return null
        val nose = p(Lm.NOSE)
        val center = Vec3.mix(Vec3.mix(eyeL, eyeR, 0.5f), nose, 0.5f)
        val mouth = Vec3.mix(p(Lm.LIP_TOP), p(Lm.LIP_BOTTOM), 0.5f)
        return FaceFrame(
            presence, width, height, ex, ey, ez, center, faceW, faceH, eyeL, eyeR, nose, mouth,
            p(Lm.CHIN), p(Lm.FOREHEAD),
            leftOf(p(Lm.CHEEK_A), p(Lm.CHEEK_B)), rightOf(p(Lm.CHEEK_A), p(Lm.CHEEK_B)),
            leftOf(p(Lm.TEMPLE_A), p(Lm.TEMPLE_B)), rightOf(p(Lm.TEMPLE_A), p(Lm.TEMPLE_B)),
            expression,
        )
    }
}

/**
 * Smooths the tracker's faces (about 15 a second, a little jittery) into one face per drawn frame (30 a second) and fades the overlay in when a face is found and out when it
 * is lost. The head axes are blended and made square again, so they stay a proper turn.
 */
class FaceSmoother(
    /** Seconds for a gap to the newest face to shrink by 1/e: small = quick and jumpy, large = smooth and late. */
    private val tau: Float = 0.055f,
    private val holdSeconds: Float = 0.45f,
    private val fadeInSeconds: Float = 0.18f,
    private val fadeOutSeconds: Float = 0.30f,
) {
    private var shown: FaceFrame? = null
    private var target: FaceFrame? = null
    private var sinceSeen = 1e9f
    private var presence = 0f

    /** The newest face from the tracker, or null when it saw none this time. */
    fun submit(face: FaceFrame?) {
        if (face != null) {
            target = face
            sinceSeen = 0f
        }
    }

    /** Moves on by [dt] seconds and returns the face to draw, or null when nothing is to be drawn (no face yet, or fully faded out). */
    fun step(dt: Float): FaceFrame? {
        val d = ArMathUtil.clamp(dt, 0f, 0.25f)
        sinceSeen += d
        val seen = sinceSeen <= holdSeconds
        presence = if (seen) minOf(1f, presence + d / fadeInSeconds) else maxOf(0f, presence - d / fadeOutSeconds)
        val t = target ?: return null
        val cur = shown
        val k = ArMathUtil.follow(d, tau)
        val next = if (cur == null || presence <= 0.001f && !seen) t else blend(cur, t, k)
        shown = next
        if (presence <= 0.001f) return null
        return next.withPresence(presence)
    }

    fun reset() {
        shown = null
        target = null
        sinceSeen = 1e9f
        presence = 0f
    }

    private fun blend(a: FaceFrame, b: FaceFrame, k: Float): FaceFrame {
        fun m(x: Vec3, y: Vec3) = Vec3.mix(x, y, k)
        val ex = m(a.ex, b.ex).normalized()
        val eyRaw = m(a.ey, b.ey)
        val ey = (eyRaw - ex * eyRaw.dot(ex)).normalized()
        val ez = ex.cross(ey)
        val e = Expression(
            ArMathUtil.mix(a.expression.smile, b.expression.smile, minOf(1f, k * 2f)),
            ArMathUtil.mix(a.expression.pucker, b.expression.pucker, minOf(1f, k * 2f)),
            ArMathUtil.mix(a.expression.funnel, b.expression.funnel, minOf(1f, k * 2f)),
            ArMathUtil.mix(a.expression.jawOpen, b.expression.jawOpen, minOf(1f, k * 2f)),
            ArMathUtil.mix(a.expression.blink, b.expression.blink, minOf(1f, k * 2f)),
        )
        return FaceFrame(
            1f, b.width, b.height, ex, ey, ez,
            m(a.center, b.center), ArMathUtil.mix(a.faceW, b.faceW, k), ArMathUtil.mix(a.faceH, b.faceH, k),
            m(a.eyeL, b.eyeL), m(a.eyeR, b.eyeR), m(a.nose, b.nose), m(a.mouth, b.mouth), m(a.chin, b.chin), m(a.forehead, b.forehead),
            m(a.cheekL, b.cheekL), m(a.cheekR, b.cheekR), m(a.templeL, b.templeL), m(a.templeR, b.templeR), e,
        )
    }
}
