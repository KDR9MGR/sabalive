package com.sabalive.`in`.ar

/**
 * Where the face is, as shapes (owner, 2026-11-27: "face-aware smoothing"): the beauty filter smooths and tones only inside them instead of everything that is skin-coloured, so a
 * beige wall or a cream shirt is left alone and eyes, brows and lips stay sharp.
 *
 * Every point is in the UPRIGHT picture the viewers see, x and y 0..1 (y down), like the tracker's landmarks. Two regions:
 *  * [oval] with the [holes] cut out: where SMOOTHING may act (the face outline minus eyes, eyebrows and lips);
 *  * [ext]: where TONE changes (whiten, redness, a look's pink) may act: the face and a part of the neck, a little wider, so the face is not lighter than the neck.
 * All shapes are star-shaped around their middle, so each is filled as a fan.
 */
class FaceMaskShape(val oval: FloatArray, val ext: FloatArray, val holes: Array<FloatArray>) {
    fun sameLayoutAs(o: FaceMaskShape): Boolean =
        oval.size == o.oval.size && ext.size == o.ext.size && holes.size == o.holes.size && holes.indices.all { holes[it].size == o.holes[it].size }

    /** A shape [t] of the way from this one to [to] (same layout required). */
    fun mix(to: FaceMaskShape, t: Float): FaceMaskShape {
        fun m(a: FloatArray, b: FloatArray) = FloatArray(a.size) { a[it] + (b[it] - a[it]) * t }
        return FaceMaskShape(m(oval, to.oval), m(ext, to.ext), Array(holes.size) { m(holes[it], to.holes[it]) })
    }

    companion object {
        /** Whether (x, y) lies inside the polygon [poly] (x, y pairs), by the even-odd rule. */
        fun contains(poly: FloatArray, x: Float, y: Float): Boolean {
            var inside = false
            val n = poly.size / 2
            var j = n - 1
            for (i in 0 until n) {
                val xi = poly[i * 2]; val yi = poly[i * 2 + 1]
                val xj = poly[j * 2]; val yj = poly[j * 2 + 1]
                if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside
                j = i
            }
            return inside
        }
    }

    /** True where smoothing may act: inside the face outline and outside every hole. */
    fun smoothsAt(x: Float, y: Float): Boolean = contains(oval, x, y) && holes.none { contains(it, x, y) }

    /** True where tone may change. */
    fun tonesAt(x: Float, y: Float): Boolean = contains(ext, x, y)
}

/** MediaPipe's face mesh indices of the outlines the mask is cut from (each is a ring in drawing order). */
object FaceMaskGeometry {
    val OVAL = intArrayOf(10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365, 379, 378, 400, 377, 152, 148, 176, 149, 150, 136, 172, 58, 132, 93, 234, 127, 162, 21, 54, 103, 67, 109)
    val EYE_A = intArrayOf(33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246)
    val EYE_B = intArrayOf(362, 382, 381, 380, 374, 373, 390, 249, 263, 466, 388, 387, 386, 385, 384, 398)
    val BROW_A = intArrayOf(70, 63, 105, 66, 107, 55, 65, 52, 53, 46)
    val BROW_B = intArrayOf(300, 293, 334, 296, 336, 285, 295, 282, 283, 276)
    val LIPS = intArrayOf(61, 146, 91, 181, 84, 17, 314, 405, 321, 375, 291, 409, 270, 269, 267, 0, 37, 39, 40, 185)

    /** How far each hole is grown around its own middle, so lashes, brow hairs and the lip line are safe. */
    private const val EYE_GROW = 1.22f
    private const val BROW_GROW = 1.18f
    private const val LIP_GROW = 1.10f

    /** The tone region: this much wider than the face, the lower half pushed down by up to [NECK] face heights (the neck), the top a little up (the forehead). */
    private const val WIDEN = 1.10f
    private const val NECK = 0.50f
    private const val FOREHEAD_UP = 0.05f

    /**
     * The shapes for [lm] (x, y, z per landmark, x and y 0..1), where [aspect] = picture width / height (so growing a shape is the same in every direction on the screen).
     * Null when there are too few landmarks, a broken number or a face of no size.
     */
    fun build(lm: FloatArray, aspect: Float): FaceMaskShape? {
        if (lm.size / 3 < Lm.MIN_COUNT || aspect <= 0f || aspect.isNaN()) return null
        val needed = OVAL + EYE_A + EYE_B + BROW_A + BROW_B + LIPS
        for (i in needed) for (k in 0..1) if (lm[i * 3 + k].isNaN()) return null

        fun ring(idx: IntArray) = FloatArray(idx.size * 2).also { for ((n, i) in idx.withIndex()) { it[n * 2] = lm[i * 3]; it[n * 2 + 1] = lm[i * 3 + 1] } }
        val oval = ring(OVAL)

        // work in a space where x is scaled by the aspect, so a circle stays a circle
        var cx = 0f; var cy = 0f
        for (n in 0 until oval.size / 2) { cx += oval[n * 2] * aspect; cy += oval[n * 2 + 1] }
        cx /= oval.size / 2; cy /= oval.size / 2
        val fx = lm[Lm.FOREHEAD * 3] * aspect; val fy = lm[Lm.FOREHEAD * 3 + 1]
        val bx = lm[Lm.CHIN * 3] * aspect; val by = lm[Lm.CHIN * 3 + 1]
        val faceH = Math.hypot((bx - fx).toDouble(), (by - fy).toDouble()).toFloat()
        if (faceH < 0.01f) return null
        val dx = (bx - fx) / faceH; val dy = (by - fy) / faceH   // down the face

        val ext = FloatArray(oval.size)
        for (n in 0 until oval.size / 2) {
            val px = oval[n * 2] * aspect; val py = oval[n * 2 + 1]
            var ox = cx + (px - cx) * WIDEN; var oy = cy + (py - cy) * WIDEN
            val along = ((px - cx) * dx + (py - cy) * dy) / (0.5f * faceH)   // -1 at the top of the face, 1 at the chin
            val push = ArMathUtil.smoothstep(0.0f, 1.0f, along) * NECK - ArMathUtil.smoothstep(0.0f, -1.0f, along) * FOREHEAD_UP
            ox += dx * push * faceH; oy += dy * push * faceH
            ext[n * 2] = ox / aspect; ext[n * 2 + 1] = oy
        }

        fun grown(idx: IntArray, grow: Float): FloatArray {
            val r = ring(idx)
            var mx = 0f; var my = 0f
            for (n in 0 until r.size / 2) { mx += r[n * 2]; my += r[n * 2 + 1] }
            mx /= r.size / 2; my /= r.size / 2
            for (n in 0 until r.size / 2) { r[n * 2] = mx + (r[n * 2] - mx) * grow; r[n * 2 + 1] = my + (r[n * 2 + 1] - my) * grow }
            return r
        }
        return FaceMaskShape(oval, ext, arrayOf(grown(EYE_A, EYE_GROW), grown(EYE_B, EYE_GROW), grown(BROW_A, BROW_GROW), grown(BROW_B, BROW_GROW), grown(LIPS, LIP_GROW)))
    }
}

/**
 * Smooths the mask's shapes between the tracker's looks (about 10 to 15 a second) into one per drawn frame, and fades how much the mask counts: in when a face is found, out when it
 * is lost (then the beauty filter goes back to its colour test alone, as it was before).
 */
class FaceMaskSmoother(
    private val tau: Float = 0.05f,
    private val holdSeconds: Float = 0.45f,
    private val fadeInSeconds: Float = 0.20f,
    private val fadeOutSeconds: Float = 0.35f,
) {
    private var shown: FaceMaskShape? = null
    private var target: FaceMaskShape? = null
    private var sinceSeen = 1e9f

    /** How much the mask counts, 0..1. */
    var weight = 0f
        private set

    fun submit(shape: FaceMaskShape?) {
        if (shape != null) {
            target = shape
            sinceSeen = 0f
        }
    }

    /** The shape to draw after [dt] seconds, or null when the mask counts for nothing. */
    fun step(dt: Float): FaceMaskShape? {
        val d = ArMathUtil.clamp(dt, 0f, 0.25f)
        sinceSeen += d
        val seen = sinceSeen <= holdSeconds
        weight = if (seen) Math.min(1f, weight + d / fadeInSeconds) else Math.max(0f, weight - d / fadeOutSeconds)
        val t = target ?: return null
        val cur = shown
        shown = if (cur == null || !cur.sameLayoutAs(t) || (weight <= 0.001f && !seen)) t else cur.mix(t, ArMathUtil.follow(d, tau))
        return if (weight > 0.001f) shown else null
    }

    fun reset() {
        shown = null
        target = null
        sinceSeen = 1e9f
        weight = 0f
    }
}
